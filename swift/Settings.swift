import SwiftUI
import UIKit
import PhotosUI

struct SettingsScreen: View {
    static let tabs = [("Renderer", "display"), ("Game", "paperplane"), ("Controls", "hand.tap"),
                       ("Gamepad", "gamecontroller"), ("Launcher", "cube"), ("Java", "cup.and.saucer"),
                       ("About", "info.circle")]

    @ObservedObject var model: LauncherModel
    @Binding var tab: Int

    @AppStorage("blank.theme") private var theme = 8
    @AppStorage("blank.custom") private var custom = 0x4D57A9
    @AppStorage("blank.dark") private var dark = 2
    @AppStorage("blank.speed") private var speed = 1.0
    @AppStorage("blank.opacity") private var opacity = 0.8
    @AppStorage("blank.hasbackground") private var hasBackground = false
    @AppStorage("blank.scrollblur") private var scrollBlur = true
    @AppStorage("blank.isolate") private var isolate = false
    @State private var photo: PhotosPickerItem?
    @State private var confirmReset = false

    init(model: LauncherModel, tab: Binding<Int>) {
        self.model = model
        self._tab = tab
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            CategoryRail(items: Self.tabs, selection: $tab)
            M3Page {
                switch tab {
                case 0: renderer
                case 1: game
                case 2: controls
                case 3: gamepad
                case 4: launcher
                case 5: java
                default: about
                }
            }
            .id(tab)
        }
    }

    private func toggle(_ title: String, _ detail: String, _ key: String) -> some View {
        SettingToggle(title: title, detail: detail, isOn: model.flag(key))
    }

    private func slider(_ title: String, _ detail: String, _ key: String, _ range: ClosedRange<Double>,
                        _ unit: String = "%") -> some View {
        SettingSlider(title: title, detail: detail, unit: unit, value: model.number(key), range: range)
    }

    private func field(_ title: String, _ key: String) -> some View {
        VStack(alignment: .leading, spacing: M3.Space.s) {
            Text(title).font(M3.TypeScale.titleMedium)
            TextField(title, text: Binding(
                get: { model.backend?.preference(key) as? String ?? "" },
                set: { model.backend?.setPreference($0, key: key); model.objectWillChange.send() }))
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
        }
        .settingCard()
    }

    @ViewBuilder private var renderer: some View {
        let current = model.backend?.preference("video.renderer") as? String ?? ""
        M3Row(title: "Import renderer (.dylib)", subtitle: "Built for iOS arm64", icon: "plus") { model.backend?.importFiles("dylib") }
        M3Row(title: "Import renderer mod (.jar)", subtitle: "Goes into the mods of " + (model.target?.title ?? "the selected version"),
              icon: "puzzlepiece") { model.backend?.importFiles("jar") }
        SectionTitle(text: "Global Renderer")
        ForEach(Array(zip(model.rendererKeys, model.rendererNames)), id: \.0) { key, name in
            M3Row(title: name, subtitle: key, icon: "cpu.fill", selected: key == current) {
                model.backend?.setPreference(key, key: "video.renderer")
                model.objectWillChange.send()
            }
        }
        toggle("Keep attached to StikDebug", "Needed by imported renderers", "debug.debug_always_attached_jit")
        slider("Resolution", "Game render scale", "video.resolution", 25...150)
    }

    @ViewBuilder private var game: some View {
        SettingToggle(title: "Version isolation", detail: "Each version gets its own mods, saves and configs", isOn: $isolate)
            .onChange(of: isolate) { _ in model.reapplySelection() }
        toggle("Check file integrity", "Verify downloaded files", "general.check_sha")
        toggle("Cosmetica", "Show Cosmetica capes", "general.cosmetica")
        toggle("Max frame rate", "Use the highest refresh rate", "video.max_framerate")
        toggle("Performance HUD", "Show the graphics overlay", "video.performance_hud")
        toggle("Fullscreen AirPlay", "Use the external display", "video.fullscreen_airplay")
        toggle("Silence other audio", "Pause other apps' sound", "video.silence_other_audio")
        toggle("Follow silent switch", "Mute with the ringer switch", "video.silence_with_switch")
        toggle("Allow microphone", "For voice chat mods", "video.allow_microphone")
    }

    @ViewBuilder private var controls: some View {
        M3Row(title: "Edit control layout", icon: "square.on.circle") { model.backend?.openClassic(2) }
        toggle("Gesture mouse", "Touch gestures act as mouse buttons", "control.gesture_mouse")
        toggle("Gesture hotbar", "Swipe the hotbar to select items", "control.gesture_hotbar")
        toggle("Slideable hotbar", "Slide along the hotbar", "control.slideable_hotbar")
        toggle("Disable haptics", "Turn off vibration", "control.disable_haptics")
        toggle("Hide with hardware input", "Hide buttons when a mouse or keyboard is used", "control.hardware_hide")
        toggle("Hide while recording", "Hide buttons in screen recordings", "control.recording_hide")
        slider("Long press duration", "Time before a long press", "control.press_duration", 100...1000, " ms")
        slider("Button size", "Scale of on-screen buttons", "control.button_scale", 50...500)
        toggle("Virtual mouse", "Show an on-screen cursor", "control.virtmouse_enable")
        slider("Mouse size", "Cursor scale", "control.mouse_scale", 25...300)
        slider("Mouse speed", "Pointer sensitivity", "control.mouse_speed", 25...300)
        toggle("Gyroscope", "Rotate the device to move the camera", "control.gyroscope_enable")
        toggle("Invert gyroscope X", "Reverse horizontal movement", "control.gyroscope_invert_x_axis")
        slider("Gyroscope sensitivity", "Camera speed", "control.gyroscope_sensitivity", 50...300)
    }

    @ViewBuilder private var gamepad: some View {
        M3Row(title: "Gamepad mapping", subtitle: "Buttons, sticks and controller style", icon: "gamecontroller") {
            model.backend?.openClassic(5)
        }
    }

    @ViewBuilder private var launcher: some View {
        VStack(alignment: .leading, spacing: M3.Space.m) {
            Text("Color Theme").font(M3.TypeScale.titleMedium)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: M3.Space.m) {
                ForEach(M3.Color.names.indices, id: \.self) { i in
                    Button { theme = i } label: {
                        Label(M3.Color.names[i], systemImage: theme == i ? "largecircle.fill.circle" : "circle")
                            .font(M3.TypeScale.bodyMedium).lineLimit(1)
                    }
                    .foregroundColor(theme == i ? M3.Color.primary : M3.Color.onSurface)
                    .accessibilityAddTraits(theme == i ? .isSelected : [])
                }
            }
            if theme == M3.Color.names.count - 1 {
                ColorPicker("Custom color", selection: Binding(get: { Self.color(custom) },
                                                               set: { custom = Self.hex($0) }), supportsOpacity: false)
            }
        }
        .settingCard()
        VStack(alignment: .leading, spacing: M3.Space.m) {
            Text("Dark Mode").font(M3.TypeScale.titleMedium)
            M3ButtonGroup(options: ["Follow System", "Light", "Dark"], selection: $dark)
                .onChange(of: dark, perform: applyAppearance)
        }
        .settingCard()
        VStack(alignment: .leading, spacing: M3.Space.m) {
            Text("Launcher Background").font(M3.TypeScale.titleMedium)
            PhotosPicker("Choose an image", selection: $photo, matching: .images)
            if hasBackground {
                Button("Remove background", role: .destructive) {
                    hasBackground = false
                    try? FileManager.default.removeItem(at: backgroundImageURL)
                }
            }
        }
        .settingCard()
        .onChange(of: photo) { item in
            guard let item = item else { return }
            Task { @MainActor in
                guard let data = try? await item.loadTransferable(type: Data.self), UIImage(data: data) != nil else { return }
                try? FileManager.default.createDirectory(at: backgroundImageURL.deletingLastPathComponent(),
                                                         withIntermediateDirectories: true)
                guard (try? data.write(to: backgroundImageURL)) != nil else { return }
                hasBackground = false
                hasBackground = true
            }
        }
        if hasBackground {
            SettingSlider(title: "Element Opacity", detail: "Opacity of cards over the background", unit: "%",
                          value: Binding(get: { opacity * 100 }, set: { opacity = $0 / 100 }), range: 30...100)
        }
        SettingSlider(title: "Animation Speed", detail: "Speed of launcher animations", unit: "%",
                      value: Binding(get: { speed * 100 }, set: { speed = $0 / 100 }), range: 50...200)
        SettingToggle(title: "Scroll blur", detail: "Blur items as they scroll off the screen", isOn: $scrollBlur)
        M3Row(title: "Share Launcher Logs", subtitle: "latestlog.txt", icon: "square.and.arrow.up") { shareLog() }
        M3Row(title: "Reset settings", subtitle: "Restore the game and launcher defaults", icon: "trash") { confirmReset = true }
            .alert("Reset all settings?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { model.backend?.resetSettings(); model.objectWillChange.send() }
                Button("Cancel", role: .cancel) {}
            }
    }

    @ViewBuilder private var java: some View {
        M3Row(title: "Import Java (.tar.xz)", subtitle: "A Java runtime built for iOS", icon: "plus") { model.backend?.importFiles("xz") }
        if !model.javaStatus.isEmpty { Text(model.javaStatus).font(.system(size: 13)).settingCard() }
        SectionTitle(text: "Java runtimes (tap to use, hold an imported one to delete)")
        ForEach(model.backend?.javaRuntimes() ?? [], id: \.self) { runtime in
            let name = runtime["name"] ?? ""
            let internalOne = runtime["internal"] == "1"
            M3Row(title: "Java " + (runtime["version"] ?? ""), subtitle: internalOne ? "Built in" : name,
                  icon: "cup.and.saucer", selected: runtime["selected"] == "1") {
                model.backend?.selectJava(internalOne ? "internal" : name, major: runtime["major"] ?? "")
                model.objectWillChange.send()
            }
            .contextMenu {
                if !internalOne {
                    Button(role: .destructive) { model.backend?.deleteJava(name); model.objectWillChange.send() } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        M3Row(title: "Execute Jar", icon: "terminal.fill") { model.backend?.openClassic(3) }
        field("JVM arguments", "java.java_args")
        field("Environment variables", "java.env_variables")
        toggle("Automatic RAM", "Let the launcher choose the memory size", "java.auto_ram")
        if !model.flag("java.auto_ram").wrappedValue {
            slider("Allocated RAM", "Memory given to Java", "java.allocated_memory",
                   250...max(251, model.backend?.maximumMemory() ?? 2048), " MB")
        }
    }

    @ViewBuilder private var about: some View {
        VStack(alignment: .leading, spacing: M3.Space.s) {
            Text("Blank Launcher").font(M3.TypeScale.titleLarge)
            Text("Built on Angel Aura Amethyst").font(M3.TypeScale.bodyMedium)
        }
        .settingCard()
        SectionTitle(text: "Developer options")
        toggle("Debug logging", "Write extra details to the log", "general.debug_logging")
        toggle("Skip waiting for JIT", "Java might not work", "debug.debug_skip_wait_jit")
        toggle("Hide home indicator", "Hide the bar at the bottom", "debug.debug_hide_home_indicator")
        toggle("iPad interface", "Use the iPad layout", "debug.debug_ipad_ui")
        toggle("Keyboard auto-correction", "Allow auto-correction", "debug.debug_auto_correction")
    }

    private func shareLog() {
        guard let path = model.backend?.logPath(), FileManager.default.fileExists(atPath: path),
              let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow),
              var top = window.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: [URL(fileURLWithPath: path)], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(sheet, animated: true)
    }

    private static func color(_ v: Int) -> SwiftUI.Color {
        SwiftUI.Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                      blue: Double(v & 0xFF) / 255, opacity: 1)
    }

    private static func hex(_ color: SwiftUI.Color) -> Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let byte = { (x: CGFloat) in Int(min(max(x, 0), 1) * 255) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}
