import SwiftUI
import Charts

/// Grande courbe, lisible au doigt. `sel` : point touché, nil sinon.
struct Courbe: View {
    let pts: [Point], period: Period
    var line: Double? = nil
    @Binding var sel: Int?
    private var lo: Double { min(pts.map(\.v).min() ?? 0, line ?? .infinity) }
    private var hi: Double { max(pts.map(\.v).max() ?? 1, line ?? -.infinity) }
    var body: some View {
        let pad = max((hi - lo) * 0.08, 0.01), n = pts.count - 1
        Chart {
            // Abscisse par rang : pas de trou la nuit ni le week-end
            ForEach(Array(pts.enumerated()), id: \.offset) { i, p in
                AreaMark(x: .value("Rang", i), yStart: .value("Bas", lo - pad), yEnd: .value("Valeur", p.v))
                    .foregroundStyle(LinearGradient(colors: [Color.curve.opacity(0.32), Color.curve.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Rang", i), y: .value("Valeur", p.v))
                    .foregroundStyle(Color.curve).lineStyle(StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
            }
            if let l = line { RuleMark(y: .value("PRU", l)).foregroundStyle(.primary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 5])) }
            if let i = sel, pts.indices.contains(i) {
                RuleMark(x: .value("Rang", i)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Rang", i), y: .value("Valeur", pts[i].v)).foregroundStyle(Color.curve).symbolSize(90)
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartXScale(domain: 0...max(n, 1))
        .chartXAxis {
            AxisMarks(values: [0, n / 3, n * 2 / 3, n]) { v in
                if let i = v.as(Int.self), pts.indices.contains(i) {
                    AxisValueLabel(anchor: i == 0 ? .topLeading : i == n ? .topTrailing : .top) { Text(label(pts[i])) }
                }
            }
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in AxisGridLine(); AxisValueLabel() } }
        .chartXSelection(value: $sel)
        .sensoryFeedback(.selection, trigger: sel)
        .accessibilityLabel("Courbe \(period.label)")
    }
    private func label(_ p: Point) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
        let span = (pts.last?.t ?? 0) - (pts.first?.t ?? 0)
        f.dateFormat = period == .j1 ? "HH:mm" : span > 800 * 86400 ? "yyyy" : span > 150 * 86400 ? "MMM yy" : "d MMM"
        return f.string(from: p.date)
    }
}

/// Petite courbe des tuiles
struct Mini: View {
    let c: [Double]
    var body: some View {
        GeometryReader { g in
            if c.count > 1, let lo = c.min(), let hi = c.max() {
                let r = hi - lo > 0 ? hi - lo : 1
                let q = c.enumerated().map { CGPoint(x: g.size.width * CGFloat($0.offset) / CGFloat(c.count - 1), y: g.size.height * (0.92 - 0.84 * CGFloat(($0.element - lo) / r))) }
                Path { p in p.addLines(q); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height)); p.addLine(to: CGPoint(x: 0, y: g.size.height)); p.closeSubpath() }
                    .fill(LinearGradient(colors: [Color.curve.opacity(0.35), Color.curve.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                Path { $0.addLines(q) }.stroke(Color.curve, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            }
        }.accessibilityHidden(true)
    }
}

func pointDate(_ p: Point, _ per: Period) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = per == .j1 ? "d MMM HH:mm" : "d MMM yyyy"; return f.string(from: p.date)
}

struct Periodes: View {
    @Binding var period: Period
    var body: some View {
        Picker("Période", selection: $period) { ForEach(Period.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
    }
}
