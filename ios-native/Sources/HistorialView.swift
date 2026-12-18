import SwiftUI

struct HistorialView: View {
    @EnvironmentObject var store: BrushStore
    @State private var detail: BrushSession? = nil
    @State private var openRow: Double? = nil   // ts de la fila con Eliminar visible

    private var shown: [BrushSession] {
        store.sessions.isEmpty ? BrushStore.samples() : store.sessions
    }
    private var isSample: Bool { store.sessions.isEmpty }

    private var byDay: [(String, [BrushSession])] {
        var groups: [(String, [BrushSession])] = []
        for s in shown {
            let label = fmtDay(s.ts)
            if let i = groups.firstIndex(where: { $0.0 == label }) { groups[i].1.append(s) }
            else { groups.append((label, [s])) }
        }
        return groups
    }

    var body: some View {
        ZStack {
            Theme.bgGradient.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Historial").font(.largeTitle.bold()).padding(.top, 8)
                    if isSample {
                        Text("HISTORIAL · EJEMPLO").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                    }
                    ForEach(byDay, id: \.0) { day, list in
                        let scores = list.compactMap { $0.score }
                        let avg = scores.isEmpty ? nil : scores.reduce(0, +) / scores.count
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(day).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(list.count) \(list.count == 1 ? "cepillado" : "cepillados")" + (avg.map { " · media \($0)" } ?? ""))
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            GlassCard {
                                VStack(spacing: 0) {
                                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                                        SwipeDeleteRow(
                                            session: s,
                                            canDelete: !isSample && s.sample != true,
                                            openRow: $openRow,
                                            onTap: { detail = s },
                                            onDelete: {
                                                if detail?.ts == s.ts { detail = nil }
                                                withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) {
                                                    store.deleteSession(s)
                                                }
                                            }
                                        )
                                        if i < list.count - 1 { Divider().background(Color.white.opacity(0.08)) }
                                    }
                                }
                            }
                        }
                    }
                    if isSample {
                        Text("Cuando sincronices el cepillo verás aquí tus días reales.")
                            .font(.footnote).foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .sheet(item: $detail) { s in
            SessionDetailSheet(session: s)
        }
        .onAppear {
            let a = ProcessInfo.processInfo.arguments
            if a.contains("-openDetailBad"), detail == nil,
               let bad = shown.first(where: { (zoneClasses($0) ?? []).contains(.bad) }) {
                detail = bad
            } else if a.contains("-openDetail"), detail == nil, let first = shown.first {
                detail = first
            }
        }
    }
}


/* Fila del Historial: deslizar a la izquierda revela Eliminar solo en el
   hueco que la fila libera, siguiendo el dedo (regla del Mapa). No es un
   List con swipeActions porque las filas viven en la tarjeta de cristal
   agrupada por día y el diseño no se toca. Al eliminar, el registro sale
   de store.sessions y Tendencias recalcula sin él. */
struct SwipeDeleteRow: View {
    let session: BrushSession
    let canDelete: Bool
    @Binding var openRow: Double?
    let onTap: () -> Void
    let onDelete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var dragBase: CGFloat? = nil
    private let reveal: CGFloat = 84

    private var isOpen: Bool { openRow == session.ts }

    var body: some View {
        ZStack(alignment: .trailing) {
            if canDelete && offset < 0 {
                Button(role: .destructive, action: onDelete) {
                    VStack(spacing: 2) {
                        Image(systemName: "trash.fill").font(.body)
                        if -offset > 56 { Text("Eliminar").font(.caption2.weight(.semibold)) }
                    }
                    .foregroundColor(.white)
                    .frame(width: -offset)
                    .frame(height: 64)
                    .background(Theme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("session-delete")
                .accessibilityLabel("Eliminar registro")
            }
            Button(action: {
                if isOpen { close() } else { onTap() }
            }) {
                HStack(spacing: 14) {
                    ScoreRing(score: session.score, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(schemeName(session.pnum)).font(.subheadline.weight(.semibold))
                        Text("\(fmtTime(session.ts)) · ⏱ \(fmtDur(session.dur)) · Cobertura \(session.coverage.map { "\($0)%" } ?? "—")")
                            .foregroundColor(.secondary).font(.caption)
                    }
                    Spacer()
                    if session.sample == true {
                        Text("Ejemplo").font(.caption2).foregroundColor(.secondary)
                    }
                    Image(systemName: "chevron.right").foregroundColor(.secondary).font(.caption)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("session-row")
            .accessibilityAction(named: "Eliminar") { if canDelete { onDelete() } }
            .offset(x: offset)
        }
        .clipped()
        // Simultáneo: el scroll vertical sigue funcionando empezando en la fila.
        .simultaneousGesture(
            DragGesture(minimumDistance: 18)
                .onChanged { v in
                    guard canDelete else { return }
                    // Solo gesto horizontal: el vertical es para el ScrollView.
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    if dragBase == nil { dragBase = isOpen ? -reveal : 0 }
                    let raw = (dragBase ?? 0) + v.translation.width
                    // Resistencia tipo goma más allá del botón y a la derecha.
                    if raw < -reveal { offset = -reveal + (raw + reveal) * 0.25 }
                    else if raw > 0 { offset = raw * 0.15 }
                    else { offset = raw }
                    if offset < -20 && openRow != session.ts { openRow = session.ts }
                }
                .onEnded { v in
                    guard canDelete else { return }
                    let predicted = (dragBase ?? 0) + v.predictedEndTranslation.width
                    dragBase = nil
                    if offset < -reveal / 2 || predicted < -reveal {
                        openRow = session.ts
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { offset = -reveal }
                    } else {
                        close()
                    }
                }
        )
        .onChange(of: openRow) { new in
            // Solo una fila abierta: al abrir otra, esta se cierra.
            if new != session.ts && offset != 0 {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { offset = 0 }
            }
        }
    }

    private func close() {
        if isOpen { openRow = nil }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { offset = 0 }
    }
}

struct SessionDetailSheet: View {
    let session: BrushSession
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            Theme.bgGradient.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark.circle.fill").font(.title2)
                                .foregroundColor(.secondary)
                                .symbolRenderingMode(.hierarchical)
                        }
                        .accessibilityIdentifier("detail-close")
                    }
                    Text(schemeName(session.pnum)).font(.title2.bold())
                    Text("\(fmtDay(session.ts)) · \(fmtTime(session.ts))").foregroundColor(.secondary)
                    ScoreRing(score: session.score, size: 86)
                    Text("⏱ \(fmtDur(session.dur)) · Cobertura \(session.coverage.map { "\($0)%" } ?? "—")")
                        .foregroundColor(.secondary)
                    if let zc = zoneClasses(session) {
                        GlassCard {
                            DentureView(classes: zc, isolatesScroll: true).frame(height: 340)
                        }
                    } else {
                        Text("Sin datos de zonas").foregroundColor(.secondary).padding(.vertical, 40)
                    }
                    if let z = session.zones {
                        let zc = zoneClasses(session) ?? Array(repeating: .none, count: 8)
                        GlassCard {
                            VStack(spacing: 10) {
                                ForEach(0..<8, id: \.self) { i in
                                    HStack(spacing: 10) {
                                        Circle().fill(dotColor(zc[i])).frame(width: 8, height: 8)
                                        Text(ZONES_FULL[i]).font(.caption).foregroundColor(.secondary)
                                        Spacer()
                                        Text("\(z[i])").font(.caption.monospacedDigit())
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private func dotColor(_ c: ZoneClass) -> Color { zoneColor(c) }
}
