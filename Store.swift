import SwiftUI
import RealityKit
import ARKit
import GameController

enum AppKind: String, CaseIterable { case browser = "Браузер", settings = "Настройки" }
struct Win: Identifiable { let kind: AppKind; var center: CGPoint; var id: String { kind.rawValue } }
struct Target { var rect: CGRect; var z: Double; var action: (() -> Void)?; var drag: String? }

@Observable final class Store {
    var windows: [Win] = []
    var cursor: CGPoint?
    var pinching = false
    var status = "Запуск"
    @ObservationIgnored var targets: [String: Target] = [:]
    @ObservationIgnored weak var arView: ARView?
    @ObservationIgnored private var detector = PinchDetector()
    @ObservationIgnored private var dragging: (id: String, offset: CGSize)?

    @ObservationIgnored let gamepad = Gamepad()
    @ObservationIgnored private var padActive = false
    @ObservationIgnored private var padDown = false

    func pad(_ state: PadState?) {
        guard let state else {
            if padDown { padDown = false; pinching = false; handle(.ended) }
            padActive = false
            return
        }
        let moving = state.stick != .zero
        if moving || state.a || padDown {
            padActive = true
            let s = UIScreen.main.bounds
            let c = cursor ?? CGPoint(x: s.midX, y: s.midY)
            cursor = CGPoint(x: min(max(c.x + state.stick.dx * 9, 0), s.width),
                             y: min(max(c.y - state.stick.dy * 9, 0), s.height))
            let event: PinchEvent = state.a ? (padDown ? .moved : .began) : (padDown ? .ended : .none)
            padDown = state.a
            pinching = state.a
            handle(event)
        }
        if state.pressed.contains(GCInputButtonB), let top = windows.last { close(top.id) }
        if state.pressed.contains(GCInputButtonX) { placeCube() }
        if state.pressed.contains(GCInputButtonY) { windows.removeAll() }
    }
    func open(_ kind: AppKind) {
        if windows.contains(where: { $0.kind == kind }) { focus(kind.rawValue) }
        else { windows.append(Win(kind: kind, center: CGPoint(x: 200, y: 330))) }
    }
    func focus(_ id: String) {
        guard let i = windows.firstIndex(where: { $0.id == id }) else { return }
        windows.append(windows.remove(at: i))
    }
    func close(_ id: String) { windows.removeAll { $0.id == id } }
    func move(_ id: String, to p: CGPoint) {
        guard let i = windows.firstIndex(where: { $0.id == id }) else { return }
        let s = UIScreen.main.bounds
        windows[i].center = CGPoint(x: min(max(p.x, 40), s.width - 40), y: min(max(p.y, 200), s.height - 100))
    }
    func hand(_ point: CGPoint?, ratio: CGFloat?, time: TimeInterval) {
        // Пока руки нет в кадре, курсором владеет контроллер.
        if padDown || (padActive && point == nil) { return }
        padActive = false
        if let point, let old = cursor {
            cursor = CGPoint(x: old.x + (point.x - old.x) * 0.5, y: old.y + (point.y - old.y) * 0.5)
        } else { cursor = point }
        let hold = UserDefaults.standard.object(forKey: "hold") as? Double ?? 0.2
        let event = detector.update(ratio: ratio, time: time, hold: hold)
        pinching = detector.active
        handle(event)
    }
    private func handle(_ event: PinchEvent) {
        switch event {
        case .began:
            guard let c = cursor,
                  let hit = targets.values.filter({ $0.rect.contains(c) }).max(by: { $0.z < $1.z }) else { return }
            if let id = hit.drag, let w = windows.first(where: { $0.id == id }) {
                focus(id)
                dragging = (id, CGSize(width: w.center.x - c.x, height: w.center.y - c.y))
            } else { hit.action?() }
        case .moved:
            if let d = dragging, let c = cursor { move(d.id, to: CGPoint(x: c.x + d.offset.width, y: c.y + d.offset.height)) }
        case .ended: dragging = nil
        case .none: break
        }
    }
    func placeCube() {
        guard let view = arView,
              let hit = view.raycast(from: view.center, allowing: .estimatedPlane, alignment: .any).first
        else { status = "Поверхность не найдена: наведите центр на пол или стол"; return }
        let cube = ModelEntity(mesh: .generateBox(size: 0.1, cornerRadius: 0.01),
                               materials: [SimpleMaterial(color: .cyan, isMetallic: true)])
        cube.position.y = 0.05
        cube.generateCollisionShapes(recursive: false)
        let anchor = AnchorEntity(world: hit.worldTransform)
        anchor.addChild(cube)
        view.scene.addAnchor(anchor)
        view.installGestures([.translation, .rotation, .scale], for: cube)
    }
    func resetRoom() {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        arView?.scene.anchors.removeAll()
        arView?.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }
    func showPlanes(_ on: Bool) {
        if on { arView?.debugOptions.insert(.showAnchorGeometry) }
        else { arView?.debugOptions.remove(.showAnchorGeometry) }
    }
}

/// Регистрирует область, по которой можно «нажать» щипком.
struct Pinchable: ViewModifier {
    @Environment(Store.self) private var store
    let id: String; var z = 0.0; var drag: String? = nil; var action: (() -> Void)? = nil
    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            let r = g.frame(in: .global)
            Color.clear
                .onAppear { save(r) }
                .onChange(of: r) { _, new in save(new) }
                .onChange(of: z) { save(r) }
                .onDisappear { store.targets[id] = nil }
        })
    }
    private func save(_ r: CGRect) { store.targets[id] = Target(rect: r, z: z, action: action, drag: drag) }
}
