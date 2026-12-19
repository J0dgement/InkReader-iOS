import Foundation
import Compression

enum SimpleZipError: LocalizedError {
    case invalidArchive
    case unsupportedCompression(UInt16)
    case decompressionFailed
    case entryNotFound(String)

    var errorDescription: String? {
        switch self {
        case .invalidArchive:
            return "EPUB/ZIP 文件结构无效或已损坏"
        case .unsupportedCompression(let method):
            return "不支持的压缩算法（Method \(method)）"
        case .decompressionFailed:
            return "解压章节内容失败"
        case .entryNotFound(let path):
            return "未找到归档内文件：\(path)"
        }
    }
}

struct SimpleZipArchive {
    struct Entry {
        let path: String
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let data: Data
    private(set) var entries: [String: Entry] = [:]
    private var lowercasedIndex: [String: String] = [:]

    init(data: Data) throws {
        self.data = data
        try parseCentralDirectory()
    }

    func contains(_ path: String) -> Bool {
        resolveKey(for: path) != nil
    }

    func extract(_ path: String) throws -> Data {
        guard let key = resolveKey(for: path), let entry = entries[key] else {
            throw SimpleZipError.entryNotFound(path)
        }

        let lhOffset = entry.localHeaderOffset
        guard lhOffset >= 0, lhOffset + 30 <= data.count else {
            throw SimpleZipError.invalidArchive
        }

        let signature = readUInt32LE(at: lhOffset)
        guard signature == 0x04034B50 else {
            throw SimpleZipError.invalidArchive
        }

        let fileNameLen = Int(readUInt16LE(at: lhOffset + 26))
        let extraLen = Int(readUInt16LE(at: lhOffset + 28))
        let payloadStart = lhOffset + 30 + fileNameLen + extraLen
        let payloadEnd = payloadStart + entry.compressedSize

        guard payloadStart >= 0, payloadEnd <= data.count else {
            throw SimpleZipError.invalidArchive
        }

        if entry.uncompressedSize == 0 || entry.compressedSize == 0 {
            return Data()
        }

        let slice = data.subdata(in: payloadStart..<payloadEnd)

        switch entry.compressionMethod {
        case 0: // Stored
            return slice
        case 8: // Deflate (raw RFC 1951)
            return try inflateRawDeflate(slice, expectedSize: entry.uncompressedSize)
        default:
            throw SimpleZipError.unsupportedCompression(entry.compressionMethod)
        }
    }

    private func resolveKey(for rawPath: String) -> String? {
        let normalized = Self.normalizePath(rawPath)
        if entries[normalized] != nil {
            return normalized
        }
        if let decoded = normalized.removingPercentEncoding, entries[decoded] != nil {
            return decoded
        }
        if let mapped = lowercasedIndex[normalized.lowercased()] {
            return mapped
        }
        if let decoded = normalized.removingPercentEncoding,
           let mapped = lowercasedIndex[decoded.lowercased()] {
            return mapped
        }
        return nil
    }

    static func normalizePath(_ path: String) -> String {
        var cleaned = path.replacingOccurrences(of: "\\", with: "/")
        if let hashIdx = cleaned.firstIndex(of: "#") {
            cleaned = String(cleaned[..<hashIdx])
        }
        var parts: [String] = []
        for component in cleaned.split(separator: "/") {
            if component == "." || component.isEmpty {
                continue
            } else if component == ".." {
                if !parts.isEmpty { parts.removeLast() }
            } else {
                parts.append(String(component))
            }
        }
        return parts.joined(separator: "/")
    }

    private mutating func parseCentralDirectory() throws {
        guard data.count >= 22 else {
            throw SimpleZipError.invalidArchive
        }

        // Locate End of Central Directory (EOCD) signature 0x06054b50 scanning backwards
        let minOffset = max(0, data.count - 65_557)
        var eocdOffset: Int?
        var cursor = data.count - 22
        while cursor >= minOffset {
            if readUInt32LE(at: cursor) == 0x06054B50 {
                eocdOffset = cursor
                break
            }
            cursor -= 1
        }

        guard let eocd = eocdOffset else {
            throw SimpleZipError.invalidArchive
        }

        let totalEntries = Int(readUInt16LE(at: eocd + 10))
        let cdOffset = Int(readUInt32LE(at: eocd + 16))

        guard cdOffset >= 0, cdOffset <= data.count else {
            throw SimpleZipError.invalidArchive
        }

        var pos = cdOffset
        for _ in 0..<totalEntries {
            guard pos + 46 <= data.count else { break }
            let sig = readUInt32LE(at: pos)
            guard sig == 0x02014B50 else { break }

            let method = readUInt16LE(at: pos + 10)
            let compSize = Int(readUInt32LE(at: pos + 20))
            let uncompSize = Int(readUInt32LE(at: pos + 24))
            let nameLen = Int(readUInt16LE(at: pos + 28))
            let extraLen = Int(readUInt16LE(at: pos + 30))
            let commentLen = Int(readUInt16LE(at: pos + 32))
            let lhOffset = Int(readUInt32LE(at: pos + 42))

            let nameStart = pos + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= data.count else { break }

            let nameData = data.subdata(in: nameStart..<nameEnd)
            if let rawName = String(data: nameData, encoding: .utf8) ?? TextEncodingDetector.decode(nameData) {
                if !rawName.hasSuffix("/") {
                    let norm = Self.normalizePath(rawName)
                    let entry = Entry(
                        path: norm,
                        compressionMethod: method,
                        compressedSize: compSize,
                        uncompressedSize: uncompSize,
                        localHeaderOffset: lhOffset
                    )
                    entries[norm] = entry
                    lowercasedIndex[norm.lowercased()] = norm
                }
            }

            pos = nameEnd + extraLen + commentLen
        }

        if entries.isEmpty {
            throw SimpleZipError.invalidArchive
        }
    }

    private func inflateRawDeflate(_ compressed: Data, expectedSize: Int) throws -> Data {
        let capacity = max(expectedSize + 128, compressed.count * 4, 1024)
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { destination.deallocate() }

        let decodedBytes: Int = compressed.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return 0
            }
            return compression_decode_buffer(
                destination,
                capacity,
                baseAddress,
                compressed.count,
                nil,
                COMPRESSION_ZLIB
            )
        }

        if decodedBytes > 0 {
            return Data(bytes: destination, count: decodedBytes)
        }

        // Retry once with a larger buffer if uncompressedSize in header was underestimated
        let largeCapacity = max(capacity * 4, 65_536)
        let largeDestination = UnsafeMutablePointer<UInt8>.allocate(capacity: largeCapacity)
        defer { largeDestination.deallocate() }

        let retryBytes: Int = compressed.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return 0
            }
            return compression_decode_buffer(
                largeDestination,
                largeCapacity,
                baseAddress,
                compressed.count,
                nil,
                COMPRESSION_ZLIB
            )
        }

        guard retryBytes > 0 else {
            throw SimpleZipError.decompressionFailed
        }
        return Data(bytes: largeDestination, count: retryBytes)
    }

    private func readUInt16LE(at offset: Int) -> UInt16 {
        let b0 = UInt16(data[offset])
        let b1 = UInt16(data[offset + 1])
        return b0 | (b1 << 8)
    }

    private func readUInt32LE(at offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1])
        let b2 = UInt32(data[offset + 2])
        let b3 = UInt32(data[offset + 3])
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
}
