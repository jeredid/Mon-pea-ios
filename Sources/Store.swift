import SwiftUI

/// Lecture seule : l'app native n'écrit jamais sur le NAS. Les saisies passent par les pages web.
@MainActor @Observable final class Store {
    static let defaultAddress = "http://192.168.1.15:8099"
    private(set) var state: AppState?
    private(set) var hist: [Period: [String: History]] = [:]
    private(set) var updated: Date?
    private(set) var error: String?
    private(set) var base: URL?
    @ObservationIgnored private var histAt: [Period: Date] = [:]
    @ObservationIgnored private var loading = false

    var home: String { UserDefaults.standard.string(forKey: "adresseMaison") ?? Self.defaultAddress }
    var away: String { UserDefaults.standard.string(forKey: "adresseDehors") ?? "" }

    func setAddresses(home: String, away: String) {
        UserDefaults.standard.set(clean(home), forKey: "adresseMaison"); UserDefaults.standard.set(clean(away), forKey: "adresseDehors")
        base = nil; histAt = [:]
    }
    private func clean(_ s: String) -> String {
        var x = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while x.hasSuffix("/") { x.removeLast() }
        return x.isEmpty || x.contains("://") ? x : (x.contains(".ts.net") ? "https://" : "http://") + x
    }

    func refresh() async {
        guard !loading else { return }
        loading = true; defer { loading = false }
        // L'adresse qui a répondu la dernière fois d'abord, puis l'autre (maison ou Tailscale)
        var urls = [home, away].compactMap { $0.isEmpty ? nil : URL(string: $0) }
        if let b = base, let i = urls.firstIndex(of: b) { urls.remove(at: i); urls.insert(b, at: 0) }
        for u in urls {
            guard var s: AppState = try? await get(u, "/api/state", timeout: 5) else { continue }
            base = u; error = nil
            // Cours du jour en mémoire seulement
            let ticks = Array(Set(s.held.map(\.ticker))).filter { !$0.isEmpty }
            if !ticks.isEmpty, let q: [String: Quote] = try? await get(u, "/api/quotes", ["s": ticks.joined(separator: ",")]) {
                for i in s.assets.indices {
                    if let r = q[s.assets[i].ticker], r.currency == "EUR", let p = r.price, p > 0 { s.assets[i].price = p; if let v = r.prev, v > 0 { s.assets[i].prev = v } }
                }
                updated = Date()
            }
            state = s
            return
        }
        error = "Le NAS ne répond pas."
    }

    func loadHistory(_ p: Period) async {
        guard let s = state, let b = base else { return }
        let ticks = Set(s.held.map(\.ticker)).filter { !$0.isEmpty }
        if let at = histAt[p], Date().timeIntervalSince(at) < 300, ticks.isSubset(of: Set((hist[p] ?? [:]).keys)) { return }
        var out = hist[p] ?? [:]
        await withTaskGroup(of: (String, History?).self) { g in
            for t in ticks {
                g.addTask {
                    let h: History? = try? await self.get(b, "/api/history", ["s": t, "range": p.query.range, "interval": p.query.interval])
                    return (t, h)
                }
            }
            for await (t, h) in g {
                guard let h else { continue }
                out[t] = p == .a3 ? h.since(Date().timeIntervalSince1970 - 3 * 365.25 * 86400) : h
            }
        }
        hist[p] = out; histAt[p] = Date()
    }

    private func get<T: Decodable>(_ base: URL, _ path: String, _ q: [String: String] = [:], timeout: TimeInterval = 20) async throws -> T {
        var c = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        if !q.isEmpty { c.queryItems = q.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var r = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        let (d, res) = try await URLSession.shared.data(for: r)
        guard (res as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: d)
    }
}
