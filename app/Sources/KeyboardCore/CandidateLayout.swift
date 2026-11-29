// SPDX-License-Identifier: MPL-2.0
import AppKit
import ShuvroKit

/// Where each candidate of the visible page goes.
public struct CandidateLayout {
    /// Candidates on a page, one for each number key. Same as the engine's.
    public static let page = 9
    static let inset: CGFloat = 6
    static let widest: CGFloat = 420
    static let rowWidest: CGFloat = 620

    public struct Cell {
        public var index: Int
        public var frame: NSRect
        var number: NSAttributedString
        var word: NSAttributedString
        var selectedWord: NSAttributedString
    }

    public private(set) var cells: [Cell] = []
    public private(set) var size = NSSize.zero
    public private(set) var footer: (text: NSAttributedString, frame: NSRect)?

    public init(candidates: [String], selected: Int, settings: ListSettings, numbers: Bool) {
        guard !candidates.isEmpty else { return }
        let first = min(max(selected, 0), candidates.count - 1) / Self.page * Self.page
        let visible = first..<min(first + Self.page, candidates.count)

        let font = NSFont(name: settings.fontName, size: settings.fontSize)
            ?? .systemFont(ofSize: settings.fontSize)
        let small = NSFont.monospacedDigitSystemFont(ofSize: max(10, settings.fontSize * 0.6), weight: .medium)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail

        func words(_ text: String, _ color: NSColor) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        }
        for index in visible {
            let number = numbers ? "\(index - first + 1)" : ""
            cells.append(Cell(
                index: index, frame: .zero,
                number: NSAttributedString(string: number, attributes: [.font: small]),
                word: words(candidates[index], .labelColor),
                selectedWord: words(candidates[index], .alternateSelectedControlTextColor)))
        }

        let height = ceil(cells.map { $0.word.size().height }.max() ?? 0) + 8
        let widths = cells.map {
            min(ceil($0.word.size().width) + Self.numberWidth($0.number) + 20, Self.widest)
        }
        if settings.horizontal {
            place(widths: widths, height: height)
        } else {
            let width = max(widths.max() ?? 0, 120)
            for i in cells.indices {
                cells[i].frame = NSRect(x: Self.inset, y: Self.inset + CGFloat(i) * height, width: width, height: height)
            }
            size = NSSize(width: width + 2 * Self.inset, height: CGFloat(cells.count) * height + 2 * Self.inset)
        }
        if candidates.count > Self.page {
            addFooter(page: first / Self.page + 1, of: (candidates.count - 1) / Self.page + 1)
        }
    }

    static func numberWidth(_ number: NSAttributedString) -> CGFloat {
        number.length == 0 ? 0 : ceil(number.size().width) + 8
    }

    /// Side by side, continuing on the next line when a line is full.
    private mutating func place(widths: [CGFloat], height: CGFloat) {
        var x = Self.inset, y = Self.inset, right: CGFloat = 0
        for i in cells.indices {
            if x > Self.inset, x + widths[i] > Self.rowWidest {
                x = Self.inset
                y += height
            }
            cells[i].frame = NSRect(x: x, y: y, width: widths[i], height: height)
            x += widths[i] + 2
            right = max(right, x - 2)
        }
        size = NSSize(width: right + Self.inset, height: y + height + Self.inset)
    }

    private mutating func addFooter(page: Int, of pages: Int) {
        let text = NSAttributedString(string: "\(page) / \(pages)", attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor,
        ])
        let height = ceil(text.size().height)
        let width = ceil(text.size().width)
        let frame = NSRect(x: size.width - width - 14, y: size.height - 2, width: width, height: height)
        footer = (text, frame)
        size.height += height + 4
    }

    /// Below the caret, or above it when there is no room, and on the screen.
    public static func origin(for size: NSSize, caret: NSRect, in screen: NSRect) -> NSPoint {
        let gap: CGFloat = 4
        var point = NSPoint(x: caret.minX - inset, y: caret.minY - gap - size.height)
        if point.y < screen.minY {
            point.y = caret.maxY + gap
        }
        point.x = min(max(point.x, screen.minX + gap), max(screen.maxX - size.width - gap, screen.minX + gap))
        point.y = min(max(point.y, screen.minY + gap), max(screen.maxY - size.height - gap, screen.minY + gap))
        return point
    }
}
