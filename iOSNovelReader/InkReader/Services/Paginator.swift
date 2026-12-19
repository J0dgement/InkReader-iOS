import Foundation
import UIKit
import CoreText
import CoreGraphics

struct ReaderPage: Identifiable {
    let id: Int
    let index: Int
    let charRange: NSRange
    let attributedText: NSAttributedString
    let plainPreview: String
}

enum Paginator {
    static func paginate(
        chapterTitle: String,
        chapterBody: String,
        canvasSize: CGSize,
        fontFamily: ReaderFontFamily,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        textColor: UIColor
    ) -> [ReaderPage] {
        guard canvasSize.width > 40, canvasSize.height > 40 else {
            return []
        }

        let fullAttr = NSMutableAttributedString()

        // Chapter heading at top of first page
        let titleFont = fontFamily.uiFont(size: fontSize + 4, weight: .semibold)
        let titleStyle = NSMutableParagraphStyle()
        titleStyle.lineSpacing = lineSpacing * 0.6
        titleStyle.paragraphSpacing = lineSpacing * 1.4
        titleStyle.alignment = .left

        let cleanTitle = chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty {
            let titleAttr = NSAttributedString(
                string: cleanTitle + "\n",
                attributes: [
                    .font: titleFont,
                    .foregroundColor: textColor,
                    .paragraphStyle: titleStyle
                ]
            )
            fullAttr.append(titleAttr)
        }

        // Body text styling
        let bodyFont = fontFamily.uiFont(size: fontSize, weight: .regular)
        let bodyStyle = NSMutableParagraphStyle()
        bodyStyle.lineSpacing = lineSpacing
        bodyStyle.paragraphSpacing = lineSpacing * 0.75
        bodyStyle.alignment = .justified
        bodyStyle.lineBreakMode = .byWordWrapping

        let bodyText = chapterBody.isEmpty ? "（本章暂无正文）" : chapterBody
        let bodyAttr = NSAttributedString(
            string: bodyText,
            attributes: [
                .font: bodyFont,
                .foregroundColor: textColor,
                .paragraphStyle: bodyStyle
            ]
        )
        fullAttr.append(bodyAttr)

        let totalLength = fullAttr.length
        guard totalLength > 0 else { return [] }

        let framesetter = CTFramesetterCreateWithAttributedString(fullAttr as CFAttributedString)
        let rect = CGRect(origin: .zero, size: canvasSize)
        let path = CGPath(rect: rect, transform: nil)

        var pages: [ReaderPage] = []
        var cursor = 0
        var pageIndex = 0
        let nsFullString = fullAttr.string as NSString

        while cursor < totalLength {
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRangeMake(cursor, 0),
                path,
                nil
            )
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            let length = max(visibleRange.length, 1)
            let safeLength = min(length, totalLength - cursor)
            let pageRange = NSRange(location: cursor, length: safeLength)

            let subAttr = fullAttr.attributedSubstring(from: pageRange)
            let rawSnippet = nsFullString
                .substring(with: pageRange)
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "　", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = String(rawSnippet.prefix(36))

            pages.append(
                ReaderPage(
                    id: pageIndex,
                    index: pageIndex,
                    charRange: pageRange,
                    attributedText: subAttr,
                    plainPreview: preview.isEmpty ? cleanTitle : preview
                )
            )

            cursor += safeLength
            pageIndex += 1

            // Safety guard against unexpected degenerate layouts
            if pageIndex > 5000 { break }
        }

        return pages
    }

    static func pageIndex(containing charOffset: Int, in pages: [ReaderPage]) -> Int {
        guard !pages.isEmpty else { return 0 }
        if charOffset <= 0 { return 0 }
        for page in pages {
            let start = page.charRange.location
            let end = page.charRange.location + page.charRange.length
            if charOffset >= start && charOffset < end {
                return page.index
            }
        }
        return pages.count - 1
    }
}
