import Foundation

enum BookFormat: String, Codable {
    case txt
    case epub

    var badgeText: String {
        rawValue.uppercased()
    }
}

struct Bookmark: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var chapterIndex: Int
    var chapterTitle: String
    var charOffset: Int
    var excerpt: String
    var createdAt: Date = Date()
}

struct Book: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var author: String
    var format: BookFormat
    var addedAt: Date = Date()
    var lastReadAt: Date?
    var currentChapterIndex: Int = 0
    var currentChapterTitle: String = ""
    var currentCharOffset: Int = 0
    var totalChapters: Int
    var totalWords: Int
    var coverSeed: Int
    var coverImageName: String? = nil
    var bookmarks: [Bookmark] = []

    var progressRatio: Double {
        guard totalChapters > 0 else { return 0 }
        let clamped = min(max(currentChapterIndex, 0), totalChapters - 1)
        if totalChapters == 1 {
            return lastReadAt == nil ? 0 : 1.0
        }
        return Double(clamped) / Double(max(totalChapters - 1, 1))
    }

    var progressPercentText: String {
        if lastReadAt == nil && currentChapterIndex == 0 && currentCharOffset == 0 {
            return "未读"
        }
        let pct = Int(round(progressRatio * 100))
        return "\(min(max(pct, 1), 100))%"
    }

    var formattedWordCount: String {
        if totalWords >= 10_000 {
            return String(format: "%.1f 万字", Double(totalWords) / 10_000.0)
        }
        return "\(totalWords) 字"
    }
}

struct Chapter: Identifiable, Codable, Equatable {
    var id: Int { index }
    var index: Int
    var title: String
    var body: String
}

struct BookContent: Codable {
    var bookID: UUID
    var chapters: [Chapter]
}
