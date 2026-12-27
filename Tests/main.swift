import Foundation
// swiftc Sources/Model.swift Tests/main.swift -o t && ./t entree.json : affiche les résultats à comparer avec la version web
struct Input: Decodable { var state: AppState, hist: [String: History], year: [String: History], now: Double, names: [String] }
let i = try JSONDecoder().decode(Input.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let s = i.state, c = curve(s.held, i.hist, .m1)!, d = curve(s.held, i.hist, .j1)!
var o: [String: Any] = ["total": s.total, "gain": s.gain, "gainPct": s.gainPct!, "net": s.netInvested, "xirr": xirr(s.held, now: i.now)!, "perf": perf1y(s.held, i.year)!,
    "pts": c.pts.map(\.v), "g": c.gain, "p": c.pct, "dg": d.gain, "dp": d.pct, "names": i.names.map(shortName), "order": s.held.map(\.id)]
o["eur"] = [eur(18296.9), eur(-0.001), signedEur(-1234.5), signedPct(0.814), signedPct(-4.35)]
print(String(data: try JSONSerialization.data(withJSONObject: o), encoding: .utf8)!)
