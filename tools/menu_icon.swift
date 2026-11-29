// SPDX-License-Identifier: MPL-2.0
// Draws the menu bar icon from the letter in the app icon:
//   swift tools/menu_icon.swift
import AppKit

let svg = try! String(contentsOfFile: "app/Resources/AppIcon.icon/Assets/letter.svg", encoding: .utf8)
let data = svg.components(separatedBy: "d=\"")[1].components(separatedBy: "\"")[0]
let path = NSBezierPath()
let scanner = Scanner(string: data)
func point() -> NSPoint { NSPoint(x: scanner.scanDouble()!, y: scanner.scanDouble()!) }
while let command = scanner.scanCharacter() {
    switch command {
    case "M": path.move(to: point())
    case "L": path.line(to: point())
    case "Q":
        let (control, end) = (point(), point())
        path.curve(to: end, controlPoint: control)
    case "C":
        let (a, b, end) = (point(), point(), point())
        path.curve(to: end, controlPoint1: a, controlPoint2: b)
    case "Z": path.close()
    default: fatalError("unexpected \(command)")
    }
}
let size = NSSize(width: 18, height: 16)
let bounds = path.bounds
let scale = min(16 / bounds.width, 12 / bounds.height)
path.transform(using: AffineTransform(translationByX: -bounds.midX, byY: -bounds.midY))
path.transform(using: AffineTransform(scaleByX: scale, byY: -scale))
path.transform(using: AffineTransform(translationByX: size.width / 2, byY: size.height / 2))

var box = NSRect(origin: .zero, size: size)
let pdf = CGContext(URL(filePath: "app/Resources/MenuIcon.pdf") as CFURL, mediaBox: &box, nil)!
pdf.beginPDFPage(nil)
pdf.addPath(path.cgPath)
pdf.setFillColor(.black)
pdf.fillPath()
pdf.endPDFPage()
pdf.closePDF()
