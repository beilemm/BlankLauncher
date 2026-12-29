import SwiftUI
import SceneKit

/// Player model with both skin layers, turned slightly like the Zalith home screen.
struct SkinView: View {
    let name: String
    @State var scene: SCNScene?

    var body: some View {
        ZStack {
            if let scene = scene {
                ClearSceneView(scene: scene)
                    .transition(.blurPage)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Player skin")
        .task(id: name) {
            // The last good skin is cached so the model also shows offline.
            let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("blank-skin-" + name.filter { $0.isLetter || $0.isNumber || $0 == "_" })
            var data = try? Data(contentsOf: cache)
            if let url = URL(string: "https://mc-heads.net/skin/" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")),
               let result = try? await URLSession.shared.data(from: url),
               (result.1 as? HTTPURLResponse)?.statusCode == 200 {
                data = result.0
                try? result.0.write(to: cache)
            }
            guard let image = data.flatMap({ UIImage(data: $0) })?.cgImage else { return }
            withAnimation(M3.Motion.spatialDefault) { scene = Self.build(image) }
        }
    }

    private struct Part {
        let u, v, w, h, d: Int
        let x, y: Float
        let inflate: CGFloat
    }

    private static func build(_ skin: CGImage) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        let legacy = skin.height < 64
        // Head, body, right arm, left arm, right leg, left leg. Old 64x32 skins reuse the right limbs.
        var parts = [
            Part(u: 0, v: 0, w: 8, h: 8, d: 8, x: 0, y: 10, inflate: 0),
            Part(u: 16, v: 16, w: 8, h: 12, d: 4, x: 0, y: 0, inflate: 0),
            Part(u: 40, v: 16, w: 4, h: 12, d: 4, x: -6, y: 0, inflate: 0),
            Part(u: legacy ? 40 : 32, v: legacy ? 16 : 48, w: 4, h: 12, d: 4, x: 6, y: 0, inflate: 0),
            Part(u: 0, v: 16, w: 4, h: 12, d: 4, x: -2, y: -12, inflate: 0),
            Part(u: legacy ? 0 : 16, v: legacy ? 16 : 48, w: 4, h: 12, d: 4, x: 2, y: -12, inflate: 0),
        ]
        if !legacy {
            parts += [
                Part(u: 32, v: 0, w: 8, h: 8, d: 8, x: 0, y: 10, inflate: 0.8),
                Part(u: 16, v: 32, w: 8, h: 12, d: 4, x: 0, y: 0, inflate: 0.5),
                Part(u: 40, v: 32, w: 4, h: 12, d: 4, x: -6, y: 0, inflate: 0.5),
                Part(u: 48, v: 48, w: 4, h: 12, d: 4, x: 6, y: 0, inflate: 0.5),
                Part(u: 0, v: 32, w: 4, h: 12, d: 4, x: -2, y: -12, inflate: 0.5),
                Part(u: 0, v: 48, w: 4, h: 12, d: 4, x: 2, y: -12, inflate: 0.5),
            ]
        }
        let model = SCNNode()
        for p in parts {
            let box = SCNBox(width: CGFloat(p.w) + p.inflate, height: CGFloat(p.h) + p.inflate,
                             length: CGFloat(p.d) + p.inflate, chamferRadius: 0)
            // SceneKit face order: front, right (+x), back, left (-x), top, bottom.
            let faces: [CGRect] = [
                CGRect(x: p.u + p.d, y: p.v + p.d, width: p.w, height: p.h),
                CGRect(x: p.u + p.d + p.w, y: p.v + p.d, width: p.d, height: p.h),
                CGRect(x: p.u + 2 * p.d + p.w, y: p.v + p.d, width: p.w, height: p.h),
                CGRect(x: p.u, y: p.v + p.d, width: p.d, height: p.h),
                CGRect(x: p.u + p.d, y: p.v, width: p.w, height: p.d),
                CGRect(x: p.u + p.d + p.w, y: p.v, width: p.w, height: p.d),
            ]
            box.materials = faces.map { rect -> SCNMaterial in
                let m = SCNMaterial()
                m.diffuse.contents = skin.cropping(to: rect)
                m.diffuse.magnificationFilter = .nearest
                m.diffuse.minificationFilter = .nearest
                m.diffuse.mipFilter = .none
                // See-through pixels of the outer layer must not hide what is behind them.
                if p.inflate > 0 {
                    m.isDoubleSided = true
                    m.shaderModifiers = [.fragment: "#pragma body\nif (_output.color.a < 0.5) { discard_fragment(); }"]
                }
                return m
            }
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(p.x, p.y, 0)
            model.addChildNode(node)
        }
        model.eulerAngles = SCNVector3(0, -0.45, 0)
        scene.rootNode.addChildNode(model)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 36
        camera.position = SCNVector3(0, 8, 60)
        camera.eulerAngles = SCNVector3(-0.14, 0, 0)
        scene.rootNode.addChildNode(camera)
        return scene
    }
}

/// SwiftUI's SceneView paints an opaque white backdrop; SCNView can be transparent.
private struct ClearSceneView: UIViewRepresentable {
    let scene: SCNScene

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        view.scene = scene
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if view.scene !== scene { view.scene = scene }
    }
}
