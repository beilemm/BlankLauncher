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
    private var timer: Timer?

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
                    self.target = .version(latest.id)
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

enum Destination { case home, versions, download, renderer, settings }

/// Zalith-style shell: top bar on every screen, launch card on the home screen.
struct LauncherShell: View {
    @StateObject var model: LauncherModel
    @State private var screen = Destination.home
    @State private var peopleAnchor = UIView()
    @AppStorage("blank.theme") private var theme = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: M3.Space.l) {
                if screen == .home {
                    Text("Blank Launcher").font(M3.TypeScale.titleLarge)
                } else {
                    icon("house.fill", "Home", .home)
                }
                Spacer()
                Button { model.backend?.showAccounts(peopleAnchor) } label: {
                    Image(systemName: "person.2.fill").frame(width: 44, height: 36)
                }.background(Anchor(view: peopleAnchor))
                icon("arrow.down.to.line", "Download", .download)
                icon("cpu", "Renderer", .renderer)
                icon("gearshape.fill", "Settings", .settings)
            }
            .foregroundColor(M3.Color.onSurface)
            .padding(.horizontal, M3.Space.l).padding(.vertical, M3.Space.s)
            .background(M3.Color.surfaceContainer)
            switch screen {
            case .home:
                HStack(spacing: M3.Space.m) {
                    Spacer()
                    VStack(spacing: M3.Space.s) {
                        LaunchPanel(model: model)
                        HStack {
                            Button("Versions") { screen = .versions }
                            Spacer()
                            Button("Profile settings") { model.backend?.openClassic(1) }
                        }.padding(.horizontal, M3.Space.l)
                    }.frame(maxWidth: 340)
                }.padding(M3.Space.m).frame(maxHeight: .infinity)
            case .versions: VersionsScreen(model: model)
            case .download: DownloadScreen(model: model)
            case .renderer: RendererScreen(model: model)
            case .settings: SettingsScreen(model: model)
            }
        }
        .background(M3.Color.surface.ignoresSafeArea())
        .tint(M3.Color.primary)
        .id(theme)
    }

    private func icon(_ name: String, _ label: String, _ d: Destination) -> some View {
        Button { screen = d } label: {
            Image(systemName: name).frame(width: 44, height: 36)
                .background(Capsule().fill(screen == d && d != .home ? M3.Color.primaryContainer : SwiftUI.Color.clear))
        }.accessibilityLabel(label)
    }
}

/// Invisible UIKit view used as the popover anchor for the account list.
private struct Anchor: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Account, selected version and the large Play button.
struct LaunchPanel: View {
    @ObservedObject var model: LauncherModel
    @State private var accountAnchor = UIView()

    var body: some View {
        VStack(spacing: M3.Space.m) {
            Button { model.backend?.showAccounts(accountAnchor) } label: {
                Label(model.account ?? "Sign in", systemImage: "person.crop.circle.fill").lineLimit(1)
            }
            .buttonStyle(M3ButtonStyle(container: M3.Color.secondaryContainer,
                                       content: M3.Color.onSecondaryContainer, height: 48))
            .background(Anchor(view: accountAnchor))
            Text(model.target?.title ?? "No version selected")
                .font(M3.TypeScale.titleMedium).foregroundColor(M3.Color.onSurfaceVariant).lineLimit(1)
            if model.busy {
                M3WavyProgress(value: model.progress)
                Text(model.status).font(M3.TypeScale.bodyMedium).foregroundColor(M3.Color.onSurfaceVariant).lineLimit(2)
            }
            Button { model.play() } label: {
                Label(model.busy ? "Downloading" : "Play", systemImage: "play.fill")
            }
            .buttonStyle(M3ButtonStyle(height: 64))
            .disabled(model.busy || model.target == nil)
            .opacity(model.target == nil ? 0.38 : 1)
        }
        .padding(M3.Space.m)
        .background(RoundedRectangle(cornerRadius: M3.Shape.extraLarge, style: .continuous)
            .fill(M3.Color.surfaceContainerHigh))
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
