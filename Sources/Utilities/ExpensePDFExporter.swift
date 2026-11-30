import Foundation
import UIKit

enum ExpensePDFExporter {
    static func makePDF(expense: Expense, currencyCode: String, receiptImage: UIImage?) -> Data {
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842) // A4 @ 72dpi
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)

        let titleFont = UIFont.systemFont(ofSize: 24, weight: .bold)
        let headingFont = UIFont.systemFont(ofSize: 14, weight: .semibold)
        let bodyFont = UIFont.systemFont(ofSize: 13, weight: .regular)

        let amountText = Formatters.currency(code: currencyCode)
            .string(from: NSNumber(value: expense.amount)) ?? "\(expense.amount)"
        let dateText = DateFormatter.localizedString(from: expense.date, dateStyle: .medium, timeStyle: .none)

        return renderer.pdfData { context in
            context.beginPage()

            let margin: CGFloat = 40
            let maxTextWidth = bounds.width - (margin * 2)
            var y: CGFloat = margin

            drawText("Expense Receipt", font: titleFont, at: CGPoint(x: margin, y: y), width: maxTextWidth)
            y += 40

            y = drawPair("Title", expense.title, headingFont: headingFont, bodyFont: bodyFont, x: margin, y: y, width: maxTextWidth)
            y = drawPair("Amount", amountText, headingFont: headingFont, bodyFont: bodyFont, x: margin, y: y, width: maxTextWidth)
            y = drawPair("Category", expense.displayCategoryLabel, headingFont: headingFont, bodyFont: bodyFont, x: margin, y: y, width: maxTextWidth)
            y = drawPair("Date", dateText, headingFont: headingFont, bodyFont: bodyFont, x: margin, y: y, width: maxTextWidth)

            if !expense.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                y += 8
                drawText("Notes", font: headingFont, at: CGPoint(x: margin, y: y), width: maxTextWidth)
                y += 18
                y = drawWrappedText(expense.notes, font: bodyFont, at: CGPoint(x: margin, y: y), width: maxTextWidth)
            }

            if let receiptImage {
                y += 16
                drawText("Attached Receipt", font: headingFont, at: CGPoint(x: margin, y: y), width: maxTextWidth)
                y += 20

                let imageMaxWidth = maxTextWidth
                let imageMaxHeight = bounds.height - y - margin
                if imageMaxHeight > 80 {
                    let imageRect = aspectFitRect(
                        imageSize: receiptImage.size,
                        in: CGRect(x: margin, y: y, width: imageMaxWidth, height: imageMaxHeight)
                    )
                    receiptImage.draw(in: imageRect)
                }
            }
        }
    }

    private static func drawPair(
        _ label: String,
        _ value: String,
        headingFont: UIFont,
        bodyFont: UIFont,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat
    ) -> CGFloat {
        drawText(label, font: headingFont, at: CGPoint(x: x, y: y), width: width)
        return drawWrappedText(value, font: bodyFont, at: CGPoint(x: x, y: y + 18), width: width) + 10
    }

    @discardableResult
    private static func drawText(_ text: String, font: UIFont, at point: CGPoint, width: CGFloat) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.label
        ]
        let rect = CGRect(x: point.x, y: point.y, width: width, height: .greatestFiniteMagnitude)
        let size = (text as NSString).boundingRect(
            with: rect.size,
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        ).size
        (text as NSString).draw(in: CGRect(x: point.x, y: point.y, width: width, height: ceil(size.height)), withAttributes: attrs)
        return point.y + ceil(size.height)
    }

    @discardableResult
    private static func drawWrappedText(_ text: String, font: UIFont, at point: CGPoint, width: CGFloat) -> CGFloat {
        drawText(text, font: font, at: point, width: width)
    }

    private static func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let widthRatio = bounds.width / imageSize.width
        let heightRatio = bounds.height / imageSize.height
        let scale = min(widthRatio, heightRatio)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let x = bounds.origin.x + (bounds.width - drawSize.width) / 2
        let y = bounds.origin.y + (bounds.height - drawSize.height) / 2
        return CGRect(origin: CGPoint(x: x, y: y), size: drawSize)
    }
}
