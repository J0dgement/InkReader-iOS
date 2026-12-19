import Foundation

enum BookParseError: LocalizedError {
    case unreadableText
    case emptyContent
    case invalidEPUB(String)

    var errorDescription: String? {
        switch self {
        case .unreadableText:
            return "无法识别该文本编码（请确认为 TXT 或 EPUB 文件）"
        case .emptyContent:
            return "未能从文件中提取到有效正文内容"
        case .invalidEPUB(let reason):
            return "EPUB 解析失败：\(reason)"
        }
    }
}

struct ParsedBookResult {
    let title: String
    let author: String
    let format: BookFormat
    let chapters: [Chapter]
    let totalWords: Int
    let coverImageData: Data?
    let images: [String: Data]
}

enum BookParser {
    private static let maxSingleSectionLength = 14_000

    private static let chapterRegex: NSRegularExpression? = {
        let pattern = #"^\s*(第[零一二三四五六七八九十百千万两0-9]{1,9}[章节回卷集部篇]|楔子|序章|序言|前言|引子|番外|尾声|终章|[Cc]hapter\s+\d+|CHAPTER\s+[IVXLCDM\d]+)([ \t:：、.\-—_].*)?$"#
        return try? NSRegularExpression(pattern: pattern, options: [])
    }()

    static func parseFile(at url: URL, fallbackTitle: String? = nil) throws -> ParsedBookResult {
        let ext = url.pathExtension.lowercased()
        let data = try Data(contentsOf: url)
        let baseName = fallbackTitle ?? url.deletingPathExtension().lastPathComponent
        if ext == "epub" || isZipHeader(data) {
            return try parseEPUB(data: data, fallbackTitle: baseName)
        } else {
            return try parseTXT(data: data, title: baseName)
        }
    }

    static func parseData(_ data: Data, fileName: String) throws -> ParsedBookResult {
        let url = URL(fileURLWithPath: fileName)
        let ext = url.pathExtension.lowercased()
        let baseName = url.deletingPathExtension().lastPathComponent
        if ext == "epub" || isZipHeader(data) {
            return try parseEPUB(data: data, fallbackTitle: baseName.isEmpty ? "未命名书籍" : baseName)
        } else {
            return try parseTXT(data: data, title: baseName.isEmpty ? "未命名书籍" : baseName)
        }
    }

    private static func isZipHeader(_ data: Data) -> Bool {
        data.count >= 4 && data[0] == 0x50 && data[1] == 0x4B && data[2] == 0x03 && data[3] == 0x04
    }

    // MARK: - TXT Parser

