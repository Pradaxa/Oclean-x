import SwiftUI

struct HistorialView: View {
    @EnvironmentObject var store: BrushStore
    @Binding var detail: BrushSession?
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
                                            onTap: { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { detail = s } },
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
    @State private var suppressTapUntil = Date.distantPast
    private let reveal: CGFloat = 84

    private var isOpen: Bool { openRow == session.ts }

    var body: some View {
        ZStack(alignment: .trailing) {
            if canDelete && offset < 0 {
                // Estética captura de Adrian (Notas): cápsula roja flotante,
                // papelera blanca, Liquid Glass nativo con tinte en iOS 26.
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(width: max(44, -offset - 8), height: 52)
                        .modifier(RedGlassCapsule())
                }
                .padding(.trailing, 4)
                .buttonStyle(.plain)
                .accessibilityIdentifier("session-delete")
                .accessibilityLabel("Eliminar registro")
            }
            Button(action: {
                // Al soltar tras deslizar, el toque de la fila se dispara y
                // cerraba lo recién abierto: se ignora ese toque fantasma.
                guard Date() > suppressTapUntil else { return }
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
                    if abs(v.translation.width) > 18 {
                        suppressTapUntil = Date().addingTimeInterval(0.35)
                    }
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

/* Cápsula roja Liquid Glass: cristal nativo con tinte en iOS 26,
   rojo sólido recortado en cápsula antes. */
struct RedGlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        #if swift(>=6.2)
        if #available(iOS 26, *) {
            content.glassEffect(.regular.tint(Color.red).interactive(), in: Capsule())
        } else {
            content.background(Capsule().fill(Color.red))
        }
        #else
        content.background(Capsule().fill(Color.red))
        #endif
    }
}

struct SessionDetailSheet: View {
    let session: BrushSession
    let onClose: () -> Void
    @StateObject private var renderLock = ScrollLock()
    @State private var dragOffset: CGFloat = 0
    @State private var dragFromRender = false

    /* Disposición de siempre (captura de Adrian): título centrado, fecha,
       anillo grande, duración/cobertura, render y zonas en 1 columna.
       Solo reducida en proporción para que entre todo de un vistazo, sin
       scroll vertical: así la hoja se cierra deslizando hacia abajo desde
       cualquier zona menos la mandíbula, cuyo gesto gira el render. */
    var body: some View {
        panel
        // Tirador como el de la hoja nativa.
        .overlay(alignment: .top) {
            Capsule().fill(Color.white.opacity(0.35))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: min(688, UIScreen.main.bounds.height * 0.88) + 14 + bottomInset)
        .ignoresSafeArea(.container, edges: .bottom)
        .modifier(TopRoundedClip(radius: 38))
        .shadow(color: .black.opacity(0.4), radius: 24, x: 0, y: -6)
        .offset(y: dragOffset + bottomInset)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { v in
                    if renderLock.locked { dragFromRender = true }
                    guard !dragFromRender else { return }
                    let dy = v.translation.height
                    dragOffset = dy > 0 ? dy : dy * 0.15
                }
                .onEnded { v in
                    let fromRender = dragFromRender
                    dragFromRender = false
                    guard !fromRender else { dragOffset = 0; return }
                    if v.translation.height > 110 || v.predictedEndTranslation.height > 220 {
                        onClose()
                    } else {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) { dragOffset = 0 }
                    }
                }
        )
    }

    /* X nativa de verdad en iOS 26: botón de cierre del sistema en la
       barra de navegación, como el de la cuenta de Apple. Sin imitación.
       Antes de iOS 26, la X de siempre dentro del panel. */
    @ViewBuilder private var panel: some View {
        #if swift(>=6.2)
        if #available(iOS 26, *) {
            NavigationStack {
                panelContent(showClose: false)
                    .ignoresSafeArea(.container, edges: .top)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Cerrar", role: .close) { onClose() }
                                .accessibilityIdentifier("detail-close")
                                .accessibilityLabel("Cerrar detalle")
                        }
                    }
                    .toolbarBackground(.hidden, for: .navigationBar)
            }
        } else {
            panelContent(showClose: true)
        }
        #else
        panelContent(showClose: true)
        #endif
    }

    private func panelContent(showClose: Bool) -> some View {
        ZStack {
            Theme.bgGradient.ignoresSafeArea()
            GeometryReader { geo in
                VStack(spacing: 10) {
                    VStack(spacing: 5) {
                        Text(schemeName(session.pnum))
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(fmtDay(session.ts)) · \(fmtTime(session.ts))")
                            .font(.subheadline).foregroundColor(.secondary)
                        ScoreRing(score: session.score, size: 84)
                            .padding(.vertical, 2)
                        Text("⏱ \(fmtDur(session.dur)) · Cobertura \(session.coverage.map { "\($0)%" } ?? "—")")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    if let zc = zoneClasses(session) {
                        DentureView(classes: zc, scrollLock: renderLock, isolatesScroll: true)
                            .frame(maxWidth: .infinity)
                            .frame(height: renderHeight(geo.size.height))
                            .padding(16)
                            .modifier(NativeGlassCard())
                    } else {
                        Text("Sin datos de zonas").foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: renderHeight(geo.size.height))
                    }
                    if let z = session.zones {
                        let zc = zoneClasses(session) ?? Array(repeating: .none, count: 8)
                        VStack(spacing: 3) {
                                ForEach(0..<8, id: \.self) { i in
                                    HStack(spacing: 8) {
                                        Circle().fill(dotColor(zc[i]))
                                            .frame(width: 8, height: 8)
                                        Text(ZONES_FULL[i])
                                            .font(.subheadline).foregroundColor(.secondary)
                                            .lineLimit(1).minimumScaleFactor(0.8)
                                        Spacer(minLength: 4)
                                        Text("\(z[i])")
                                            .font(.subheadline.weight(.semibold).monospacedDigit())
                                    }
                                    .padding(.vertical, 2)
                                }
                        }
                        .padding(16)
                        .modifier(NativeGlassCard())
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            if showClose {
            VStack {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .modifier(GlassCloseButton())
                    .accessibilityIdentifier("detail-close")
                    .accessibilityLabel("Cerrar detalle")
                }
                Spacer()
            }
            .padding(16)
            }
        }
    }

    /* Render reducido en proporción: ~32% del alto de la hoja, con suelo
       y techo para que todo entre sin scroll en cualquier iPhone. */
    private func renderHeight(_ sheetHeight: CGFloat) -> CGFloat {
        min(285, max(190, (sheetHeight - bottomInset) * 0.32))
    }

    private var bottomInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom }
            .first ?? 0
    }

    private func dotColor(_ c: ZoneClass) -> Color { zoneColor(c) }
}

