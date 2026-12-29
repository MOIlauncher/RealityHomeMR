import SceneKit
import UIKit

/// Процедурная модель кисти: ладонь, запястье и пять пальцев с тремя суставами.
final class VRHand: SCNNode {
    var held: SCNNode?
    var wasGrabbing = false
    private var joints: [(node: SCNNode, bend: Float)] = []
    private var curl: Float = 0

    private static func material(_ color: UIColor, glow: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = 0.35
        m.roughness.contents = 0.3
        if glow { m.emission.contents = color }
        return m
    }
    private let skin = VRHand.material(UIColor(white: 0.75, alpha: 1))
    private let accent = VRHand.material(.cyan, glow: true)

    init(side: Float) { // -1 левая, 1 правая
        super.init()
        let palm = part(SCNBox(width: 0.084, height: 0.028, length: 0.09, chamferRadius: 0.013), skin, self)
        palm.position.z = 0.005
        let wrist = part(SCNCylinder(radius: 0.027, height: 0.075), skin, self)
        wrist.eulerAngles.x = .pi / 2
        wrist.position.z = 0.08
        let cuff = part(SCNTorus(ringRadius: 0.029, pipeRadius: 0.004), accent, self)
        cuff.eulerAngles.x = .pi / 2
        cuff.position.z = 0.095
        // От указательного пальца к мизинцу.
        let fingers: [(x: Float, length: Float, radius: CGFloat)] =
            [(-0.030, 0.082, 0.0105), (-0.009, 0.090, 0.011), (0.012, 0.084, 0.0103), (0.031, 0.066, 0.009)]
        for f in fingers {
            finger(at: SCNVector3(f.x * side, 0, -0.038), lengths: [0.45, 0.31, 0.24].map { $0 * f.length },
                   radius: f.radius, yaw: -f.x * side * 2)
        }
        finger(at: SCNVector3(-0.036 * side, -0.006, 0.022), lengths: [0.038, 0.030, 0.024], radius: 0.0125,
               yaw: 0.75 * side, bend: 0.55)
    }
    required init?(coder: NSCoder) { nil }

    @discardableResult
    private func part(_ geometry: SCNGeometry, _ material: SCNMaterial, _ parent: SCNNode) -> SCNNode {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        parent.addChildNode(node)
        return node
    }

    private func finger(at position: SCNVector3, lengths: [Float], radius: CGFloat, yaw: Float, bend: Float = 1) {
        let base = SCNNode()
        base.position = position
        base.eulerAngles.y = yaw
        addChildNode(base)
        var parent = base, r = radius
        for (i, length) in lengths.enumerated() {
            let joint = SCNNode()
            if i > 0 { joint.position.z = -lengths[i - 1] }
            parent.addChildNode(joint)
            part(SCNSphere(radius: r * 1.04), i == 0 ? accent : skin, joint)
            let bone = part(SCNCapsule(capRadius: r, height: CGFloat(length) + 2 * r), skin, joint)
            bone.eulerAngles.x = .pi / 2
            bone.position.z = -length / 2
            joints.append((joint, bend))
            parent = joint
            r *= 0.9
        }
    }

    /// Плавно сгибает или разгибает пальцы.
    func animate(grab: Bool) {
        curl += ((grab ? 1 : 0.12) - curl) * 0.2
        for j in joints { j.node.eulerAngles.x = -curl * 1.25 * j.bend }
    }
}
