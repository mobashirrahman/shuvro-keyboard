// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit

/// Draws the visible candidates. It is drawn rather than built from controls so
/// that it keeps up with fast typing.
public final class CandidateView: NSView {
    public private(set) var layout = CandidateLayout(candidates: [], selected: 0, settings: .init(), numbers: true)
    private var selected = 0
    var onPick: ((Int) -> Void)?

    public override var isFlipped: Bool { true }
    public override var allowsVibrancy: Bool { false }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public func show(_ candidates: [String], selected: Int, settings: ListSettings, numbers: Bool) {
        layout = CandidateLayout(candidates: candidates, selected: selected, settings: settings, numbers: numbers)
        self.selected = selected
        setFrameSize(layout.size)
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        for cell in layout.cells {
            let chosen = cell.index == selected
            if chosen {
                NSColor.controlAccentColor.setFill()
                NSBezierPath(roundedRect: cell.frame, xRadius: 9, yRadius: 9).fill()
            }
            var x = cell.frame.minX + 10
            let numberWidth = CandidateLayout.numberWidth(cell.number)
            if numberWidth > 0 {
                let number = NSMutableAttributedString(attributedString: cell.number)
                let color: NSColor = chosen ? .alternateSelectedControlTextColor : .secondaryLabelColor
                number.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: number.length))
                number.draw(at: NSPoint(x: x, y: cell.frame.midY - number.size().height / 2))
                x += numberWidth
            }
            let word = chosen ? cell.selectedWord : cell.word
            let height = ceil(word.size().height)
            word.draw(
                with: NSRect(x: x, y: cell.frame.midY - height / 2, width: cell.frame.maxX - x - 8, height: height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
        if let footer = layout.footer {
            footer.text.draw(at: footer.frame.origin)
        }
    }

    public override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let cell = layout.cells.first(where: { $0.frame.contains(point) }) {
            onPick?(cell.index)
        }
    }

    // MARK: Accessibility

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .list }
    public override func accessibilityLabel() -> String? { "Suggestions" }

    public override func accessibilityChildren() -> [Any]? {
        layout.cells.map { cell in
            let element = NSAccessibilityElement()
            element.setAccessibilityRole(.staticText)
            element.setAccessibilityParent(self)
            element.setAccessibilityLabel(cell.word.string)
            element.setAccessibilitySelected(cell.index == selected)
            element.setAccessibilityFrameInParentSpace(NSRect(
                x: cell.frame.minX, y: bounds.height - cell.frame.maxY,
                width: cell.frame.width, height: cell.frame.height))
            return element
        }
    }
}