    static func parseTXT(data: Data, title: String, author: String = "本地导入") throws -> ParsedBookResult {
        guard let rawText = TextEncodingDetector.decode(data) else {
            throw BookParseError.unreadableText
        }

        let lines = rawText.components(separatedBy: "\n")
        var rawSections: [(title: String, paragraphs: [String])] = []
        var currentTitle = "开始"
        var currentParagraphs: [String] = []
        var detectedAuthor = author

        for (lineIdx, rawLine) in lines.enumerated() {
            let trimmed = rawLine
                .replacingOccurrences(of: "\u{3000}", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.isEmpty { continue }

            // Detect author line near top of file
            if lineIdx < 15 && detectedAuthor == "本地导入" {
                if let extracted = extractAuthor(from: trimmed) {
                    detectedAuthor = extracted
                }
            }

            if isChapterHeading(trimmed) {
                if !currentParagraphs.isEmpty {
                    rawSections.append((title: currentTitle, paragraphs: currentParagraphs))
                    currentParagraphs = []
                }
                currentTitle = trimmed
            } else {
                currentParagraphs.append("　　" + trimmed)
            }
        }

        if !currentParagraphs.isEmpty {
            rawSections.append((title: currentTitle, paragraphs: currentParagraphs))
        }

        guard !rawSections.isEmpty else {
            throw BookParseError.emptyContent
        }

        var finalChapters: [Chapter] = []
        let hasExplicitChapters = rawSections.count > 1 || rawSections.first?.title != "开始"

        for section in rawSections {
            let chunks = splitLongParagraphsIfNeeded(
                title: section.title,
                paragraphs: section.paragraphs,
                useSectionNumbering: !hasExplicitChapters
            )
            for chunk in chunks {
                finalChapters.append(
                    Chapter(
                        index: finalChapters.count,
                        title: chunk.title,
                        body: chunk.body
                    )
                )
            }
        }

        let wordCount = finalChapters.reduce(0) { $0 + countReadableCharacters($1.body) }
        guard wordCount > 0 else {
            throw BookParseError.emptyContent
        }

        return ParsedBookResult(
            title: cleanBookTitle(title),
            author: detectedAuthor,
            format: .txt,
            chapters: finalChapters,
            totalWords: wordCount,
            coverImageData: nil,
            images: [:]
        )
    }

    private static func isChapterHeading(_ line: String) -> Bool {
        guard line.count >= 2 && line.count <= 48 else { return false }
        guard let regex = chapterRegex else { return false }
        let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.firstMatch(in: line, options: [], range: nsRange) != nil
    }

    private static func extractAuthor(from line: String) -> String? {
        let prefixes = ["作者：", "作者:", "著：", "著:"]
        for prefix in prefixes where line.hasPrefix(prefix) {
            let val = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            if !val.isEmpty && val.count <= 24 {
                return val
            }
        }
        return nil
    }

    private static func splitLongParagraphsIfNeeded(
        title: String,
        paragraphs: [String],
        useSectionNumbering: Bool
    ) -> [(title: String, body: String)] {
        let joinedLength = paragraphs.reduce(0) { $0 + $1.count + 1 }
        if joinedLength <= maxSingleSectionLength {
            return [(title: title, body: paragraphs.joined(separator: "\n"))]
        }

        var parts: [[String]] = []
        var bucket: [String] = []
        var bucketLen = 0

        for para in paragraphs {
            if bucketLen + para.count > maxSingleSectionLength && !bucket.isEmpty {
                parts.append(bucket)
                bucket = []
                bucketLen = 0
            }
            bucket.append(para)
            bucketLen += para.count + 1
        }
        if !bucket.isEmpty {
            parts.append(bucket)
        }

        return parts.enumerated().map { idx, list in
            let partTitle: String
            if useSectionNumbering {
                partTitle = "第 \(idx + 1) 节"
            } else {
                partTitle = parts.count > 1 ? "\(title) (\(idx + 1))" : title
            }
            return (title: partTitle, body: list.joined(separator: "\n"))
        }
    }

    // MARK: - EPUB Parser

    static func parseEPUB(data: Data, fallbackTitle: String) throws -> ParsedBookResult {
        let archive: SimpleZipArchive
        do {
            archive = try SimpleZipArchive(data: data)
        } catch {
            throw BookParseError.invalidEPUB(error.localizedDescription)
        }

        guard let containerData = try? archive.extract("META-INF/container.xml"),
              let containerXML = TextEncodingDetector.decode(containerData),
              let opfPath = firstRegexCapture(
                  in: containerXML,
                  pattern: #"full-path\s*=\s*["']([^"']+)["']"#
              ) else {
            throw BookParseError.invalidEPUB("缺少有效的 META-INF/container.xml")
        }

        guard let opfData = try? archive.extract(opfPath),
              let opfXML = TextEncodingDetector.decode(opfData) else {
            throw BookParseError.invalidEPUB("无法读取 OPF 清单：\(opfPath)")
        }

        let opfDir = (opfPath as NSString).deletingLastPathComponent

        let extractedTitle = firstRegexCapture(
            in: opfXML,
            pattern: #"<dc:title[^>]*>([\s\S]*?)</dc:title>"#
        ).map(decodeHTMLEntities)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let extractedAuthor = firstRegexCapture(
            in: opfXML,
            pattern: #"<dc:creator[^>]*>([\s\S]*?)</dc:creator>"#
        ).map(decodeHTMLEntities)?.trimmingCharacters(in: .whitespacesAndNewlines)

        // Parse manifest items
        var manifestHrefByID: [String: String] = [:]
        var manifestMediaByID: [String: String] = [:]
        var ncxPath: String?
        var navPath: String?
        var coverImagePath: String?

        // EPUB 2 cover meta id: <meta name="cover" content="cover-img-id"/>
        var metaCoverID: String?
        let metaTags = allRegexCaptures(in: opfXML, pattern: #"<meta\b([^>]*)/?>"#)
        for attrs in metaTags {
            if let name = attributeValue("name", in: attrs)?.lowercased(),
               name == "cover",
               let content = attributeValue("content", in: attrs), !content.isEmpty {
                metaCoverID = content
                break
            }
        }

        let itemTags = allRegexCaptures(in: opfXML, pattern: #"<item\b([^>]*)/?>"#)
        for attrs in itemTags {
            guard let id = attributeValue("id", in: attrs),
                  let href = attributeValue("href", in: attrs) else {
                continue
            }
            let mediaType = attributeValue("media-type", in: attrs) ?? ""
            let properties = attributeValue("properties", in: attrs) ?? ""
            let resolvedPath = resolveRelativePath(baseDir: opfDir, href: href)

            manifestHrefByID[id] = resolvedPath
            manifestMediaByID[id] = mediaType

            if mediaType.contains("dtbncx") || resolvedPath.lowercased().hasSuffix(".ncx") {
                ncxPath = resolvedPath
            }
            if properties.contains("nav") {
                navPath = resolvedPath
            }
            if properties.contains("cover-image") {
                coverImagePath = resolvedPath
            }
        }

        // Fallback cover resolution via EPUB 2 metaCoverID or image item containing "cover"
        if coverImagePath == nil, let cid = metaCoverID, let path = manifestHrefByID[cid] {
            let media = (manifestMediaByID[cid] ?? "").lowercased()
            if media.hasPrefix("image/") || isImagePath(path) {
                coverImagePath = path
            }
        }
        if coverImagePath == nil {
            for (id, path) in manifestHrefByID {
                let media = (manifestMediaByID[id] ?? "").lowercased()
                if (media.hasPrefix("image/") || isImagePath(path))
                    && (id.lowercased().contains("cover") || path.lowercased().contains("cover")) {
                    coverImagePath = path
                    break
                }
            }
        }

        var coverImageData: Data?
        if let cPath = coverImagePath {
            coverImageData = try? archive.extract(cPath)
        }

        // Parse TOC title mapping (normalized path -> title)
        var tocTitleByPath: [String: String] = [:]
        if let ncx = ncxPath,
           let ncxData = try? archive.extract(ncx),
           let ncxXML = TextEncodingDetector.decode(ncxData) {
            let ncxDir = (ncx as NSString).deletingLastPathComponent
            parseNCXTitles(ncxXML: ncxXML, baseDir: ncxDir, into: &tocTitleByPath)
        }
        if let nav = navPath,
           let navData = try? archive.extract(nav),
           let navHTML = TextEncodingDetector.decode(navData) {
            let navDir = (nav as NSString).deletingLastPathComponent
            parseNavTitles(navHTML: navHTML, baseDir: navDir, into: &tocTitleByPath)
        }

        // Parse spine reading order
        var spineIDs: [String] = []
        let itemRefTags = allRegexCaptures(in: opfXML, pattern: #"<itemref\b([^>]*)/?>"#)
        for attrs in itemRefTags {
            if let idref = attributeValue("idref", in: attrs) {
                spineIDs.append(idref)
            }
        }

        // Fallback if spine was empty
        if spineIDs.isEmpty {
            spineIDs = manifestHrefByID.keys.sorted()
        }

        var extractedImages: [String: Data] = [:]
        var imageKeyByArchivePath: [String: String] = [:]
        var chapters: [Chapter] = []

        for itemID in spineIDs {
            guard let path = manifestHrefByID[itemID] else { continue }
            let media = (manifestMediaByID[itemID] ?? "").lowercased()
            let lowerPath = path.lowercased()
            let isHTML = media.contains("html") || media.contains("xml")
                || lowerPath.hasSuffix(".xhtml") || lowerPath.hasSuffix(".html") || lowerPath.hasSuffix(".htm")
            guard isHTML else { continue }
            if path == navPath && spineIDs.count > 1 { continue }

            guard let htmlData = try? archive.extract(path),
                  let html = TextEncodingDetector.decode(htmlData) else {
                continue
            }

            let chapterDir = (path as NSString).deletingLastPathComponent
            let parsed = extractReadableFromHTML(
                html,
                chapterDir: chapterDir,
                archive: archive,
                images: &extractedImages,
                imageKeyByPath: &imageKeyByArchivePath
            )
            guard !parsed.paragraphs.isEmpty else { continue }

            let tocTitle = tocTitleByPath[SimpleZipArchive.normalizePath(path)]
            let rawChapterTitle = tocTitle ?? parsed.heading ?? "第 \(chapters.count + 1) 章"
            let cleanTitle = rawChapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)

            var bodyParagraphs = parsed.paragraphs
            // Remove duplicate leading heading paragraph if identical to chapter title
            if let first = bodyParagraphs.first, !first.hasPrefix("[[IMG:") {
                let strippedFirst = first.replacingOccurrences(of: "　", with: "").trimmingCharacters(in: .whitespaces)
                if strippedFirst == cleanTitle && bodyParagraphs.count > 1 {
                    bodyParagraphs.removeFirst()
                }
            }

            let chunks = splitLongParagraphsIfNeeded(
                title: cleanTitle.isEmpty ? "第 \(chapters.count + 1) 章" : cleanTitle,
                paragraphs: bodyParagraphs,
                useSectionNumbering: false
            )
            for chunk in chunks {
                chapters.append(
                    Chapter(
                        index: chapters.count,
                        title: chunk.title,
                        body: chunk.body
                    )
                )
            }
        }

        // If no explicit cover was declared in OPF, use the first extracted illustration as cover
        if coverImageData == nil, let firstImg = extractedImages.values.first {
            coverImageData = firstImg
        }

        guard !chapters.isEmpty else {
            throw BookParseError.invalidEPUB("未能提取到有效章节正文")
        }

        let totalWords = chapters.reduce(0) { $0 + countReadableCharacters($1.body) }
        let finalTitle = (extractedTitle?.isEmpty == false) ? extractedTitle! : cleanBookTitle(fallbackTitle)
        let finalAuthor = (extractedAuthor?.isEmpty == false) ? extractedAuthor! : "佚名"

        return ParsedBookResult(
            title: finalTitle,
            author: finalAuthor,
            format: .epub,
            chapters: chapters,
            totalWords: totalWords,
            coverImageData: coverImageData,
            images: extractedImages
        )
    }

    // MARK: - EPUB HTML & XML Helpers

    private static func resolveRelativePath(baseDir: String, href: String) -> String {
        let cleanHref = href.removingPercentEncoding ?? href
        if baseDir.isEmpty {
            return SimpleZipArchive.normalizePath(cleanHref)
        }
        return SimpleZipArchive.normalizePath("\(baseDir)/\(cleanHref)")
    }

    private static func parseNCXTitles(ncxXML: String, baseDir: String, into map: inout [String: String]) {
        let blocks = allRegexCaptures(in: ncxXML, pattern: #"<navPoint\b[^>]*>([\s\S]*?)</navPoint>"#)
        for block in blocks {
            guard let label = firstRegexCapture(in: block, pattern: #"<text[^>]*>([\s\S]*?)</text>"#),
                  let src = firstRegexCapture(in: block, pattern: #"<content\b[^>]*src\s*=\s*["']([^"']+)["']"#) else {
                continue
            }
            let path = resolveRelativePath(baseDir: baseDir, href: src)
            let title = decodeHTMLEntities(stripHTMLTags(label)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty && map[path] == nil {
                map[path] = title
            }
        }
    }

    private static func parseNavTitles(navHTML: String, baseDir: String, into map: inout [String: String]) {
        guard let regex = try? NSRegularExpression(
            pattern: #"<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)</a>"#,
            options: [.caseInsensitive]
        ) else { return }

        let nsRange = NSRange(navHTML.startIndex..<navHTML.endIndex, in: navHTML)
        for match in regex.matches(in: navHTML, options: [], range: nsRange) {
            guard match.numberOfRanges >= 3,
                  let r1 = Range(match.range(at: 1), in: navHTML),
                  let r2 = Range(match.range(at: 2), in: navHTML) else {
                continue
            }
            let href = String(navHTML[r1])
            let rawText = String(navHTML[r2])
            let path = resolveRelativePath(baseDir: baseDir, href: href)
            let title = decodeHTMLEntities(stripHTMLTags(rawText)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty && map[path] == nil {
                map[path] = title
            }
        }
    }

    private static func isImagePath(_ path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "webp", "gif", "bmp"].contains(ext)
    }

    private static func extractReadableFromHTML(
        _ html: String,
        chapterDir: String,
        archive: SimpleZipArchive,
        images: inout [String: Data],
        imageKeyByPath: inout [String: String]
    ) -> (heading: String?, paragraphs: [String]) {
        // Extract heading candidate from h1/h2/h3 or title before stripping
        var heading: String?
        for tag in ["h1", "h2", "h3", "title"] {
            if let captured = firstRegexCapture(
                in: html,
                pattern: "<\(tag)\\b[^>]*>([\\s\\S]*?)</\(tag)>",
                caseInsensitive: true
            ) {
                let cleaned = decodeHTMLEntities(stripHTMLTags(captured))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty && cleaned.count <= 60 {
                    heading = cleaned
                    break
                }
            }
        }

        // Remove head, style, script blocks
        var working = html
        let removePatterns = [
            #"<head\b[^>]*>[\s\S]*?</head>"#,
            #"<style\b[^>]*>[\s\S]*?</style>"#,
            #"<script\b[^>]*>[\s\S]*?</script>"#
        ]
        for pattern in removePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(working.startIndex..<working.endIndex, in: working)
                working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: "")
            }
        }

        // Replace <img> and SVG <image> tags with [[IMG:key]] markers and extract their binary data
        if let imgRegex = try? NSRegularExpression(
            pattern: #"<(?:img|image)\b([^>]*)/?>"#,
            options: [.caseInsensitive]
        ) {
            let matches = imgRegex.matches(
                in: working,
                options: [],
                range: NSRange(working.startIndex..<working.endIndex, in: working)
            )
            for match in matches.reversed() {
                guard match.numberOfRanges >= 2,
                      let fullRange = Range(match.range(at: 0), in: working),
                      let attrRange = Range(match.range(at: 1), in: working) else {
                    continue
                }
                let attrs = String(working[attrRange])
                let rawHref = attributeValue("src", in: attrs)
                    ?? attributeValue("xlink:href", in: attrs)
                    ?? attributeValue("href", in: attrs)

                guard let href = rawHref, !href.isEmpty else {
                    working.replaceSubrange(fullRange, with: "")
                    continue
                }

                let resolved = resolveRelativePath(baseDir: chapterDir, href: decodeHTMLEntities(href))
                if let existingKey = imageKeyByPath[resolved] {
                    working.replaceSubrange(fullRange, with: "\n[[IMG:\(existingKey)]]\n")
                } else if let imgData = try? archive.extract(resolved), !imgData.isEmpty {
                    let ext = (resolved as NSString).pathExtension.lowercased()
                    let safeExt = ext.isEmpty ? "img" : ext
                    let key = "img_\(images.count).\(safeExt)"
                    images[key] = imgData
                    imageKeyByPath[resolved] = key
                    working.replaceSubrange(fullRange, with: "\n[[IMG:\(key)]]\n")
                } else {
                    working.replaceSubrange(fullRange, with: "")
                }
            }
        }

        // Replace block closing/break tags with newline
        if let blockRegex = try? NSRegularExpression(
            pattern: #"(?:<br\s*/?>|</p>|</div>|</li>|</h[1-6]>|</blockquote>|</tr>)"#,
            options: [.caseInsensitive]
        ) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            working = blockRegex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: "\n")
        }

        let plain = decodeHTMLEntities(stripHTMLTags(working))
        let lines = plain.components(separatedBy: "\n")
        var paragraphs: [String] = []
        for raw in lines {
            let trimmed = raw
                .replacingOccurrences(of: "\u{3000}", with: " ")
                .replacingOccurrences(of: "\u{00A0}", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("[[IMG:") && trimmed.hasSuffix("]]") {
                paragraphs.append(trimmed)
            } else {
                paragraphs.append("　　" + trimmed)
            }
        }

        return (heading: heading, paragraphs: paragraphs)
    }

    private static func stripHTMLTags(_ input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"<[^>]+>"#, options: []) else {
            return input
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: "")
    }

    private static func decodeHTMLEntities(_ input: String) -> String {
        var result = input
        let namedEntities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&#160;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&#39;", "'"),
            ("&ldquo;", "“"),
            ("&rdquo;", "”"),
            ("&lsquo;", "‘"),
            ("&rsquo;", "’"),
            ("&mdash;", "——"),
            ("&ndash;", "–"),
            ("&hellip;", "……"),
            ("&middot;", "·"),
            ("&copy;", "©")
        ]
        for (entity, char) in namedEntities {
            result = result.replacingOccurrences(of: entity, with: char, options: .caseInsensitive)
        }

        // Numeric entities &#1234; and &#x1A2F;
        if let numRegex = try? NSRegularExpression(pattern: #"&#(x?[0-9A-Fa-f]+);"#, options: []) {
            let matches = numRegex.matches(
                in: result,
                options: [],
                range: NSRange(result.startIndex..<result.endIndex, in: result)
            )
            for match in matches.reversed() {
                guard match.numberOfRanges >= 2,
                      let fullRange = Range(match.range(at: 0), in: result),
                      let codeRange = Range(match.range(at: 1), in: result) else {
                    continue
                }
                let codeStr = String(result[codeRange])
                let codePoint: UInt32?
                if codeStr.lowercased().hasPrefix("x") {
                    codePoint = UInt32(codeStr.dropFirst(), radix: 16)
                } else {
                    codePoint = UInt32(codeStr, radix: 10)
                }
                if let cp = codePoint, let scalar = UnicodeScalar(cp) {
                    result.replaceSubrange(fullRange, with: String(Character(scalar)))
                }
            }
        }

        return result
    }

    private static func attributeValue(_ name: String, in attributesString: String) -> String? {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*[\"']([^\"']*)[\"']"
        return firstRegexCapture(in: attributesString, pattern: pattern, caseInsensitive: true)
    }

    private static func firstRegexCapture(
        in text: String,
        pattern: String,
        caseInsensitive: Bool = false
    ) -> String? {
        var opts: NSRegularExpression.Options = []
        if caseInsensitive { opts.insert(.caseInsensitive) }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 2,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }

    private static func allRegexCaptures(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges >= 2,
                  let r = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[r])
        }
    }

    private static func cleanBookTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("《") && s.hasSuffix("》") && s.count > 2 {
            s = String(s.dropFirst().dropLast())
        }
        return s.isEmpty ? "未命名书籍" : s
    }

    private static func countReadableCharacters(_ text: String) -> Int {
        text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count
    }
}
