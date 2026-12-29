import SwiftUI
import SceneKit
import ARKit
import GameController

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var mask: UIInterfaceOrientationMask = .portrait
    func application(_ app: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Self.mask }

    static func rotate(_ new: UIInterfaceOrientationMask) {
        mask = new
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: new))
    }
}

/// Общая сцена для двух глаз. Положение головы берётся из ARKit.
final class VRWorld {
    let scene = SCNScene()
    let eyes: [SCNNode]
    var exit: () -> Void = {}
    private let head = SCNNode(), menu = SCNNode(), cubes = SCNNode(), dot = SCNNode()
    private let session = ARSession()
    private let tracker = HandTracker()
    private var pinch = PinchDetector()
    private var frame: ARFrame?
    private var handSeen: TimeInterval = 0
    private var focused: SCNNode?
    private var focusStart: TimeInterval = 0
    private var fired = false
    private var centered = false
    private let gamepad = Gamepad()
    private var padConnected = false
    private let hands = [VRHand(side: -1), VRHand(side: 1)]
    private var handsActive = false
    private var aim = SIMD2<Float>.zero // углы курсора относительно взгляда

    init() {
        eyes = [-0.032, 0.032].map { x in
            let n = SCNNode()
            n.camera = SCNCamera()
            n.camera?.fieldOfView = 80
            n.camera?.zNear = 0.05
            n.position.x = Float(x)
            return n
        }
        eyes.forEach { head.addChildNode($0) }
        for (i, h) in hands.enumerated() {
            h.simdPosition = SIMD3(i == 0 ? -0.14 : 0.14, -0.15, -0.42)
            h.isHidden = true
            head.addChildNode(h)
        }
        scene.background.contents = UIColor(red: 0.03, green: 0.03, blue: 0.12, alpha: 1)
        for i in -10...10 {
            for alongX in [true, false] {
                let line = SCNNode(geometry: SCNBox(width: alongX ? 10 : 0.01, height: 0.002, length: alongX ? 0.01 : 10, chamferRadius: 0))
                line.geometry?.firstMaterial?.diffuse.contents = UIColor.systemIndigo
                line.geometry?.firstMaterial?.lightingModel = .constant
                line.position = SCNVector3(alongX ? 0 : Float(i) / 2, -1.4, alongX ? Float(i) / 2 : 0)
                scene.rootNode.addChildNode(line)
            }
        }
        for (i, title) in ["Куб", "Очистить", "Центр", "Выход"].enumerated() {
            let plane = SCNPlane(width: 0.22, height: 0.14)
            plane.cornerRadius = 0.025
            plane.firstMaterial?.diffuse.contents = Self.label(title)
            plane.firstMaterial?.lightingModel = .constant
            let node = SCNNode(geometry: plane)
            node.name = title
            node.position = SCNVector3((Float(i) - 1.5) * 0.25, 0, 0)
            menu.addChildNode(node)
        }
        dot.geometry = SCNSphere(radius: 0.008)
        dot.geometry?.firstMaterial?.lightingModel = .constant
        dot.geometry?.firstMaterial?.readsFromDepthBuffer = false
        dot.renderingOrder = 10
        [head, menu, cubes, dot].forEach { scene.rootNode.addChildNode($0) }
    }

