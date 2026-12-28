import SwiftUI
import UIKit

struct MCVersion: Decodable, Identifiable {
    let id: String
    let type: String
    /// Minecraft 26 and newer only. Old weekly snapshots such as "25w46a" do not parse and are excluded.
    var isSupported: Bool { (Int(id.prefix { $0 != "." }) ?? 0) >= 26 }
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
                if self.target == nil, let latest = self.versions.first(where: { $0.type == "release" }) {
                    self.select(.version(latest.id))
                }
            }
        }.resume()
    }

    func play() {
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

enum Destination { case home, versions, download, settings }

/// Zalith-style shell: a frosted top bar that content scrolls under.
struct LauncherShell: View {
    @StateObject var model: LauncherModel
    @State private var screen = Destination.home
    @State private var peopleAnchor = UIView()
    @AppStorage("blank.theme") private var theme = 8
    @AppStorage("blank.dark") private var dark = 0
    @AppStorage("blank.hasbackground") private var hasBackground = false
    @State private var settingsTab = 0
    @State private var downloadTab = 0

    private var title: String {
        switch screen {
        case .home: return "Blank Launcher"
        case .versions: return "Version List"
        case .download: return "Download - " + DownloadScreen.tabs[downloadTab].0
        case .settings: return "Settings - " + SettingsScreen.tabs[settingsTab].0
        }
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            HStack(spacing: M3.Space.m) {
                SkinView(account: model.account).frame(maxWidth: .infinity)
                LaunchPanel(model: model) { screen = .versions }.frame(maxWidth: 300)
            }.padding(M3.Space.m)
        case .versions: VersionsScreen(model: model) { downloadTab = 0; go(.download) }
        case .download: DownloadScreen(model: model, tab: $downloadTab)
        case .settings: SettingsScreen(model: model, tab: $settingsTab)
        }
    }

    private var topBar: some View {
        HStack(spacing: M3.Space.s) {
            if screen != .home {
                Button { go(.home) } label: { Image(systemName: "arrow.left").frame(width: 44, height: 36) }
                    .accessibilityLabel("Back")
            }
            Text(title).font(M3.TypeScale.titleMedium).lineLimit(1)
            Spacer()
            icon("folder.fill", "Versions", .versions)
            Button { model.backend?.showAccounts(peopleAnchor) } label: {
                Image(systemName: "person.2.fill").frame(width: 44, height: 36)
            }
            .background(Anchor(view: peopleAnchor))
            .accessibilityLabel("Accounts")
            icon("arrow.down.to.line", "Download", .download)
            icon("gearshape.fill", "Settings", .settings)
        }
        .foregroundColor(M3.Color.onSurface)
        .padding(.horizontal, M3.Space.l).padding(.vertical, M3.Space.s)
        .background(.ultraThinMaterial)
    }

    private func go(_ d: Destination) { withAnimation(M3.Motion.spatialDefault) { screen = d } }

    private func icon(_ name: String, _ label: String, _ d: Destination) -> some View {
        Button { go(d) } label: {
            HStack(spacing: M3.Space.xs) {
                Image(systemName: name)
                if screen == d { Text(label).font(M3.TypeScale.labelLarge) }
            }
            .padding(.horizontal, M3.Space.m).frame(height: 36)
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

/// Invisible UIKit view used as the popover anchor for the account list.
private struct Anchor: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Account card, version selector and the Play button.
struct LaunchPanel: View {
    @ObservedObject var model: LauncherModel
    var chooseVersion: () -> Void
    @State private var accountAnchor = UIView()

    var body: some View {
        VStack(spacing: M3.Space.s) {
            Spacer(minLength: 0)
            Button { model.backend?.showAccounts(accountAnchor) } label: {
                Label(model.account ?? "Add Account", systemImage: model.account == nil ? "plus" : "person.fill").lineLimit(1)
            }
            .buttonStyle(M3ButtonStyle(container: M3.Color.surfaceContainer, content: M3.Color.onSurface, height: 48))
            .background(Anchor(view: accountAnchor))
            Button(action: chooseVersion) {
                HStack {
                    Text(model.target?.title ?? "No installed versions").lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                }
            }
            .buttonStyle(M3ButtonStyle(container: M3.Color.surfaceContainer, content: M3.Color.onSurface, height: 48))
            if model.busy {
                M3WavyProgress(value: model.progress)
                Text(model.status).font(M3.TypeScale.bodyMedium).foregroundColor(M3.Color.onSurfaceVariant).lineLimit(2)
            }
            Button { model.play() } label: {
                Label(model.busy ? "Downloading" : "Launch Game", systemImage: "play.fill")
            }
            .buttonStyle(M3ButtonStyle(height: 52))
            .disabled(model.busy || model.target == nil)
            .opacity(model.target == nil ? 0.38 : 1)
        }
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
