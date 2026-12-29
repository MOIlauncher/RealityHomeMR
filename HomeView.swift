import SwiftUI
import WebKit

struct HomeView: View {
    @Environment(Store.self) private var store
    let useAR: Bool
    let exit: () -> Void

    var body: some View {
        ZStack {
            Color.clear.onAppear { store.gamepad.start { store.pad($0) } }
                .onDisappear { store.gamepad.stop() }
            if useAR { ARContainer(store: store).ignoresSafeArea() }
            else { LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
            VStack {
                TimelineView(.everyMinute) { c in
                    Text(c.date, format: .dateTime.day().month().hour().minute()).font(.title2.bold())
                }
                if useAR { Text(store.status).font(.caption) }
                Spacer()
                HStack {
                    button("Дом", "house") { store.windows.removeAll() }
                    button("Браузер", "globe") { store.open(.browser) }
                    button("Настройки", "gear") { store.open(.settings) }
                    if useAR {
                        button("Куб", "cube") { store.placeCube() }
                        button("Сброс", "arrow.counterclockwise") { store.resetRoom() }
                    }
                    button("Режим", "rectangle.2.swap") { store.windows.removeAll(); exit() }
                }.padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
            }
            ForEach(Array(store.windows.enumerated()), id: \.element.id) { i, w in
                WindowView(win: w, z: Double(i + 1) * 10).zIndex(Double(i))
            }
            if let c = store.cursor {
                Circle().stroke(.cyan, lineWidth: 3).background(Circle().fill(store.pinching ? .cyan : .clear))
                    .frame(width: 26, height: 26).position(c).ignoresSafeArea()
                    .allowsHitTesting(false).zIndex(100)
            }
        }
    }
    private func button(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack { Image(systemName: icon).font(.title3); Text(title).font(.system(size: 9)) }.frame(width: 48, height: 48)
        }.modifier(Pinchable(id: title, action: action))
    }
}

struct WindowView: View {
    @Environment(Store.self) private var store
    let win: Win; let z: Double
    @State private var large = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(win.id).bold()
                Spacer()
                control("arrow.up.left.and.arrow.down.right", "size") { large.toggle() }
                control("xmark", "close") { store.close(win.id) }
            }
            .padding(10).contentShape(Rectangle())
            .modifier(Pinchable(id: win.id + "title", z: z + 1, drag: win.id))
            .gesture(DragGesture(coordinateSpace: .global).onChanged { store.focus(win.id); store.move(win.id, to: CGPoint(x: $0.location.x, y: $0.location.y + (large ? 220 : 150))) })
            Group {
                if win.kind == .browser { BrowserView() } else { SettingsView() }
            }.frame(maxHeight: .infinity)
        }
        .frame(width: large ? 370 : 300, height: large ? 480 : 340)
        .background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 22))
        .modifier(Pinchable(id: win.id, z: z))
        .shadow(radius: 20).position(win.center)
    }
    private func control(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 36, height: 30) }
            .modifier(Pinchable(id: win.id + name, z: z + 2, action: action))
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @AppStorage("hold") private var hold = 0.2
    @State private var planes = false
    var body: some View {
        Form {
            Text("Задержка щипка: \(hold, specifier: "%.1f") с")
            Slider(value: $hold, in: 0...1, step: 0.1)
            Toggle("Показывать поверхности", isOn: $planes).onChange(of: planes) { store.showPlanes(planes) }
        }
    }
}

struct BrowserView: View {
    @State private var web = WKWebView()
    @State private var address = ""
    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Button { web.goBack() } label: { Image(systemName: "chevron.left") }
                Button { web.goForward() } label: { Image(systemName: "chevron.right") }
                TextField("Адрес сайта", text: $address).textInputAutocapitalization(.never)
                    .keyboardType(.URL).onSubmit(load)
                Button { web.reload() } label: { Image(systemName: "arrow.clockwise") }
            }.padding(.horizontal, 8)
            WebView(web: web)
        }.onAppear { if web.url == nil { address = "apple.com"; load() } }
    }
    private func load() {
        let text = address.contains("://") ? address : "https://" + address
        if let url = URL(string: text) { web.load(URLRequest(url: url)) }
    }
}
struct WebView: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
