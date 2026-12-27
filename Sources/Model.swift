import Foundation

// Même calculs que index.html (version web). Ce fichier ne dépend que de Foundation : il est testé dans Tests/main.swift.

/// Lecture tolérante : une valeur absente ou d'un type inattendu ne doit jamais empêcher l'app de s'ouvrir.
extension KeyedDecodingContainer {
    func num(_ k: Key) -> Double? {
        if let d = try? decode(Double.self, forKey: k) { return d }
        if let s = try? decode(String.self, forKey: k) { return Double(s.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
    func str(_ k: Key) -> String? { try? decode(String.self, forKey: k) }
}

struct Lot: Decodable, Hashable {
    var d: String, q: Double, p: Double
    enum K: String, CodingKey { case d, q, p }
    init(d: String, q: Double, p: Double) { self.d = d; self.q = q; self.p = p }
    init(from dec: Decoder) throws {
        let c = try dec.container(keyedBy: K.self)
        d = c.str(.d) ?? ""; q = c.num(.q) ?? 0; p = c.num(.p) ?? 0
    }
}

struct Asset: Decodable, Identifiable, Hashable {
    var id: String, type: String, name: String, ticker: String, env: String
    var qty: Double, buy: Double, price: Double, prev: Double?, tx: [Lot]
    enum K: String, CodingKey { case id, type, name, ticker, env, qty, buy, price, prev, tx }
    init(from dec: Decoder) throws {
        let c = try dec.container(keyedBy: K.self)
        type = c.str(.type) ?? ""; name = c.str(.name) ?? ""; ticker = c.str(.ticker) ?? ""; env = c.str(.env) ?? ""
        id = c.str(.id) ?? name
        qty = c.num(.qty) ?? 0; buy = c.num(.buy) ?? 0; price = c.num(.price) ?? 0; prev = c.num(.prev)
        tx = (try? c.decode([Lot].self, forKey: .tx)) ?? []
    }
    var value: Double { qty * price }
    var held: Bool { type == "etf" && qty > 0 }
    /// Variation du jour en %, et performance depuis l'achat en %
    var day: Double? { guard let p = prev, p > 0 else { return nil }; return (price - p) / p * 100 }
    var perf: Double? { buy > 0 ? (price - buy) / buy * 100 : nil }
    var short: String { shortName(name) }
}

struct AppState: Decodable {
    var assets: [Asset], cash: Double?, syncAt: String?, syncErr: String?
    enum K: String, CodingKey { case assets, pea, fin }
    enum P: String, CodingKey { case cash }
    enum F: String, CodingKey { case at, err }
    init(from dec: Decoder) throws {
        let c = try dec.container(keyedBy: K.self)
        assets = try c.decode([Asset].self, forKey: .assets)
        cash = (try? c.nestedContainer(keyedBy: P.self, forKey: .pea))?.num(.cash)
        let f = try? c.nestedContainer(keyedBy: F.self, forKey: .fin)
        syncAt = f?.str(.at); syncErr = f?.str(.err)
    }
    var held: [Asset] { assets.filter(\.held).sorted { $0.value > $1.value } }
    var invested: Double { held.reduce(0) { $0 + $1.qty * $1.buy } }
    var titres: Double { held.reduce(0) { $0 + $1.value } }
    /// Valeur du PEA : titres et espèces
    var total: Double { titres + (cash ?? 0) }
    var gain: Double { titres - invested }
    var gainPct: Double? { invested > 0 ? gain / invested * 100 : nil }
    /// Achats moins ventes, lignes soldées comprises
    var netInvested: Double {
        assets.filter { $0.type == "etf" && ($0.env.isEmpty || $0.env == "PEA") }.reduce(0) { s, a in
            s + (a.tx.isEmpty ? a.qty * a.buy : a.tx.reduce(0) { $0 + $1.q * $1.p })
        }
    }
}

struct Quote: Decodable { var price: Double?, prev: Double?, currency: String? }

struct History: Decodable {
    var t: [Double], c: [Double]
    enum K: String, CodingKey { case t, c }
    init(t: [Double], c: [Double]) { self.t = t; self.c = c }
    init(from dec: Decoder) throws {
        let k = try dec.container(keyedBy: K.self)
        t = try k.decode([Double].self, forKey: .t); c = try k.decode([Double].self, forKey: .c)
        if t.count != c.count { t = []; c = [] }
    }
    func since(_ from: Double) -> History {
        let i = t.firstIndex { $0 >= from } ?? t.count
        return History(t: Array(t[i...]), c: Array(c[i...]))
    }
}

struct Point: Identifiable, Hashable { var t: Double, v: Double; var id: Double { t }; var date: Date { Date(timeIntervalSince1970: t) } }

enum Period: String, CaseIterable, Identifiable {
    case j1 = "1J", m1 = "1M", m6 = "6M", ytd = "YTD", a1 = "1A", a3 = "3A", tout = "Tout"
    var id: String { rawValue }
    /// Le serveur ne connaît pas « 3y » : on demande 5 ans, puis on coupe
    var query: (range: String, interval: String) {
        switch self {
        case .j1: ("1d", "5m"); case .m1: ("1mo", "1d"); case .m6: ("6mo", "1d"); case .ytd: ("ytd", "1d")
        case .a1: ("1y", "1d"); case .a3: ("5y", "1wk"); case .tout: ("max", "1wk")
        }
    }
    var label: String {
        switch self {
        case .j1: "sur 1 jour"; case .m1: "sur 1 mois"; case .m6: "sur 6 mois"; case .ytd: "depuis janvier"
        case .a1: "sur 1 an"; case .a3: "sur 3 ans"; case .tout: "depuis le début"
        }
    }
}

struct Curve { var pts: [Point], gain: Double, pct: Double, flows: [Double]
    /// Gain et % au point i, versements déduits
    func at(_ i: Int) -> (Double, Double) {
        let v0 = pts[0].v, g = pts[i].v - v0 - flows[i], b = v0 + flows[i]
        return (g, b != 0 ? g / b * 100 : 0)
    }
}

private let isoFormat: DateFormatter = {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"; return f
}()
func isoDay(_ t: Double) -> String { isoFormat.string(from: Date(timeIntervalSince1970: t)) }
func isoTime(_ d: String) -> Double? { isoFormat.date(from: d).map { $0.timeIntervalSince1970 + 12 * 3600 } }

/// Valeur des titres dans le temps, selon les parts détenues à chaque date
func series(_ held: [Asset], _ h: [String: History]) -> [Point] {
    let E = held.filter { !(h[$0.ticker]?.t.isEmpty ?? true) }
    guard !E.isEmpty else { return [] }
    let H = E.map { h[$0.ticker]! }, ts = Set(H.flatMap(\.t)).sorted()
    var ix = E.map { _ in 0 }, last = H.map { $0.c[0] }
    return ts.map { t in
        let day = isoDay(t); var v = 0.0
        for k in E.indices {
            while ix[k] < H[k].t.count, H[k].t[ix[k]] <= t { last[k] = H[k].c[ix[k]]; ix[k] += 1 }
            v += E[k].tx.reduce(0) { $0 + ($1.d.isEmpty || $1.d <= day ? $1.q : 0) } * last[k]
        }
        return Point(t: t, v: v)
    }
}

func curve(_ held: [Asset], _ h: [String: History], _ per: Period) -> Curve? {
    let T = held.filter { !$0.ticker.isEmpty }
    var pts = series(T, h); guard pts.count > 1 else { return nil }
    let X = T.filter { !(h[$0.ticker]?.t.isEmpty ?? true) }
    // Le dernier point suit les cours du moment ; sur 1J on part de la clôture de la veille
    if X.allSatisfy({ $0.price > 0 }) { pts[pts.count - 1].v = X.reduce(0) { $0 + $1.value } }
    if per == .j1, X.allSatisfy({ ($0.prev ?? 0) > 0 }) { pts.insert(Point(t: pts[0].t - 300, v: X.reduce(0) { $0 + $1.qty * $1.prev! }), at: 0) }
    let d0 = isoDay(pts[0].t), d1 = isoDay(pts.last!.t)
    let fl = T.flatMap(\.tx).filter { !$0.d.isEmpty && $0.d > d0 && $0.d <= d1 }.sorted { $0.d < $1.d }
    var i = 0, sum = 0.0
    let flows = pts.map { p -> Double in
        let d = isoDay(p.t)
        while i < fl.count, fl[i].d <= d { sum += fl[i].q * fl[i].p; i += 1 }
        return sum
    }
    var c = Curve(pts: pts, gain: 0, pct: 0, flows: flows)
    (c.gain, c.pct) = c.at(pts.count - 1)
    return c
}

/// Rendement annualisé selon les dates de versement (TRI), nil s'il manque une date ou moins de 6 mois de recul
func xirr(_ held: [Asset], now: Double = Date().timeIntervalSince1970) -> Double? {
    var cf: [(Double, Double)] = []
    for x in held.flatMap(\.tx) { guard let t = isoTime(x.d) else { return nil }; cf.append((t, -x.q * x.p)) }
    guard !cf.isEmpty else { return nil }
    cf.append((now, held.reduce(0) { $0 + $1.value }))
    let t0 = cf.map(\.0).min()!; guard (now - t0) / 86400 >= 180 else { return nil }
    let f = { (r: Double) in cf.reduce(0) { $0 + $1.1 / pow(1 + r, ($1.0 - t0) / (365 * 86400)) } }
    var lo = -0.99, hi = 10.0; guard f(lo) * f(hi) <= 0 else { return nil }
    for _ in 0..<100 { let m = (lo + hi) / 2; if f(lo) * f(m) <= 0 { hi = m } else { lo = m } }
    return (lo + hi) / 2 * 100
}

/// À défaut de TRI : rendement des 12 derniers mois, hors versements
func perf1y(_ held: [Asset], _ h: [String: History]) -> Double? {
    let T = held.filter { !$0.ticker.isEmpty }, p = series(T, h)
    guard p.count > 1 else { return nil }
    let days = (p.last!.t - p[0].t) / 86400; guard days >= 300 else { return nil }
    let d0 = isoDay(p[0].t), d1 = isoDay(p.last!.t)
    let fl = T.flatMap(\.tx).filter { !$0.d.isEmpty && $0.d > d0 && $0.d <= d1 }.reduce(0) { $0 + $1.q * $1.p }
    let base = p[0].v + fl; guard base > 0 else { return nil }
    return (pow(1 + (p.last!.v - p[0].v - fl) / base, 365 / days) - 1) * 100
}

/// Nom court : sans l'émetteur ni les mentions techniques
func shortName(_ n: String) -> String {
    var x = n
    func cut(_ re: String, _ by: String = "") { x = x.replacingOccurrences(of: re, with: by, options: [.regularExpression, .caseInsensitive]) }
    cut(#"^\s*amundi index solutions[\s\-–]*"#)
    cut(#"^\s*(amundi index solutions|amundi|bnp paribas easy|bnp paribas|ishares|lyxor|vanguard|xtrackers|spdr|invesco|hsbc|ubs|wisdomtree)\b[\s\-–:]*"#)
    cut(#"^(etf|core)\s+"#)
    cut(#"\b(ucits|etf|swap|acc|dist|capitalisation|distribution|eur|usd|hedged)\b"#, " ")
    cut(#"\s+\(?(s\.?a\.?|s\.?e\.?|n\.?v\.?|plc|inc\.?|[cd])\)?\s*$"#)
    cut(#"\(\s*\)"#); cut(#"\s+"#, " "); cut(#"^[\s\-–]+|[\s\-–]+$"#)
    if x.count > 18 { cut(#"^PEA\s+"#); cut(#"\s*\([^)]*\)"#) }
    return x.count > 1 ? x : n
}

private let fr = Locale(identifier: "fr_FR")
private func round(_ v: Double, _ digits: Int) -> Double { let k = pow(10, Double(digits)); return (v * k).rounded() / k }
func eur(_ x: Double, _ digits: Int = 2) -> String {
    let v = round(x, digits)
    let f = NumberFormatter(); f.locale = fr; f.numberStyle = .decimal; f.minimumFractionDigits = digits; f.maximumFractionDigits = digits
    return (v < 0 ? "−" : "") + (f.string(from: NSNumber(value: abs(v))) ?? "") + "\u{00a0}€"
}
func number(_ v: Double, _ digits: Int = 2) -> String {
    let f = NumberFormatter(); f.locale = fr; f.numberStyle = .decimal; f.maximumFractionDigits = digits
    return f.string(from: NSNumber(value: round(v, digits))) ?? ""
}
func signedEur(_ v: Double) -> String { (v < 0 ? "−" : "+") + eur(abs(v)) }
func signedPct(_ v: Double, _ digits: Int = 2) -> String { (v < 0 ? "−" : "+") + number(abs(v), digits) + "\u{00a0}%" }
