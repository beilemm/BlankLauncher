import SwiftUI

/// Common scrolling page with a large title.
struct M3Page<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                Text(title).font(M3.TypeScale.displaySmall).foregroundColor(M3.Color.onSurface)
                    .padding(.bottom, M3.Space.m)
                content()
            }
            .padding(M3.Space.l)
        }
    }
}

struct M3Row: View {
    let title: String
    var subtitle: String? = nil
    var icon: String
    var selected = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: M3.Space.l) {
                Image(systemName: icon).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(M3.TypeScale.titleMedium)
                    if let subtitle = subtitle { Text(subtitle).font(M3.TypeScale.bodyMedium).opacity(0.75) }
                }
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill") }
            }
            .padding(.horizontal, M3.Space.l)
            .padding(.vertical, M3.Space.m)
            .foregroundColor(selected ? M3.Color.onPrimaryContainer : M3.Color.onSurface)
            .background(RoundedRectangle(cornerRadius: selected ? M3.Shape.extraLarge : M3.Shape.medium,
                                         style: .continuous)
                .fill(selected ? M3.Color.primaryContainer : M3.Color.surfaceContainer))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(M3.TypeScale.labelLarge).foregroundColor(M3.Color.primary)
            .padding(.top, M3.Space.l).padding(.bottom, M3.Space.s)
    }
}

struct VersionsScreen: View {
    @ObservedObject var model: LauncherModel
    @State var channel = 0
    @State var loader = 0
    private let loaders = ["Vanilla", "Fabric", "Quilt", "Forge", "NeoForge"]

    private var shown: [MCVersion] {
        model.versions.filter {
            channel == 0 ? $0.type == "release" : channel == 1 ? $0.type == "snapshot" : $0.type.hasPrefix("old_")
        }
    }

    var body: some View {
        M3Page(title: "Versions") {
            M3ButtonGroup(options: loaders, selection: $loader)
            if loader == 1 || loader == 2 {
                M3Row(title: "Install \(loaders[loader])", subtitle: "Pick game and loader versions", icon: "shippingbox.fill") {
                    model.backend?.openClassic(4)
                }
            } else if loader > 2 {
                M3Row(title: "1. Get the \(loaders[loader]) installer", subtitle: "Official website", icon: "safari") {
                    let site = loader == 3 ? "https://files.minecraftforge.net" : "https://neoforged.net"
                    UIApplication.shared.open(URL(string: site)!)
                }
                M3Row(title: "2. Run the installer .jar", icon: "terminal.fill") { model.backend?.openClassic(3) }
            }
            if !model.profiles.isEmpty {
                SectionTitle(text: "Installed")
                ForEach(model.profiles, id: \.self) { name in
                    M3Row(title: name, icon: "checkmark.seal", selected: model.target == .profile(name)) {
                        model.target = .profile(name)
                    }
                }
            }
            if loader == 0 {
                SectionTitle(text: "Minecraft")
                M3ButtonGroup(options: ["Releases", "Snapshots", "Old"], selection: $channel)
                ForEach(shown) { v in
                    M3Row(title: v.id, icon: "cube.fill", selected: model.target == .version(v.id)) {
                        model.target = .version(v.id)
                    }
                }
                if model.loadFailed {
                    Button("Couldn't load versions. Retry") { model.load() }
                }
            }
        }
    }
}

struct RendererScreen: View {
    @ObservedObject var model: LauncherModel

    private var current: String { model.backend?.preference("video.renderer") as? String ?? "" }

    var body: some View {
        M3Page(title: "Renderer") {
            Button { model.backend?.importFiles("dylib") } label: { Label("Import .dylib", systemImage: "plus") }
                .buttonStyle(M3ButtonStyle()).padding(.bottom, M3.Space.m)
            ForEach(Array(zip(model.rendererKeys, model.rendererNames)), id: \.0) { key, name in
                M3Row(title: name, subtitle: key, icon: "cpu.fill", selected: key == current) {
                    model.backend?.setPreference(key, key: "video.renderer")
                    model.objectWillChange.send()
                }
            }
            SectionTitle(text: "Imported renderers")
            Toggle("Keep attached to StikDebug", isOn: model.flag("debug.debug_always_attached_jit"))
                .font(M3.TypeScale.titleMedium)
        }
    }
}

struct SettingsScreen: View {
    @ObservedObject var model: LauncherModel

    @AppStorage("blank.theme") private var theme = 0
    @AppStorage("blank.dark") private var dark = 0

    var body: some View {
        M3Page(title: "Settings") {
            SectionTitle(text: "Color theme")
            ForEach(M3.Color.names.indices, id: \.self) { i in
                M3Row(title: M3.Color.names[i], icon: "paintpalette.fill", selected: theme == i) { theme = i }
            }
            SectionTitle(text: "Dark mode")
            M3ButtonGroup(options: ["System", "Light", "Dark"], selection: $dark)
                .onChange(of: dark) { value in
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        scene.windows.forEach { $0.overrideUserInterfaceStyle = UIUserInterfaceStyle(rawValue: value) ?? .unspecified }
                    }
                }
            SectionTitle(text: "Memory")
            toggle("Automatic RAM", "java.auto_ram")
            if !model.flag("java.auto_ram").wrappedValue {
                slider("Allocated RAM (MB)", "java.allocated_memory", 250...max(251, model.backend?.maximumMemory() ?? 2048))
            }
            SectionTitle(text: "Video")
            slider("Resolution (%)", "video.resolution", 25...150)
            toggle("Max frame rate", "video.max_framerate")
            toggle("Performance HUD", "video.performance_hud")
            SectionTitle(text: "Controls")
            toggle("Gesture mouse", "control.gesture_mouse")
            toggle("Gesture hotbar", "control.gesture_hotbar")
            toggle("Virtual mouse", "control.virtmouse_enable")
            toggle("Gyroscope", "control.gyroscope_enable")
            slider("Button size (%)", "control.button_scale", 50...500)
            slider("Mouse speed (%)", "control.mouse_speed", 25...300)
            SectionTitle(text: "More")
            M3Row(title: "All settings", subtitle: "Java runtimes, JVM arguments, debugging",
                  icon: "slider.horizontal.3") { model.backend?.openClassic(0) }
        }
    }

    private func toggle(_ title: String, _ key: String) -> some View {
        Toggle(title, isOn: model.flag(key))
            .font(M3.TypeScale.titleMedium)
            .padding(M3.Space.l)
            .background(RoundedRectangle(cornerRadius: M3.Shape.medium, style: .continuous)
                .fill(M3.Color.surfaceContainer))
    }

    private func slider(_ title: String, _ key: String, _ range: ClosedRange<Double>) -> some View {
        let value = model.number(key)
        return VStack(alignment: .leading, spacing: M3.Space.s) {
            HStack {
                Text(title).font(M3.TypeScale.titleMedium)
                Spacer()
                Text("\(Int(value.wrappedValue))").font(M3.TypeScale.labelLarge)
            }
            Slider(value: value, in: range)
        }
        .padding(M3.Space.l)
        .background(RoundedRectangle(cornerRadius: M3.Shape.medium, style: .continuous)
            .fill(M3.Color.surfaceContainer))
    }
}
