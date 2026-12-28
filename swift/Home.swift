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
                self.versions = list.versions.filter { $0.isSupported }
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

enum Destination: Int, CaseIterable, Identifiable {
    case home, versions, mods, renderer, settings
    var id: Int { rawValue }
    var title: String { ["Home", "Versions", "Mods", "Renderer", "Settings"][rawValue] }
    var icon: String { ["house.fill", "square.stack.3d.up.fill", "puzzlepiece.fill", "cpu.fill", "gearshape.fill"][rawValue] }
}

/// Android-style shell: navigation rail when wide, bottom navigation bar when narrow.
struct LauncherShell: View {
    @StateObject var model: LauncherModel
    @State private var destination = Destination.home

    var body: some View {
        GeometryReader { geo in
            if geo.size.width >= 600 {
                HStack(spacing: 0) {
                    rail
                    screen
                    LaunchPanel(model: model).frame(width: min(280, geo.size.width * 0.32)).padding(M3.Space.m)
                }
            } else {
                VStack(spacing: 0) {
                    screen
                    if destination == .home { LaunchPanel(model: model).padding(.horizontal, M3.Space.l) }
                    bar
                }
            }
        }
        .background(M3.Color.surface.ignoresSafeArea())
        .tint(M3.Color.primary)
    }

    @ViewBuilder private var screen: some View {
        Group {
            switch destination {
            case .home: HomeScreen(model: model)
            case .versions: VersionsScreen(model: model)
            case .mods: ModsScreen(model: model)
            case .renderer: RendererScreen(model: model)
            case .settings: SettingsScreen(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rail: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: M3.Space.m) {
                ForEach(Destination.allCases) { item($0) }
            }
            .padding(.vertical, M3.Space.m)
        }
        .frame(width: 88)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Destination.allCases) { item($0).frame(maxWidth: .infinity) }
        }
        .padding(.vertical, M3.Space.s)
        .background(M3.Color.surfaceContainer.ignoresSafeArea(edges: .bottom))
    }

    private func item(_ d: Destination) -> some View {
        let on = d == destination
        return Button { withAnimation(M3.Motion.spatialFast) { destination = d } } label: {
            VStack(spacing: M3.Space.xs) {
                Image(systemName: d.icon)
                    .frame(width: on ? 56 : 40, height: 32)
                    .background(Capsule().fill(on ? M3.Color.secondaryContainer : SwiftUI.Color.clear))
                Text(d.title).font(M3.TypeScale.labelLarge).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundColor(on ? M3.Color.onSurface : M3.Color.onSurfaceVariant)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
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
