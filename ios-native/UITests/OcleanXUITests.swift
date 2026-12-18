import XCTest

/* Pruebas de UI de la app nativa. Nacieron para una regresión real:
   el overlay decorativo de GlassCard se comía los toques y ni las filas de
   Historial, ni los controles de Ajustes, ni el 3D respondían al dedo. */
final class OcleanXUITests: XCTestCase {

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        return app
    }

    // Tocar una limpieza del historial abre su hoja de detalle.
    func testHistorialAbreDetalle() throws {
        let app = launch(["-seedDemo", "-openTab", "historial"])
        let row = app.buttons["session-row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "no hay filas de historial")
        row.tap()
        XCTAssertTrue(app.buttons["detail-close"].waitForExistence(timeout: 8),
                      "el detalle no abrió al tocar la fila")
    }

    // Deslizar un registro del Historial a la izquierda revela Eliminar;
    // al eliminar desaparece y Tendencias recalcula sin él.
    func testHistorialDeslizarEliminarYTendencias() throws {
        let app = launch(["-seedDeleteTest", "-openTab", "historial"])
        let rows = app.buttons["session-row"]
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15), "no hay filas de historial")
        let two = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 2"), object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [two], timeout: 15), .completed,
                       "deberían salir los 2 registros sembrados")
        // Deslizar la primera fila (22:05, 1:00, nota 50) a la izquierda.
        let row = rows.firstMatch
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        let end = row.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        let delete = app.buttons["session-delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 8), "no apareció el botón Eliminar al deslizar")
        // Al soltar el dedo el botón se queda a la vista (pedido de Adrian).
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(delete.exists && delete.isHittable,
                      "el botón Eliminar no se mantuvo tras soltar")
        delete.tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 1"), object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed,
                       "el registro no desapareció del Historial")
        // Tendencias sin el borrado: queda el de 2:00 con nota 92.
        app.tabBars.buttons["Tendencias"].tap()
        XCTAssertTrue(app.staticTexts["Media: 2:00 · la línea marca 2"].waitForExistence(timeout: 10),
                      "Tendencias no recalculó la duración sin el registro borrado")
        XCTAssertTrue(app.staticTexts["Media: 92 sobre 100"].exists,
                      "Tendencias no recalculó la puntuación sin el registro borrado")
    }

    // Tendencias muestra sus tres tarjetas (pedido de Adrián 02:03, 13-nov).
    func testTendenciasMuestraTarjetas() throws {
        let app = launch(["-seedDemo", "-openTab", "tendencias"])
        XCTAssertTrue(app.staticTexts["Cepillados al día"].waitForExistence(timeout: 15),
                      "no aparece la tarjeta de cepillados al día")
        XCTAssertTrue(app.staticTexts["Duración media"].exists, "no aparece la tarjeta de duración")
        XCTAssertTrue(app.staticTexts["Puntuación media"].exists, "no aparece la tarjeta de puntuación")
        // Zonas (pedido de Adrián 17:20, 19-nov): tarjeta con el agregado de todos los cepillados
        XCTAssertTrue(app.staticTexts["Qué zonas cepillas mejor"].exists, "no aparece la tarjeta de zonas")
        XCTAssertTrue(app.staticTexts["Mejor: Superior izq. exterior · Peor: Inferior der. interior"].exists,
                      "no aparece el resumen mejor/peor zona")
    }

    // El toggle de Cambio de zona responde en Ajustes.
    func testAjustesToggleResponde() throws {
        let app = launch(["-seedDemo", "-openTab", "ajustes"])
        let t = app.switches["Cambio de zona"].firstMatch
        XCTAssertTrue(t.waitForExistence(timeout: 15), "no aparece el toggle")
        // Re-resolver antes de tocar (los handles cacheados pueden dar
        // coordenadas viejas si el layout se mueve) y margen amplio: el
        // simulador de CI puede tardar decenas de segundos en aplicar el binding.
        let before = app.switches["Cambio de zona"].firstMatch.value as? String ?? "?"
        let sw = app.switches["Cambio de zona"].firstMatch
        if sw.isHittable { sw.tap() } else { sw.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let exp = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", before),
            object: app.switches["Cambio de zona"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 45), .completed,
                       "el toggle no cambió al tocarlo")
    }

    // El 3D responde al arrastre y al pellizco (gestos en JS, reportados por fetch).
    func testRenderGiraYPinch() throws {
        let app = launch(["-seedDemo", "-hoySelectBad", "-openTab", "hoy"])
        let state = app.staticTexts["rot-state"].firstMatch
        XCTAssertTrue(state.waitForExistence(timeout: 20), "no aparece el 3D")
        // OJO: XCTest devuelve SNAPSHOTS OBSOLETOS al leer .label de un elemento
        // ya resuelto. Hay que usar expectativas con predicado (reevaluan con
        // snapshot fresco) o releer la consulta entera cada vez.
        func fresh() -> String { app.staticTexts["rot-state"].firstMatch.label }
        // Las clases con zonas malas tienen que haber llegado al JS (eco por fetch/postMessage)
        // Margen amplio: en el simulador el GLB tarda decenas de segundos en
        // montar por SwiftShader; el eco de clases reales llega tras ese montaje.
        let badExp = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "bad", " ready"),
            object: app.staticTexts["rot-state"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [badExp], timeout: 210), .completed,
                       "las clases reales no llegaron al render. rot-state: \(fresh())")
        let v0 = fresh()
        app.webViews.firstMatch.swipeRight()
        let rotExp = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", v0),
            object: app.staticTexts["rot-state"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [rotExp], timeout: 8), .completed,
                       "el arrastre no cambió la rotación. rot-state: \(fresh())")
        let v1 = fresh().components(separatedBy: " zoom ").last?.components(separatedBy: " ").first ?? ""
        app.webViews.firstMatch.pinch(withScale: 1.6, velocity: 1)
        let zoomExp = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@ AND NOT (label CONTAINS %@)", " zoom ", " zoom " + v1 + " "),
            object: app.staticTexts["rot-state"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [zoomExp], timeout: 8), .completed,
                       "el pellizco no cambió el zoom. rot-state: \(fresh())")
    }
    func testDetalleGiraSinDesplazarLaHoja() throws {
        let app = launch(["-seedDemo", "-openTab", "historial", "-openDetailBad"])
        verifyIsolatedRotation(in: app, closesSheet: true)
    }

    func testTendenciasGiraSinDesplazarLaPantalla() throws {
        let app = launch(["-seedDemo", "-openTab", "tendencias"])
        let view = app.webViews.firstMatch
        let frame = app.frame
        // Desplazamiento real: no depende de que el scroll programático de
        // capturas haya terminado antes del primer snapshot de XCTest.
        for _ in 0..<4 {
            if view.exists, view.isHittable, view.frame.midY < frame.midY + 120 { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.69))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        verifyIsolatedRotation(in: app, outsideDirection: 1)
    }

    private func verifyIsolatedRotation(in app: XCUIApplication, outsideDirection: CGFloat = -1, closesSheet: Bool = false) {
        let state = app.descendants(matching: .any).matching(identifier: "rot-state").firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", " ready"), object: state)
        guard XCTWaiter.wait(for: [ready], timeout: 210) == .completed else {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.lifetime = .keepAlways
            add(shot)
            XCTFail("Sin señal de 3D listo. Estado: \(state.exists ? state.label : "no accesible"); lienzos: \(app.webViews.count)")
            return
        }
        let view = app.webViews.firstMatch
        guard view.isHittable else { XCTFail("El lienzo no recibe toques"); return }
        let b = view.frame
        let old = state.label
        let start = view.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.67))
        let finish = view.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.34))
        start.press(forDuration: 0.05, thenDragTo: finish)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", old), object: state)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, "El arrastre diagonal no giró el modelo")
        XCTAssertEqual(app.webViews.firstMatch.frame.midY, b.midY, accuracy: 3, "La pantalla se desplazó al girar el modelo")

        // Comienza por encima del lienzo: ese gesto sí debe desplazar la página.
        let frame = app.frame
        let top = max(frame.minY + 115, b.minY - 22)
        guard top < b.minY else { XCTFail("No hay espacio visible fuera del lienzo"); return }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let outside = origin.withOffset(CGVector(dx: b.midX - frame.minX, dy: top - frame.minY))
        if closesSheet {
            // Detalle sin scroll: deslizar abajo fuera de la mandíbula cierra la hoja.
            let end = outside.withOffset(CGVector(dx: 0, dy: 420))
            outside.press(forDuration: 0.05, thenDragTo: end)
            let gone = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"),
                object: app.buttons["detail-close"].firstMatch)
            XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed,
                           "la hoja no se cerró deslizando abajo fuera de la mandíbula")
        } else {
            let outsideEnd = outside.withOffset(CGVector(dx: 0, dy: 65 * outsideDirection))
            outside.press(forDuration: 0.05, thenDragTo: outsideEnd)
            XCTAssertGreaterThan(abs(app.webViews.firstMatch.frame.midY - b.midY), 5, "El scroll fuera del lienzo no se movió")
        }
    }

}
