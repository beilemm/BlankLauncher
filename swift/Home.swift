import SwiftUI
import UIKit

struct MCVersion: Decodable, Identifiable {
    let id: String
    let type: String
    /// Minecraft 26 and newer only. Old weekly snapshots such as "25w46a" do not parse and are excluded.
    var isSupported: Bool { (Int(id.prefix { $0 != "." }) ?? 0) >= 26 }
}
private struct Manifest: Decodable { let versions: [MCVersion] }

final class HomeModel: ObservableObject {
    weak var backend: BLBackend?
    @Published var versions: [MCVersion] = []
    @Published var selected: String?
    @Published var profiles: [String] = []
    @Published var account: String?
    @Published var busy = false
    @Published var progress = 0.0
    @Published var status = ""
    @Published var loadFailed = false
    private var timer: Timer?

    init(backend: BLBackend) {
        self.backend = backend
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.refresh() }
        load()
    }
    deinit { timer?.invalidate() }

    private func refresh() {
        guard let b = backend else { return }
        account = b.accountName()
        profiles = b.profileNames()
        busy = b.busy()
        progress = b.progressFraction()
        status = b.statusText()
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
                if self.selected == nil { self.selected = self.versions.first { $0.type == "release" }?.id }
            }
        }.resume()
    }
}

/// Invisible UIKit view used as the popover anchor for the account list.
private struct Anchor: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct HomeView: View {
    @StateObject var model: HomeModel
    @State private var channel = 0
    @State private var picking = false
    @State private var accountAnchor = UIView()

    private var shown: [MCVersion] {
        if channel == 2 { return model.profiles.map { MCVersion(id: $0, type: "installed") } }
        return model.versions.filter { $0.type == (channel == 0 ? "release" : "snapshot") }
    }

    // SDL3 versions (26.4+) can't start yet: the core ships no lwjgl-sdl.
    private var unsupported: Bool {
        guard let v = model.selected, v.hasPrefix("26.") else { return false }
        return v.compare("26.4", options: .numeric) != .orderedAscending
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: M3.Space.m) {
                topBar
                if geo.size.width > geo.size.height {
                    HStack(spacing: M3.Space.m) {
                        card { welcome }
                        card { launchPanel }.frame(width: min(300, geo.size.width * 0.36))
                    }
                } else {
                    card { welcome }
                    card { launchPanel }
                }
            }
            .padding(M3.Space.m)
        }
        .background(M3.Color.surface.ignoresSafeArea())
    }

    private var topBar: some View {
        HStack(spacing: M3.Space.l) {
            Text("Blank Launcher").font(M3.TypeScale.titleMedium).lineLimit(1)
            Spacer()
            icon("arrow.down.circle", "Mod installer", 3)
            icon("gamecontroller", "Controls", 2)
            icon("gearshape", "Settings", 0)
        }
        .foregroundColor(M3.Color.onSurface)
    }

    private func icon(_ name: String, _ label: String, _ screen: Int) -> some View {
        Button { model.backend?.openClassic(screen) } label: {
            Image(systemName: name).font(.title3).frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(M3.Space.m)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(M3.Color.surfaceContainer.opacity(0.5)))
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: M3.Space.s) {
            Text("Welcome").font(M3.TypeScale.titleMedium)
            Text("Pick a version on the right, then tap Launch game.").font(M3.TypeScale.bodyMedium)
            Spacer(minLength: 0)
        }
        .foregroundColor(M3.Color.onSurface)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var versions: some View {
        VStack(spacing: M3.Space.m) {
            M3ButtonGroup(options: ["Releases", "Snapshots", "Installed"], selection: $channel)
            versionList
        }
    }

    private var launchPanel: some View {
        VStack(spacing: M3.Space.s) {
            Button { model.backend?.showAccounts(accountAnchor) } label: {
                VStack(spacing: M3.Space.s) {
                    Image(systemName: "person.crop.square.fill").font(.system(size: 48))
                    Text(model.account ?? "Add account").font(M3.TypeScale.titleMedium).lineLimit(1)
                }
                .foregroundColor(M3.Color.onSurface)
            }
            .background(Anchor(view: accountAnchor))
            Spacer(minLength: 0)
            Button { picking = true } label: {
                HStack {
                    Image(systemName: "cube.fill")
                    Text(model.selected ?? "Select version").lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(M3.TypeScale.labelLarge)
                .padding(M3.Space.m)
                .foregroundColor(M3.Color.onSurface)
                .background(RoundedRectangle(cornerRadius: 12).fill(M3.Color.surfaceContainer))
            }
            .sheet(isPresented: $picking) {
                versions.padding(M3.Space.l).background(M3.Color.surface.ignoresSafeArea())
                    .presentationDetents([.large])
            }
            if unsupported {
                Text("Not supported yet (needs SDL3). Pick 26.2.")
                    .font(M3.TypeScale.bodyMedium).multilineTextAlignment(.center)
                    .foregroundColor(.red)
            }
            if model.busy {
                M3WavyProgress(value: model.progress)
                Text(model.status).font(M3.TypeScale.bodyMedium).lineLimit(2)
            }
            Button {
                if let v = model.selected {
                    if model.profiles.contains(v) { model.backend?.playProfile(v) } else { model.backend?.play(v) }
                }
            } label: {
                Label(model.busy ? "Downloading" : "Launch game", systemImage: "play.fill")
            }
            .buttonStyle(M3ButtonStyle(height: 56))
            .disabled(model.busy || model.selected == nil || unsupported)
            .opacity(model.selected == nil || unsupported ? 0.38 : 1)
        }
    }

    private var versionList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(shown) { v in row(v) }
                if model.loadFailed {
                    Button("Couldn't load versions. Retry") { model.load() }.buttonStyle(M3ButtonStyle())
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func row(_ v: MCVersion) -> some View {
        let on = v.id == model.selected
        let big = M3.Shape.extraLarge, little = M3.Shape.extraSmall
        let top = on || v.id == shown.first?.id ? big : little
        let bottom = on || v.id == shown.last?.id ? big : little
        return Button { withAnimation(M3.Motion.spatialDefault) { model.selected = v.id }; picking = false } label: {
            HStack {
                Text(v.id).font(M3.TypeScale.titleMedium)
                Spacer()
                if on { Image(systemName: "checkmark.circle.fill") }
            }
            .padding(.horizontal, M3.Space.xl)
            .frame(minHeight: 64)
            .foregroundColor(on ? M3.Color.onPrimaryContainer : M3.Color.onSurface)
            .background(SegmentShape(top: top, bottom: bottom)
                .fill(on ? M3.Color.primaryContainer : M3.Color.surfaceContainer))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Rounded rectangle with independent, animatable top and bottom radii.
private struct SegmentShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        let t = min(max(top, 0), r.height / 2), b = min(max(bottom, 0), r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + t), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.maxX - b, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - b), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

@objc(BLUIFactory)
public final class BLUIFactory: NSObject {
    @objc(controller:)
    public static func controller(_ backend: AnyObject) -> UIViewController {
        let b = backend as! BLBackend
        return UIHostingController(rootView: HomeView(model: HomeModel(backend: b)))
    }
}