/* Solo esquinas superiores redondeadas (UnevenRoundedRectangle es iOS 16+;
   el target es 15, ahí se recorta con el rectángulo redondeado de siempre). */
struct TopRoundedClip: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content.clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous))
        } else {
            content.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/* X Liquid Glass nativa: efecto cristal interactivo del sistema en
   círculo en iOS 26, con el borde claro de siempre para que se lea
   como cristal sobre el fondo oscuro; círculo de material antes. */
struct GlassCloseButton: ViewModifier {
    func body(content: Content) -> some View {
        #if swift(>=6.2)
        if #available(iOS 26, *) {
            content.buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
                .overlay(
                    Circle().stroke(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.10)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    lineWidth: 1)
                        .allowsHitTesting(false)
                )
                .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 4)
        } else {
            content.buttonStyle(.plain)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(Circle().stroke(Color.white.opacity(0.32), lineWidth: 1).allowsHitTesting(false))
        }
        #else
        content.buttonStyle(.plain)
            .background(Circle().fill(.ultraThinMaterial))
            .overlay(Circle().stroke(Color.white.opacity(0.32), lineWidth: 1).allowsHitTesting(false))
        #endif
    }
}

/* Recuadro Liquid Glass actual: cristal nativo del sistema en iOS 26
   más el brillo y borde claro de la tarjeta de siempre (GlassCard):
   el glassEffect solo, sobre fondo oscuro, se ve plano y apagado.
   Material recortado en la misma esquina antes de iOS 26. */
struct NativeGlassCard: ViewModifier {
    func body(content: Content) -> some View {
        #if swift(>=6.2)
        if #available(iOS 26, *) {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .modifier(GlassEdge())
        } else {
            content
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial))
                .modifier(GlassEdge())
        }
        #else
        content
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial))
            .modifier(GlassEdge())
        #endif
    }
}

/* Brillo superior y borde en degradado, copia de GlassCard. */
struct GlassEdge: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.07), Color.clear],
                                         startPoint: .topLeading, endPoint: .center))
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(LinearGradient(colors: [Color.white.opacity(0.32), Color.white.opacity(0.07)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(0.35), radius: 16, x: 0, y: 8)
    }
}
