import SwiftUI
import UIKit

struct MCVersion: Decodable, Identifiable {
    let id: String
    let type: String
    var releaseTime: String? = nil
    /// Minecraft 26 and newer only. Old weekly snapshots such as "25w46a" do not parse and are excluded.
    var isSupported: Bool { (Int(id.prefix { $0 != "." }) ?? 0) >= 26 }
    /// 26.3 and newer need SDL3, which this build does not include.
    var runsHere: Bool {
        let parts = id.split { $0 == "." || $0 == "-" }
        guard parts.count > 1, let major = Int(parts[0]), major >= 26 else { return true }
        return major == 26 && (Int(parts[1]) ?? 0) < 3
    }
}
private struct Manifest: Decodable { let versions: [MCVersion] }

/// What the Play button will launch: a saved profile (may include Fabric) or a plain version.
enum LaunchTarget: Equatable {
    case profile(String)
    case version(String)
    var title: String {
        switch self {
        case .profile(let name): return name
        case .version(let id): return id
        }
    }
}

final class LauncherModel: ObservableObject {
    weak var backend: BLBackend?
    @Published var versions: [MCVersion] = []
    @Published var profiles: [String] = []
    @Published var target: LaunchTarget?
    @Published var account: String?
    @Published var busy = false
    @Published var progress = 0.0
    @Published var status = ""
    @Published var loadFailed = false
    @Published var rendererKeys: [String] = []
    @Published var rendererNames: [String] = []
    @Published var mods: [String] = []
    @Published var saves: [String] = []
    @Published var javaStatus = ""
    private var timer: Timer?
    private var lastSelected = ""

    init(backend: BLBackend) {
        self.backend = backend
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        load()
    }
    deinit { timer?.invalidate() }

    private func set<T: Equatable>(_ path: ReferenceWritableKeyPath<LauncherModel, T>, _ value: T) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    func refresh() {
        guard let b = backend else { return }
        set(\.account, b.accountName())
        set(\.busy, b.busy())
        set(\.progress, b.progressFraction())
        set(\.status, b.statusText())
        set(\.profiles, b.profileNames())
        set(\.rendererKeys, b.rendererKeys())
        set(\.rendererNames, b.rendererNames())
        set(\.mods, b.modNames())
        set(\.saves, b.saveNames())
        set(\.javaStatus, b.javaStatus())
        // Also catches profiles created by the classic Fabric installer.
        let selected = b.selectedProfile()
        if selected != lastSelected {
            lastSelected = selected
            if !selected.isEmpty && selected != "(Default)" {
                b.select(profile: selected)
                target = .profile(selected)
            }
        }
    }

    func select(_ new: LaunchTarget) {
        switch new {
        case .profile(let name): backend?.select(profile: name)
        case .version(let id): backend?.select(version: id)
        }
        target = new
        lastSelected = backend?.selectedProfile() ?? ""
        refresh()
    }

    /// Re-applies isolation after the switch changes.
    func reapplySelection() {
        guard let b = backend else { return }
        b.select(profile: b.selectedProfile())
        refresh()
    }

    func load() {
        loadFailed = false
        let url = URL(string: "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")!
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            let list = data.flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let list = list else { self.loadFailed = true; return }
                self.versions = list.versions
                if self.target == nil, let latest = self.versions.first(where: { $0.type == "release" && $0.runsHere }) {
                    self.select(.version(latest.id))
                }
            }
        }.resume()
    }

    func play() {
        let key = backend?.preference("video.renderer") as? String ?? ""
        UserDefaults.standard.set(target?.title, forKey: "blank.game.version")
        UserDefaults.standard.set(rendererKeys.firstIndex(of: key).flatMap { $0 < rendererNames.count ? rendererNames[$0] : nil }, forKey: "blank.game.renderer")
        switch target {
        case .profile(let name): backend?.play(profile: name)
        case .version(let id): backend?.play(version: id)
        case nil: break
        }
    }

    func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { (self.backend?.preference(key) as? NSNumber)?.boolValue ?? false },
                set: { self.backend?.setPreference(NSNumber(value: $0), key: key); self.objectWillChange.send() })
    }
    func number(_ key: String) -> Binding<Double> {
        Binding(get: { (self.backend?.preference(key) as? NSNumber)?.doubleValue ?? 0 },
                set: { self.backend?.setPreference(NSNumber(value: Int($0)), key: key); self.objectWillChange.send() })
    }
}

enum Destination { case home, accounts, versions, download, settings }

/// Zalith-style shell: a frosted top bar that content scrolls under.
struct LauncherShell: View {
    @StateObject var model: LauncherModel
    @State private var screen = Destination.home
    @AppStorage("blank.theme") private var theme = 8
    @AppStorage("blank.dark") private var dark = 2
    @AppStorage("blank.hasbackground") private var hasBackground = false
    @State private var settingsTab = 0
    @State private var downloadTab = 0

    private var title: String {
        switch screen {
        case .home: return "Blank Launcher"
        case .accounts: return "Account List"
        case .versions: return "Version List"
        case .download: return "Download - " + DownloadScreen.tabs[downloadTab].0
        case .settings: return "Settings - " + SettingsScreen.tabs[settingsTab].0
        }
    }

    var body: some View {
        ZStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(screen)
                .transition(.asymmetric(insertion: .offset(x: 120).combined(with: .opacity), removal: .opacity))
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .background {
            ZStack {
                M3.Color.surface
                if hasBackground, let image = UIImage(contentsOfFile: backgroundImageURL.path) {
                    SwiftUI.Color.clear.overlay(Image(uiImage: image).resizable().scaledToFill()).clipped()
                }
            }.ignoresSafeArea()
        }
        .tint(M3.Color.primary)
        .id(theme)
        .onAppear { applyAppearance(dark) }
    }

