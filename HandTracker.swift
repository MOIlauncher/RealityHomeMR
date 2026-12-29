import ARKit
import Vision

/// 2D-трекинг одной руки (Vision). Глубина не измеряется.
final class HandTracker: NSObject, ARSessionDelegate {
    weak var store: Store?
    var viewport: CGSize = .zero
    var orientation: UIInterfaceOrientation = .portrait
    var onFrame: ((ARFrame) -> Void)?
    var onHand: ((CGPoint?, CGFloat?, TimeInterval) -> Void)?
    private let queue = DispatchQueue(label: "hand")
    private var busy = false
    private var last: TimeInterval = 0

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        onFrame?(frame)
        guard !busy, frame.timestamp - last > 1.0 / 20, viewport != .zero else { return }
        busy = true; last = frame.timestamp
        let buffer = frame.capturedImage, time = frame.timestamp, size = viewport
        let portrait = orientation == .portrait
        let transform = frame.displayTransform(for: orientation, viewportSize: size)
        queue.async { [weak self] in
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 1
            try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: portrait ? .right : .up).perform([request])
            let points = try? request.results?.first?.recognizedPoints(.all)
            func screen(_ j: VNHumanHandPoseObservation.JointName) -> CGPoint? {
                guard let p = points?[j], p.confidence > 0.4 else { return nil }
                let sensor = portrait ? CGPoint(x: 1 - p.location.y, y: 1 - p.location.x)
                                      : CGPoint(x: p.location.x, y: 1 - p.location.y)
                let n = sensor.applying(transform)
                return CGPoint(x: n.x * size.width, y: n.y * size.height)
            }
            var cursor: CGPoint?, ratio: CGFloat?
            if let t = screen(.thumbTip), let i = screen(.indexTip),
               let w = screen(.wrist), let m = screen(.middleMCP) {
                cursor = CGPoint(x: (t.x + i.x) / 2, y: (t.y + i.y) / 2)
                ratio = hypot(t.x - i.x, t.y - i.y) / max(hypot(w.x - m.x, w.y - m.y), 1)
            }
            DispatchQueue.main.async {
                self?.onHand?(cursor, ratio, time)
                self?.busy = false
            }
        }
    }
    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        if case .normal = camera.trackingState { store?.status = "Отслеживание в норме" }
        else { store?.status = "Медленно осмотрите комнату" }
    }
    func session(_ session: ARSession, didFailWithError error: Error) {
        store?.status = "Ошибка AR: \(error.localizedDescription). Проверьте доступ к камере."
    }
}
