import SwiftUI
import SceneKit

/// Rotatable 3D player model. Falls back to a plain colored model when no skin is found.
struct SkinView: View {
    let account: String?
    @State private var skin: CGImage?

    var body: some View {
        SceneView(scene: Self.scene(skin), options: [.allowsCameraControl, .autoenablesDefaultLighting])
            .accessibilityLabel("Player skin")
            .task(id: account) {
                skin = nil
                // Offline and demo accounts simply get whatever skin the service returns for the name.
                guard let name = account?.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
                      let url = URL(string: "https://mc-heads.net/skin/" + name),
                      let (data, _) = try? await URLSession.shared.data(from: url) else { return }
                skin = UIImage(data: data)?.cgImage
            }
    }

    private static func scene(_ skin: CGImage?) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        // Texture origin, size in skin pixels (w, h, d), position of the part.
        let parts: [(Int, Int, Int, Int, Int, Float, Float, UIColor)] = [
            (0, 0, 8, 8, 8, 0, 10, .systemBrown),
            (16, 16, 8, 12, 4, 0, 0, .systemTeal),
            (40, 16, 4, 12, 4, -6, 0, .systemTeal),
            (32, 48, 4, 12, 4, 6, 0, .systemTeal),
            (0, 16, 4, 12, 4, -2, -12, .systemIndigo),
            (16, 48, 4, 12, 4, 2, -12, .systemIndigo),
        ]
        for (u, v, w, h, d, x, y, fallback) in parts {
            let box = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: 0)
            // SceneKit face order: front, right, back, left, top, bottom.
            let faces = [(u + d, v + d, w, h), (u + d + w, v + d, d, h), (u + 2 * d + w, v + d, w, h),
                         (u, v + d, d, h), (u + d, v, w, d), (u + d + w, v, w, d)]
            box.materials = faces.map { face in
                let m = SCNMaterial()
                // Old 64x32 skins have no separate left limbs, so those keep the fallback color.
                if let skin = skin, face.1 + face.3 <= skin.height,
                   let crop = skin.cropping(to: CGRect(x: face.0, y: face.1, width: face.2, height: face.3)) {
                    m.diffuse.contents = crop
                } else {
                    m.diffuse.contents = fallback
                }
                m.diffuse.magnificationFilter = .nearest
                return m
            }
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(x, y, 0)
            scene.rootNode.addChildNode(node)
        }
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, -1, 58)
        scene.rootNode.addChildNode(camera)
        return scene
    }
}
