import SwiftUI

struct HomeView: View {
    enum Page: String, Hashable { case proj, act, home }
    @Environment(Store.self) private var store
    @AppStorage("volet") private var actifs = false
    @AppStorage("periode") private var period = Period.m1
    @AppStorage("variationTotale") private var totale = false
    @State private var sel: Int?
    @State private var fiche: Asset?
    @State private var reglages = false
    @State private var path: [Page] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if let s = store.state { contenu(s) }
                else if let e = store.error {
                    ContentUnavailableView {
                        Label(e, systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Vérifie que l'iPhone est sur le Wi-Fi de la maison, ou que Tailscale est actif et son adresse renseignée. Si tu as refusé l'accès au réseau local : Réglages, Apps, Mon PEA.")
                    } actions: {
                        Button("Réessayer") { Task { await store.refresh() } }.buttonStyle(.glassProminent)
                        Button("Adresses du NAS") { reglages = true }.buttonStyle(.glass)
                    }.padding(.top, 60)
                } else { ProgressView().padding(.top, 160) }
            }
            .background { Fond() }
            .navigationTitle("Mon PEA").toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Projection", systemImage: "chart.line.uptrend.xyaxis") { path = [.proj] }
                        Button("Gérer mes actifs", systemImage: "list.bullet") { path = [.act] }
                        Button("Synchroniser Finary", systemImage: "arrow.triangle.2.circlepath") { path = [.home] }
                        Divider()
                        Button("Adresses du NAS", systemImage: "gearshape") { reglages = true }
                    } label: { Label("Plus", systemImage: "ellipsis") }
                }
            }
            .navigationDestination(for: Page.self) { WebPage(page: $0.rawValue).navigationBarTitleDisplayMode(.inline) }
            .refreshable { await store.refresh(); await store.loadHistory(period) }
            .onChange(of: path) { _, p in if p.isEmpty { Task { await store.refresh() } } }
        }
        .task(id: "\(period.rawValue)|\(store.updated?.timeIntervalSince1970 ?? 0)") { await store.loadHistory(period); await store.loadHistory(.a1) }
        .onChange(of: period) { sel = nil }
        .sheet(item: $fiche) { Fiche(asset: $0) }
        .sheet(isPresented: $reglages) { Reglages() }
    }

    @ViewBuilder private func contenu(_ s: AppState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Montant(value: s.total, size: 44)
                Text(s.cash.map { "Espèces : " + eur($0) } ?? "Espèces : en attente de Finary").font(.subheadline).foregroundStyle(.secondary)
                Text(sousTitre(s)).font(.caption).foregroundStyle(store.error == nil ? Color.secondary : Color.down)
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    let r = rendement(s)
                    Tuile(titre: "Total investi", valeur: eur(s.netInvested, 0), note: "achats − ventes")
                    Tuile(titre: "Plus-value", valeur: (s.gain < 0 ? "−" : "+") + eur(abs(s.gain), 0), note: s.gainPct.map { signedPct($0, 1) } ?? "–", couleur: .sign(s.gain))
                    Tuile(titre: "Rendement", valeur: r.map { signedPct($0.0, 1) } ?? "–", note: r?.1 ?? "trop récent", couleur: r.map { .sign($0.0) } ?? .primary)
                }
            }
            Picker("Affichage", selection: $actifs.animation(.snappy)) { Text("Graphique").tag(false); Text("Mes Actifs").tag(true) }.pickerStyle(.segmented)
            if actifs { liste(s) } else { graphique(s) }
        }
        .padding(.horizontal, 16).padding(.bottom, 24)
    }

    private func sousTitre(_ s: AppState) -> String {
        if let e = store.error { return e + " Derniers chiffres connus." }
        if let e = s.syncErr, !e.isEmpty { return "Finary à vérifier" }
        return store.updated.map { "Cours de " + $0.formatted(date: .omitted, time: .shortened) } ?? "Cours non actualisés"
    }
    private func rendement(_ s: AppState) -> (Double, String)? {
        if let x = xirr(s.held) { return (x, "par an") }
        return perf1y(s.held, store.hist[.a1] ?? [:]).map { ($0, "sur 12 mois") }
    }

    private func graphique(_ s: AppState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let c = curve(s.held, store.hist[period] ?? [:], period) {
                let i = sel.flatMap { c.pts.indices.contains($0) ? $0 : nil }
                let (g, p) = i.map { c.at($0) } ?? (c.gain, c.pct)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(signedEur(g)) (\(signedPct(p)))").font(.headline).foregroundStyle(Color.sign(g)).monospacedDigit()
                    Text(i.map { eur(c.pts[$0].v) + " · " + pointDate(c.pts[$0], period) } ?? period.label).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                Courbe(pts: c.pts, period: period, sel: $sel).frame(height: 280)
            } else {
                ContentUnavailableView(store.hist[period] == nil ? "Chargement…" : "Pas de données sur cette période", systemImage: "chart.xyaxis.line").frame(height: 330)
            }
            Periodes(period: $period)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func liste(_ s: AppState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { totale.toggle() } label: { Label(totale ? "Performance totale" : "Variation du jour", systemImage: "arrow.up.arrow.down").font(.subheadline.weight(.medium)) }
                .buttonStyle(.glass)
            GlassEffectContainer(spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(s.held) { a in
                        Button { fiche = a } label: { TuileActif(a: a, pct: totale ? a.perf : a.day, part: s.total > 0 ? a.value / s.total * 100 : 0, c: store.hist[period]?[a.ticker]?.c ?? []) }
                            .buttonStyle(.plain)
                    }
                }
            }
            if s.held.isEmpty { Text("Aucun titre pour l'instant.").foregroundStyle(.secondary) }
        }
    }
}

