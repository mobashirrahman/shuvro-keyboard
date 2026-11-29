// SPDX-License-Identifier: MPL-2.0
import XCTest
@testable import KeyboardCore
@testable import ShuvroKit

/// Draws the candidate list. Set SHUVRO_RENDER to a folder to keep the images.
final class RenderTests: XCTestCase {
    func testTheListDraws() throws {
        let engine = Engine(folder: nil)
        let result = engine.type("boro", in: 1)
        for (name, horizontal, appearance) in [
            ("down-light", false, NSAppearance.Name.aqua), ("down-dark", false, .darkAqua),
            ("across-light", true, .aqua), ("across-dark", true, .darkAqua),
        ] {
            var settings = ListSettings()
            settings.horizontal = horizontal
            let view = CandidateView()
            view.appearance = NSAppearance(named: appearance)
            view.show(result.candidates, selected: 1, settings: settings, numbers: true)
            let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: image)
            XCTAssertEqual(view.accessibilityChildren()?.count, 9)

            // The list draws on glass, so the selection is the opaque part.
            let cell = view.layout.cells[1].frame
            let scale = CGFloat(image.pixelsWide) / view.bounds.width
            let edge = image.colorAt(x: Int((cell.minX + 4) * scale), y: Int(cell.midY * scale))
            XCTAssertGreaterThan(edge?.alphaComponent ?? 0, 0.9, name)
            let plain = view.layout.cells[0].frame
            let empty = image.colorAt(x: Int((plain.minX + 4) * scale), y: Int(plain.midY * scale))
            XCTAssertLessThan(empty?.alphaComponent ?? 1, 0.1, name)

            if let folder = ProcessInfo.processInfo.environment["SHUVRO_RENDER"] {
                let backed = NSImage(size: view.bounds.size, flipped: false) { rect in
                    (appearance == .aqua ? NSColor(white: 0.95, alpha: 1) : NSColor(white: 0.15, alpha: 1)).setFill()
                    rect.fill()
                    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    return true
                }
                let png = NSBitmapImageRep(data: try XCTUnwrap(backed.tiffRepresentation))?.representation(using: .png, properties: [:])
                try png?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
            }
        }
    }
}