    private static func label(_ text: String) -> UIImage {
        let size = CGSize(width: 440, height: 280)
        return UIGraphicsImageRenderer(size: size).image { c in
            UIColor(white: 0.18, alpha: 1).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            let attr: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 68), .foregroundColor: UIColor.white]
            let t = (text as NSString).size(withAttributes: attr)
            (text as NSString).draw(at: CGPoint(x: (size.width - t.width) / 2, y: (size.height - t.height) / 2), withAttributes: attr)
        }
    }

    private var viewport: CGSize {
        let s = UIScreen.main.bounds.size
        return CGSize(width: max(s.width, s.height), height: min(s.width, s.height))
    }

    func start() {
        AppDelegate.rotate(.landscapeRight)
        UIApplication.shared.isIdleTimerDisabled = true
        tracker.orientation = .landscapeRight
        tracker.viewport = viewport
        tracker.onFrame = { [weak self] in self?.update($0) }
        tracker.onHand = { [weak self] in self?.hand($0, ratio: $1, time: $2) }
        session.delegate = tracker
        session.run(ARWorldTrackingConfiguration(), options: [.resetTracking])
        gamepad.start { [weak self] in self?.pad($0) }
    }
    func stop() {
        session.pause()
        gamepad.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        AppDelegate.rotate(.portrait)
    }

    private func update(_ f: ARFrame) {
        frame = f
        head.simdTransform = f.camera.viewMatrix(for: .landscapeRight).inverse
        if !centered, case .normal = f.camera.trackingState { recenter(); centered = true }
        // Без руки в кадре работает выбор взглядом.
        if handsActive {
            point(simd_normalize(hands[1].simdWorldPosition - head.simdWorldPosition), time: f.timestamp, gaze: false)
            return
        }
        if f.timestamp - handSeen > 0.5 {
            let d = head.simdWorldTransform * SIMD4<Float>(tan(aim.x), tan(aim.y), -1, 0)
            point(simd_normalize(SIMD3(d.x, d.y, d.z)), time: f.timestamp, gaze: !padConnected)
        }
    }

    private func pad(_ state: PadState?) {
        padConnected = state != nil
        handsActive = state?.hands.count == 2
        hands.forEach { $0.isHidden = !handsActive }
        if !handsActive { hands.forEach { $0.held = nil } }
        guard let state else { aim = .zero; return }
        if handsActive {
            for (hand, input) in zip(hands, state.hands) { drive(hand, input) }
        }
        let step = SIMD2(Float(state.stick.dx), Float(state.stick.dy)) * 0.015
        if !handsActive { aim = simd_clamp(aim + step, SIMD2(repeating: -0.6), SIMD2(repeating: 0.6)) }
        if state.pressed.contains(GCInputButtonA) { activate(focused) }
        if state.pressed.contains(GCInputButtonB) { cubes.childNodes.last?.removeFromParentNode() }
        if state.pressed.contains(GCInputButtonX) { activate(menu.childNode(withName: "Куб", recursively: false)) }
        if state.pressed.contains(GCInputButtonY) { aim = .zero; recenter() }
    }

    private func drive(_ hand: VRHand, _ input: (stick: CGVector, depth: Bool, grab: Bool)) {
        let x = Float(input.stick.dx) * 0.008, y = Float(input.stick.dy) * 0.008
        // L или R: стик вверх/вниз двигает руку вперёд/назад.
        let move = input.depth ? SIMD3(x, 0, -y) : SIMD3(x, y, 0)
        hand.simdPosition = simd_clamp(hand.simdPosition + move, SIMD3(-0.4, -0.35, -0.8), SIMD3(0.4, 0.25, -0.25))
        hand.animate(grab: input.grab)
        let here = hand.simdWorldPosition
        if input.grab && !hand.wasGrabbing {
            let from = head.simdWorldPosition
            let ray = scene.rootNode.hitTestWithSegment(from: SCNVector3(from),
                to: SCNVector3(from + simd_normalize(here - from) * 3), options: nil).map(\.node)
            // Сначала куб у самой кисти, затем то, что находится за ней по линии взгляда.
            if let near = cubes.childNodes.first(where: { simd_distance($0.simdWorldPosition, here) < 0.2 }) {
                hand.held = near
            } else if let hit = ray.first(where: { $0.parent === menu || $0.parent === cubes }) {
                if hit.parent === menu { activate(hit) } else { hand.held = hit }
            }
        }
        if !input.grab { hand.held = nil }
        hand.held?.simdPosition = here + head.simdWorldFront * 0.09
        hand.wasGrabbing = input.grab
    }

    private func hand(_ p: CGPoint?, ratio: CGFloat?, time: TimeInterval) {
        let event = pinch.update(ratio: ratio, time: time, hold: 0.15)
        guard !handsActive, let p, let camera = frame?.camera else { return }
        handSeen = time
        let size = viewport
        let m = camera.projectionMatrix(for: .landscapeRight, viewportSize: size, zNear: 0.01, zFar: 100)
        let x = Float(2 * p.x / size.width - 1) / m[0][0]
        let y = Float(1 - 2 * p.y / size.height) / m[1][1]
        let d = head.simdWorldTransform * SIMD4<Float>(x, y, -1, 0)
        point(simd_normalize(SIMD3(d.x, d.y, d.z)), time: time, gaze: false)
        if event == .began { activate(focused) }
    }

    private func point(_ direction: SIMD3<Float>, time: TimeInterval, gaze: Bool) {
        let from = head.simdWorldPosition
        dot.simdPosition = from + direction * 1.0
        let hit = scene.rootNode.hitTestWithSegment(from: SCNVector3(from), to: SCNVector3(from + direction * 3), options: nil)
            .first { $0.node.parent === menu }?.node
        if hit !== focused {
            focused?.scale = SCNVector3(1, 1, 1)
            hit?.scale = SCNVector3(1.15, 1.15, 1)
            focused = hit; focusStart = time; fired = false
        }
        dot.geometry?.firstMaterial?.diffuse.contents = gaze ? UIColor.white : UIColor.cyan
        if gaze, !fired, time - focusStart > 1.5 { fired = true; activate(hit) }
    }

    private func activate(_ node: SCNNode?) {
        switch node?.name {
        case "Куб":
            let cube = SCNNode(geometry: SCNBox(width: 0.12, height: 0.12, length: 0.12, chamferRadius: 0.015))
            cube.geometry?.firstMaterial?.diffuse.contents = UIColor.systemTeal
            cube.geometry?.firstMaterial?.emission.contents = UIColor(white: 0.15, alpha: 1)
            cube.simdPosition = head.simdWorldPosition + head.simdWorldFront * 1.2 + SIMD3(0, -0.25, 0)
            cube.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 8)))
            cubes.addChildNode(cube)
        case "Очистить": cubes.childNodes.forEach { $0.removeFromParentNode() }
        case "Центр": recenter()
        case "Выход": exit()
        default: break
        }
    }

    private func recenter() {
        var f = head.simdWorldFront
        f.y = 0
        guard simd_length(f) > 0.1 else { return }
        f = simd_normalize(f)
        menu.simdPosition = head.simdWorldPosition + f * 1.1 + SIMD3(0, -0.1, 0)
        menu.simdEulerAngles = SIMD3(0, atan2(-f.x, -f.z), 0)
    }
}

struct EyeView: UIViewRepresentable {
    let scene: SCNScene, eye: SCNNode
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = scene
        v.pointOfView = eye
        v.autoenablesDefaultLighting = true
        v.isPlaying = true
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {}
}

struct VRScreen: View {
    let exit: () -> Void
    @State private var world = VRWorld()
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { EyeView(scene: world.scene, eye: world.eyes[$0]) }
        }
        .background(.black).ignoresSafeArea().statusBarHidden()
        .onTapGesture(count: 2) { exit() }
        .onAppear { world.exit = exit; world.start() }
        .onDisappear { world.stop() }
    }
}