    @ViewBuilder private var content: some View {
        switch screen {
        case .home:
            HStack {
                Spacer()
                VStack(spacing: M3.Space.s) {
                    SkinView(name: model.backend?.skinName() ?? "MHF_Steve")
                    LaunchPanel(model: model, showAccounts: { go(.accounts) }) { go(.versions) }
                }
                .frame(width: 236)
            }.padding(M3.Space.m)
        case .accounts: AccountsScreen(model: model)
        case .versions: VersionsScreen(model: model) { downloadTab = 0; go(.download) }
        case .download: DownloadScreen(model: model, tab: $downloadTab)
        case .settings: SettingsScreen(model: model, tab: $settingsTab)
        }
    }

    private var topBar: some View {
        HStack(spacing: M3.Space.s) {
            if screen != .home {
                Button { go(.home) } label: { Image(systemName: "arrow.left").frame(width: 40, height: 32) }
                    .accessibilityLabel("Back")
                Button { go(.home) } label: { Image(systemName: "house.fill").frame(width: 40, height: 32) }
                    .accessibilityLabel("Home")
            }
            Text(title).font(.system(size: 15, weight: .medium)).lineLimit(1)
            Spacer()
            icon("folder.fill", "Versions", .versions)
            icon("person.2.fill", "Accounts", .accounts)
            icon("arrow.down.to.line", "Download", .download)
            icon("gearshape.fill", "Settings", .settings)
        }
        .foregroundColor(M3.Color.onSurface)
        .padding(.horizontal, M3.Space.l).padding(.vertical, M3.Space.xs)
        .background(ProgressiveBlur().padding(.bottom, -18).ignoresSafeArea().allowsHitTesting(false))
    }

    private func go(_ d: Destination) { withAnimation(M3.Motion.spatialDefault) { screen = d } }

    private func icon(_ name: String, _ label: String, _ d: Destination) -> some View {
        Button { go(d) } label: {
            HStack(spacing: M3.Space.s) {
                Image(systemName: name)
                if screen == d { Text(label).font(.system(size: 13, weight: .medium)) }
            }
            .padding(.horizontal, M3.Space.m).frame(height: 32)
            .background(Capsule().fill(screen == d ? M3.Color.primaryContainer : SwiftUI.Color.clear))
        }.accessibilityLabel(label)
    }
}

var backgroundImageURL: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("blank-background")
}

func applyAppearance(_ value: Int) {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
        scene.windows.forEach { $0.overrideUserInterfaceStyle = UIUserInterfaceStyle(rawValue: value) ?? .unspecified }
    }
}

/// Stacked account and version cards, as on the Zalith home screen.
struct LaunchPanel: View {
    @ObservedObject var model: LauncherModel
    var showAccounts: () -> Void
    var chooseVersion: () -> Void
    @State private var shown = false

    private var skin: String { model.backend?.skinName() ?? "MHF_Steve" }
    private var kind: String { skin.hasPrefix("ely:") ? "Ely.by" : skin == "MHF_Steve" ? "Offline" : "Microsoft" }

    var body: some View {
        VStack(spacing: 2) {
            Button(action: showAccounts) {
                HStack(spacing: M3.Space.m) {
                    if let name = model.account {
                        SkinHead(name: skin).frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name).lineLimit(1)
                            Text(kind).font(.system(size: 11)).foregroundColor(M3.Color.onSurfaceVariant)
                        }
                    } else {
                        Image(systemName: "plus").font(.system(size: 20))
                        Text("Add Account")
                    }
                    Spacer(minLength: 0)
                }.segment(height: 58, top: 22, bottom: 4)
            }

            if model.busy {
                VStack(spacing: M3.Space.xs) {
                    M3WavyProgress(value: model.progress)
                    Text(model.status).font(.system(size: 12)).lineLimit(1)
                }.segment(height: 44, top: 4, bottom: 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(spacing: 2) {
                Button(action: chooseVersion) {
                    Image(systemName: "shippingbox.fill").font(.system(size: 24))
                        .frame(width: 24).segment(height: 58, top: 4, bottom: 22)
                }.frame(width: 58).accessibilityLabel("Versions")
                HStack(spacing: M3.Space.s) {
                    Button(action: chooseVersion) {
                        Text(model.target?.title ?? "No installed versions")
                            .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button { model.target == nil ? chooseVersion() : model.play() } label: {
                        Image(systemName: model.target == nil ? "arrowtriangle.right.fill" : "arrowtriangle.down.fill")
                            .rotationEffect(.degrees(model.target == nil ? 0 : -90))
                            .foregroundColor(M3.Color.onPrimary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(M3.Color.primary))
                    }
                    .disabled(model.busy).opacity(model.busy ? 0.5 : 1)
                    .accessibilityLabel("Launch Game")
                }.segment(height: 58, top: 4, bottom: 22)
            }
        }
        .buttonStyle(PressStyle())
        .offset(y: shown ? 0 : 60).opacity(shown ? 1 : 0)
        .onAppear { withAnimation(M3.Motion.spatialDefault) { shown = true } }
        .animation(M3.Motion.spatialDefault, value: model.busy)
    }
}

@objc(BLUIFactory)
public final class BLUIFactory: NSObject {
    @objc(controller:)
    public static func controller(_ backend: AnyObject) -> UIViewController {
        let b = backend as! BLBackend
        return UIHostingController(rootView: LauncherShell(model: LauncherModel(backend: b)))
    }
}
