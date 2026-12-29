import SwiftUI
import ARKit

@main struct RealityHomeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var store = Store()
    var body: some Scene { WindowGroup { RootView().environment(store).preferredColorScheme(.dark) } }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @AppStorage("mode") private var mode = ""
    var body: some View {
        if mode.isEmpty {
            VStack(spacing: 20) {
                Text("REALITY HOME").font(.largeTitle.bold())
                Text("Щипок большим и указательным пальцем нажимает кнопки. Удерживайте на заголовке окна, чтобы перенести его.")
                    .multilineTextAlignment(.center)
                Button("MR / AR с камерой") { mode = "ar" }
                    .disabled(!ARWorldTrackingConfiguration.isSupported)
                if !ARWorldTrackingConfiguration.isSupported { Text("AR на этом устройстве недоступен") }
                Button("VR-очки") { mode = "vr" }
                    .disabled(!ARWorldTrackingConfiguration.isSupported)
                Button("Обычный экран") { mode = "screen" }
            }.buttonStyle(.borderedProminent).padding()
        } else if mode == "vr" && ARWorldTrackingConfiguration.isSupported {
            VRScreen { mode = "" }
        } else {
            HomeView(useAR: mode == "ar" && ARWorldTrackingConfiguration.isSupported) { mode = "" }
        }
    }
}
