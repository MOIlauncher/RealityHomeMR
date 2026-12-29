import SwiftUI
import RealityKit
import ARKit

struct ARContainer: UIViewRepresentable {
    let store: Store
    func makeCoordinator() -> HandTracker { HandTracker() }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        context.coordinator.store = store
        context.coordinator.onHand = { [weak store] in store?.hand($0, ratio: $1, time: $2) }
        view.session.delegate = context.coordinator
        store.arView = view
        store.resetRoom()
        return view
    }
    func updateUIView(_ view: ARView, context: Context) {
        DispatchQueue.main.async { context.coordinator.viewport = view.bounds.size }
    }
    static func dismantleUIView(_ view: ARView, coordinator: HandTracker) { view.session.pause() }
}
