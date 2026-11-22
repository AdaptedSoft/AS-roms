import AppKit
import Foundation
import UniformTypeIdentifiers
import SwiftUI

/// Fichier exporté par le panneau système (PDF ou CSV), contenu déjà prêt.
struct DataDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf, .commaSeparatedText]
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Rapport PDF (F-09) : titre, lignes d'information, tableaux paginés. Dessiné avec CoreGraphics, sans bibliothèque.
struct PdfReport {
    enum Block {
        case heading(String)
        case keyValues([(String, String)])
        case text(String)
        /// En-têtes, lignes, poids relatifs des colonnes.
        case table(headers: [String], rows: [[String]], weights: [CGFloat])
    }

    var title: String
    var subtitle: String
    var blocks: [Block]
    var pageLabel: (Int) -> String

    private static let pageSize = CGSize(width: 842, height: 595)  // A4 paysage
    private static let margin: CGFloat = 36
    private static var bodyFont: NSFont { .systemFont(ofSize: 8.5) }
    private static var boldFont: NSFont { .boldSystemFont(ofSize: 8.5) }
    private static var titleFont: NSFont { .boldSystemFont(ofSize: 18) }
    private static var headingFont: NSFont { .boldSystemFont(ofSize: 12) }
    private static let rowHeight: CGFloat = 13

    func render() -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data) else { return Data() }
        var box = CGRect(origin: .zero, size: Self.pageSize)
        guard let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        var page = Page(context: context, pageLabel: pageLabel)
        page.begin()
        page.draw(title, font: Self.titleFont, height: 24)
        page.draw(subtitle, font: Self.bodyFont, color: .secondaryLabelColor, height: 14)
        page.space(8)
        for block in blocks {
            switch block {
            case .heading(let text):
                page.space(6)
                page.ensure(30)
                page.draw(text, font: Self.headingFont, height: 18)
            case .text(let text):
                page.ensure(Self.rowHeight)
                page.draw(text, font: Self.bodyFont, height: Self.rowHeight)
            case .keyValues(let pairs):
                for (key, value) in pairs {
                    page.ensure(Self.rowHeight)
                    page.drawRow([key, value], weights: [1, 4], font: Self.bodyFont, keyBold: true)
                }
            case .table(let headers, let rows, let weights):
                page.ensure(Self.rowHeight * 3)
                page.drawRow(headers, weights: weights, font: Self.boldFont, keyBold: false, rule: true)
                for row in rows {
                    if page.needsNewPage(Self.rowHeight) {
                        page.newPage()
                        page.drawRow(headers, weights: weights, font: Self.boldFont, keyBold: false, rule: true)
                    }
                    page.drawRow(row, weights: weights, font: Self.bodyFont, keyBold: false)
                }
            }
        }
        page.end()
        context.closePDF()
        return data as Data
    }

    /// Curseur de page : origine en haut à gauche (le contexte PDF est retourné).
    private struct Page {
        let context: CGContext
        let pageLabel: (Int) -> String
        var number = 0
        var y: CGFloat = 0

        init(context: CGContext, pageLabel: @escaping (Int) -> String) {
            self.context = context
            self.pageLabel = pageLabel
        }

        mutating func begin() {
            number += 1
            context.beginPDFPage(nil)
            // Repère : (0,0) en haut à gauche, y vers le bas.
            context.translateBy(x: 0, y: PdfReport.pageSize.height)
            context.scaleBy(x: 1, y: -1)
            y = PdfReport.margin
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        }

        mutating func end() {
            let label = pageLabel(number)
            drawText(label, in: CGRect(x: PdfReport.margin, y: PdfReport.pageSize.height - PdfReport.margin + 6, width: PdfReport.pageSize.width - 2 * PdfReport.margin, height: 12), font: PdfReport.bodyFont, color: .secondaryLabelColor, alignment: .right)
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }

        mutating func newPage() {
            end()
            begin()
        }

        func needsNewPage(_ height: CGFloat) -> Bool {
            y + height > PdfReport.pageSize.height - PdfReport.margin - 14
        }

        mutating func ensure(_ height: CGFloat) {
            if needsNewPage(height) { newPage() }
        }

        mutating func space(_ height: CGFloat) { y += height }

        mutating func draw(_ text: String, font: NSFont, color: NSColor = .labelColor, height: CGFloat) {
            drawText(text, in: CGRect(x: PdfReport.margin, y: y, width: PdfReport.pageSize.width - 2 * PdfReport.margin, height: height), font: font, color: color, alignment: .left)
            y += height
        }

        mutating func drawRow(_ cells: [String], weights: [CGFloat], font: NSFont, keyBold: Bool, rule: Bool = false) {
            let total = weights.reduce(0, +)
            let width = PdfReport.pageSize.width - 2 * PdfReport.margin
            var x = PdfReport.margin
            for (index, cell) in cells.enumerated() {
                let weight = index < weights.count ? weights[index] : 1
                let cellWidth = width * weight / total
                let cellFont = keyBold && index == 0 ? PdfReport.boldFont : font
                drawText(cell, in: CGRect(x: x, y: y, width: cellWidth - 4, height: PdfReport.rowHeight), font: cellFont, color: .labelColor, alignment: .left)
                x += cellWidth
            }
            if rule {
                context.setStrokeColor(NSColor.separatorColor.cgColor)
                context.setLineWidth(0.5)
                context.move(to: CGPoint(x: PdfReport.margin, y: y + PdfReport.rowHeight - 1))
                context.addLine(to: CGPoint(x: PdfReport.pageSize.width - PdfReport.margin, y: y + PdfReport.rowHeight - 1))
                context.strokePath()
            }
            y += PdfReport.rowHeight
        }

        private func drawText(_ text: String, in rect: CGRect, font: NSFont, color: NSColor, alignment: NSTextAlignment) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingMiddle
            paragraph.alignment = alignment
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin], attributes: attributes)
        }
    }
}
