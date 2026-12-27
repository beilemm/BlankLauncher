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
    @State private var accountAnchor = UIView()

    private var shown: [MCVersion] {
        model.versions.filter { $0.type == (channel == 0 ? "release" : "snapshot") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: M3.Space.l) {
            header
            M3ButtonGroup(options: ["Releases", "Snapshots"], selection: $channel)
            versionList
            if model.busy {
                M3WavyProgress(value: model.progress)
                Text(model.status).font(M3.TypeScale.bodyMedium).foregroundColor(M3.Color.onSurfaceVariant)
            }
            Button {
                if let v = model.selected { model.backend?.play(v) }
            } label: {
                Label(model.busy ? "Downloading" : "Play \(model.selected ?? "")", systemImage: "play.fill")
            }
            .buttonStyle(M3ButtonStyle(height: 72))
            .disabled(model.busy || model.selected == nil)
            .opacity(model.selected == nil ? 0.38 : 1)
        }
        .padding(M3.Space.l)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(M3.Color.surface.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: M3.Space.m) {
            Text("Blank Launcher").font(M3.TypeScale.displaySmall).foregroundColor(M3.Color.onSurface)
            HStack(spacing: M3.Space.s) {
                Text("Java 25")
                    .font(M3.TypeScale.labelLarge)
                    .padding(.horizontal, M3.Space.m)
                    .frame(height: 40)
                    .foregroundColor(M3.Color.onTertiaryContainer)
                    .background(Capsule().fill(M3.Color.tertiaryContainer))
                Button { model.backend?.showAccounts(accountAnchor) } label: {
                    Label(model.account ?? "Sign in", systemImage: "person.fill").lineLimit(1)
                }
                .buttonStyle(M3ButtonStyle(container: M3.Color.secondaryContainer,
                                           content: M3.Color.onSecondaryContainer, height: 40))
                .background(Anchor(view: accountAnchor))
            }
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
        return Button { withAnimation(M3.Motion.spatialDefault) { model.selected = v.id } } label: {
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
