import SwiftUI

@main struct MonPEAApp: App {
    @State private var store = Store()
    @State private var web = WebHost()
    var body: some Scene {
        WindowGroup { RootView().environment(store).environment(web).tint(Color.curve) }
    }
}

enum Onglet: String, Hashable { case accueil, watchlist, patrimoine, budget, ajouter }

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var tab = Onglet(rawValue: UserDefaults.standard.string(forKey: "onglet") ?? "") ?? .accueil // réglable au lancement, pour les captures
    var body: some View {
        // Barre native : c'est iOS qui dessine le Liquid Glass. Le rôle « search » donne le rond séparé, ici le « + ».
        TabView(selection: $tab) {
            Tab("Accueil", systemImage: "house", value: Onglet.accueil) { HomeView() }
            Tab("Watchlist", systemImage: "bookmark", value: Onglet.watchlist) { WebPage(page: "wl") }
            Tab("Patrimoine", systemImage: "chart.xyaxis.line", value: Onglet.patrimoine) { WebPage(page: "pat") }
            Tab("Budget", systemImage: "calendar", value: Onglet.budget) { WebPage(page: "bud") }
            Tab("Ajouter", systemImage: "plus", value: Onglet.ajouter, role: .search) { WebPage(page: "add") }
        }
        .task { await store.refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await store.refresh() } } }
        .onChange(of: tab) { _, t in if t == .accueil { Task { await store.refresh() } } }
    }
}

extension Color {
    init(_ light: UInt, _ dark: UInt, _ la: Double = 1, _ da: Double = 1) {
        func c(_ h: UInt, _ a: Double) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c(dark, da) : c(light, la) })
    }
    static let up = Color(0x0a8048, 0x2fd27a), down = Color(0xcf2440, 0xff6b6b), curve = Color(0x2a5cf0, 0x4f7dff)
    static func sign(_ v: Double) -> Color { v < 0 ? .down : .up }
}

/// Fond quadrillé de la version web : bleu nuit en sombre, bleu très pâle en clair
struct Fond: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0xe3eafd, 0x0a1126), Color(0xe6e9f8, 0x05080f)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(0x6284ff, 0x4a66f0, 0.36, 0.34), .clear], center: UnitPoint(x: 0.78, y: -0.06), startRadius: 0, endRadius: 460)
            Canvas { g, s in
                var p = Path()
                for x in stride(from: 0, through: s.width, by: 44) { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height)) }
                for y in stride(from: 0, through: s.height, by: 44) { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y)) }
                g.stroke(p, with: .color(Color(0x344ebe, 0x96acff, 0.065, 0.05)), lineWidth: 1)
            }
        }.ignoresSafeArea()
    }
}
