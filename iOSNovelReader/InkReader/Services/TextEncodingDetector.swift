import Foundation
import CoreFoundation

enum TextEncodingDetector {
    static let gb18030Encoding: String.Encoding = {
        let cfEnc = CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEnc))
    }()

    static let big5Encoding: String.Encoding = {
        let cfEnc = CFStringEncoding(CFStringEncodings.big5.rawValue)
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEnc))
    }()

    static func decode(_ data: Data) -> String? {
        guard !data.isEmpty else { return "" }

        // 1. Check explicit BOM headers
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            let body = data.dropFirst(3)
            if let str = String(data: body, encoding: .utf8) {
                return normalizeLineEndings(str)
            }
        }
        if data.starts(with: [0xFF, 0xFE]) {
            if let str = String(data: data, encoding: .utf16LittleEndian) {
                return normalizeLineEndings(str.replacingOccurrences(of: "\u{FEFF}", with: ""))
            }
        }
        if data.starts(with: [0xFE, 0xFF]) {
            if let str = String(data: data, encoding: .utf16BigEndian) {
                return normalizeLineEndings(str.replacingOccurrences(of: "\u{FEFF}", with: ""))
            }
        }

        // 2. Strict UTF-8 first
        if let utf8Str = String(data: data, encoding: .utf8) {
            return normalizeLineEndings(utf8Str)
        }

        // 3. GB18030 (superset of GBK and GB2312, covers almost all Chinese TXT novels)
        if let gbStr = String(data: data, encoding: gb18030Encoding) {
            return normalizeLineEndings(gbStr)
        }

        // 4. Traditional Chinese Big5
        if let big5Str = String(data: data, encoding: big5Encoding) {
            return normalizeLineEndings(big5Str)
        }

        // 5. Fallbacks
        let fallbacks: [String.Encoding] = [.utf16, .unicode, .isoLatin1]
        for enc in fallbacks {
            if let str = String(data: data, encoding: enc) {
                return normalizeLineEndings(str)
            }
        }

        return nil
    }

    private static func normalizeLineEndings(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }
}