/// Montant en grand, centimes atténués
struct Montant: View {
    let value: Double, size: CGFloat
    var body: some View {
        let t = eur(value), k = t.firstIndex(of: ",") ?? t.endIndex
        Text("\(Text(String(t[..<k])))\(Text(String(t[k...])).foregroundStyle(.secondary))")
            .font(.system(size: size, weight: .semibold)).tracking(-1.2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText(value: value)).animation(.snappy, value: value)
    }
}

struct Tuile: View {
    let titre: String, valeur: String, note: String
    var couleur: Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(titre).font(.caption).foregroundStyle(.secondary)
            Text(valeur).font(.callout.weight(.semibold)).foregroundStyle(couleur).monospacedDigit()
            Text(note).font(.caption2).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

struct TuileActif: View {
    let a: Asset, pct: Double?, part: Double, c: [Double]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(a.short).font(.subheadline.weight(.semibold))
            Text("\(number(a.qty)) part\(a.qty >= 2 ? "s" : "") · PRU \(number(a.buy)) €").font(.caption2).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(eur(a.value, 0)).font(.callout.weight(.semibold))
                Spacer(minLength: 4)
                Text(pct.map { signedPct($0) } ?? "–").font(.caption.weight(.semibold)).foregroundStyle(pct.map { Color.sign($0) } ?? .secondary)
            }.monospacedDigit()
            Mini(c: c).frame(height: 48)
            Text("\(number(part, 1)) % du PEA").font(.caption2).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.75).padding(13)
        .contentShape(.rect(cornerRadius: 22))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

/// Fiche d'un titre
struct Fiche: View {
    let asset: Asset
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var period = Period.m1
    @State private var sel: Int?
    var body: some View {
        // Suit les cours si l'app les rafraîchit pendant que la fiche est ouverte
        let a = store.state?.assets.first { $0.id == asset.id } ?? asset
        let h = store.hist[period]?[a.ticker], pts = h.map { h in zip(h.t, h.c).map { Point(t: $0, v: $1) } } ?? []
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let i = sel.flatMap { pts.indices.contains($0) ? $0 : nil }, v = i.map { pts[$0].v } ?? a.price
                    Montant(value: v, size: 36)
                    if let p0 = pts.first?.v, p0 > 0 {
                        let g = v - p0
                        Text("\(signedEur(g)) (\(signedPct(g / p0 * 100))) \(i.map { "au " + pointDate(pts[$0], period) } ?? period.label)").font(.subheadline.weight(.medium)).foregroundStyle(Color.sign(g)).monospacedDigit()
                    }
                    if pts.count > 1 {
                        let lo = pts.map(\.v).min()!, hi = pts.map(\.v).max()!, m = (hi - lo) * 0.5
                        Courbe(pts: pts, period: period, line: a.buy > lo - m && a.buy < hi + m ? a.buy : nil, sel: $sel).frame(height: 260)
                    } else { ContentUnavailableView(store.hist[period] == nil ? "Chargement…" : "Pas de données", systemImage: "chart.xyaxis.line").frame(height: 260) }
                    Periodes(period: $period)
                    VStack(spacing: 0) {
                        ligne("Quantité", number(a.qty, 4)); Divider()
                        ligne("PRU", eur(a.buy)); Divider()
                        ligne("Valeur", eur(a.value)); Divider()
                        ligne("Plus-value latente", signedEur(a.value - a.qty * a.buy) + (a.perf.map { " · " + signedPct($0) } ?? ""), .sign(a.value - a.qty * a.buy))
                    }
                    .padding(.horizontal, 14).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 20))
                }.padding(16)
            }
            .navigationTitle(a.short).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fermer", systemImage: "xmark") { dismiss() } } }
        }
        .task(id: period) { sel = nil; await store.loadHistory(period) }
        .presentationDragIndicator(.visible)
    }
    private func ligne(_ n: String, _ v: String, _ c: Color = .primary) -> some View {
        HStack { Text(n).foregroundStyle(.secondary); Spacer(); Text(v).fontWeight(.semibold).foregroundStyle(c).monospacedDigit() }.font(.subheadline).padding(.vertical, 12)
    }
}

struct Reglages: View {
    @Environment(Store.self) private var store
    @Environment(WebHost.self) private var web
    @Environment(\.dismiss) private var dismiss
    @State private var maison = ""
    @State private var dehors = ""
    var body: some View {
        NavigationStack {
            Form {
                Section { champ("http://…", $maison) } header: { Text("À la maison") }
                Section { champ("https://….ts.net", $dehors) } header: { Text("En déplacement (Tailscale)") } footer: { Text("Facultatif. Utilisée quand l'adresse de la maison ne répond pas.") }
            }
            .navigationTitle("Adresses du NAS").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { store.setAddresses(home: maison, away: dehors); web.reset(); dismiss(); Task { await store.refresh() } }
                }
            }
        }
        .onAppear { maison = store.home; dehors = store.away }
    }
    private func champ(_ p: String, _ b: Binding<String>) -> some View {
        TextField(p, text: b).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}
