import Foundation
import UIKit
import CoreText
import CoreGraphics

enum ReaderPageContent {
    case text(NSAttributedString)
    case image(name: String, caption: String?)
}

struct ReaderPage: Identifiable {
    let id: Int
    let index: Int
    let charRange: NSRange
    let content: ReaderPageContent
    let plainPreview: String
}

enum Paginator {
    static func extractImageName(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("[[IMG:") && trimmed.hasSuffix("]]") else { return nil }
        let start = trimmed.index(trimmed.startIndex, offsetBy: 6)
        let end = trimmed.index(trimmed.endIndex, offsetBy: -2)
        let name = String(trimmed[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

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

        let cleanTitle = chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        // Split chapter body into ordered text segments and image markers
        enum Segment {
            case text(String)
            case image(String)
        }

        var segments: [Segment] = []
        var textBuffer: [String] = []

        for line in chapterBody.components(separatedBy: "\n") {
            if let imgName = extractImageName(from: line) {
                if !textBuffer.isEmpty {
                    segments.append(.text(textBuffer.joined(separator: "\n")))
                    textBuffer.removeAll()
                }
                segments.append(.image(imgName))
            } else if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                textBuffer.append(line)
            }
        }
        if !textBuffer.isEmpty {
            segments.append(.text(textBuffer.joined(separator: "\n")))
        }
        if segments.isEmpty {
            segments.append(.text("（本章暂无正文）"))
        }

        let titleFont = fontFamily.uiFont(size: fontSize + 4, weight: .semibold)
        let titleStyle = NSMutableParagraphStyle()
        titleStyle.lineSpacing = lineSpacing * 0.6
        titleStyle.paragraphSpacing = lineSpacing * 1.4
        titleStyle.alignment = .left

        let bodyFont = fontFamily.uiFont(size: fontSize, weight: .regular)
        let bodyStyle = NSMutableParagraphStyle()
        bodyStyle.lineSpacing = lineSpacing
        bodyStyle.paragraphSpacing = lineSpacing * 0.75
        bodyStyle.alignment = .justified
        bodyStyle.lineBreakMode = .byWordWrapping

        let rect = CGRect(origin: .zero, size: canvasSize)
        let path = CGPath(rect: rect, transform: nil)

        var pages: [ReaderPage] = []
        var globalCharOffset = 0
        var titlePlaced = false

        for segment in segments {
            switch segment {
            case .image(let imageName):
                let caption = (!titlePlaced && !cleanTitle.isEmpty) ? cleanTitle : nil
                titlePlaced = true
                let pageIdx = pages.count
                pages.append(
                    ReaderPage(
                        id: pageIdx,
                        index: pageIdx,
                        charRange: NSRange(location: globalCharOffset, length: 1),
                        content: .image(name: imageName, caption: caption),
                        plainPreview: caption ?? "插图"
                    )
                )
                globalCharOffset += 1

            case .text(let chunkText):
                let fullAttr = NSMutableAttributedString()
                if !titlePlaced && !cleanTitle.isEmpty {
                    fullAttr.append(
                        NSAttributedString(
                            string: cleanTitle + "\n",
                            attributes: [
                                .font: titleFont,
                                .foregroundColor: textColor,
                                .paragraphStyle: titleStyle
                            ]
                        )
                    )
                    titlePlaced = true
                }
                fullAttr.append(
                    NSAttributedString(
                        string: chunkText,
                        attributes: [
                            .font: bodyFont,
                            .foregroundColor: textColor,
                            .paragraphStyle: bodyStyle
                        ]
                    )
                )

                let totalLength = fullAttr.length
                guard totalLength > 0 else { continue }

                let framesetter = CTFramesetterCreateWithAttributedString(fullAttr as CFAttributedString)
                let nsFullString = fullAttr.string as NSString
                var cursor = 0

                while cursor < totalLength {
                    let frame = CTFramesetterCreateFrame(
                        framesetter,
                        CFRangeMake(cursor, 0),
                        path,
                        nil
                    )
                    let visibleRange = CTFrameGetVisibleStringRange(frame)
                    let safeLength = min(max(visibleRange.length, 1), totalLength - cursor)
                    let localRange = NSRange(location: cursor, length: safeLength)
                    let globalRange = NSRange(location: globalCharOffset + cursor, length: safeLength)

                    let subAttr = fullAttr.attributedSubstring(from: localRange)
                    let rawSnippet = nsFullString
                        .substring(with: localRange)
                        .replacingOccurrences(of: "\n", with: " ")
                        .replacingOccurrences(of: "　", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let preview = String(rawSnippet.prefix(36))

                    let pageIdx = pages.count
                    pages.append(
                        ReaderPage(
                            id: pageIdx,
                            index: pageIdx,
                            charRange: globalRange,
                            content: .text(subAttr),
                            plainPreview: preview.isEmpty ? cleanTitle : preview
                        )
                    )

                    cursor += safeLength
                    if pages.count > 5000 { break }
                }

                globalCharOffset += totalLength
            }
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
