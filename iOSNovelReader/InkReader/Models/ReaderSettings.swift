import SwiftUI
import UIKit
import AVFoundation

enum ReaderTheme: String, CaseIterable, Identifiable, Codable {
    case paperWhite
    case sepia
    case eyeGreen
    case duskGray
    case oledBlack

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .paperWhite: return "纸白"
        case .sepia: return "羊皮纸"
        case .eyeGreen: return "豆沙绿"
        case .duskGray: return "静谧灰"
        case .oledBlack: return "纯黑"
        }
    }

    var uiBackgroundColor: UIColor {
        switch self {
        case .paperWhite: return UIColor(red: 0.98, green: 0.976, blue: 0.965, alpha: 1.0)
        case .sepia: return UIColor(red: 0.957, green: 0.925, blue: 0.847, alpha: 1.0)
        case .eyeGreen: return UIColor(red: 0.863, green: 0.918, blue: 0.851, alpha: 1.0)
        case .duskGray: return UIColor(red: 0.169, green: 0.176, blue: 0.192, alpha: 1.0)
        case .oledBlack: return UIColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        }
    }

    var uiTextColor: UIColor {
        switch self {
        case .paperWhite: return UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 1.0)
        case .sepia: return UIColor(red: 0.23, green: 0.18, blue: 0.15, alpha: 1.0)
        case .eyeGreen: return UIColor(red: 0.13, green: 0.20, blue: 0.14, alpha: 1.0)
        case .duskGray: return UIColor(red: 0.84, green: 0.85, blue: 0.87, alpha: 1.0)
        case .oledBlack: return UIColor(red: 0.66, green: 0.66, blue: 0.68, alpha: 1.0)
        }
    }

    var backgroundColor: Color { Color(uiColor: uiBackgroundColor) }
    var textColor: Color { Color(uiColor: uiTextColor) }
    var secondaryTextColor: Color { Color(uiColor: uiTextColor).opacity(0.55) }

    var toolbarBackground: Color {
        switch self {
        case .paperWhite: return Color(red: 0.95, green: 0.95, blue: 0.94)
        case .sepia: return Color(red: 0.92, green: 0.88, blue: 0.79)
        case .eyeGreen: return Color(red: 0.81, green: 0.88, blue: 0.80)
        case .duskGray: return Color(red: 0.13, green: 0.14, blue: 0.16)
        case .oledBlack: return Color(red: 0.08, green: 0.08, blue: 0.09)
        }
    }

    var isDark: Bool {
        switch self {
        case .duskGray, .oledBlack: return true
        default: return false
        }
    }
}

enum ReaderFontFamily: String, CaseIterable, Identifiable, Codable {
    case systemSans
    case serifSong
    case kaiti

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .systemSans: return "系统黑体"
        case .serifSong: return "书宋衬线"
        case .kaiti: return "雅致楷体"
        }
    }

    func uiFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        switch self {
        case .systemSans:
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .serifSong:
            let candidates = ["STSongti-SC-Regular", "Songti SC", "HiraMinProN-W3", "Georgia"]
            for name in candidates {
                if let font = UIFont(name: name, size: size) {
                    return font
                }
            }
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .kaiti:
            let candidates = ["STKaitiSC-Regular", "Kaiti SC", "DFKaiShu-SB-Estd-BF"]
            for name in candidates {
                if let font = UIFont(name: name, size: size) {
                    return font
                }
            }
            return UIFont.systemFont(ofSize: size, weight: weight)
        }
    }
}

enum ReadingMode: String, CaseIterable, Identifiable, Codable {
    case curl
    case slide
    case fade
    case scroll

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .curl: return "仿真翻页"
        case .slide: return "左右滑动"
        case .fade: return "简约切换"
        case .scroll: return "上下滚动"
        }
    }

    var isPaged: Bool {
        self != .scroll
    }
}

final class ReaderSettingsStore: ObservableObject {
    private enum Keys {
        static let theme = "reader.theme"
        static let fontFamily = "reader.fontFamily"
        static let fontSize = "reader.fontSize"
        static let lineSpacing = "reader.lineSpacing"
        static let horizontalPadding = "reader.horizontalPadding"
        static let readingMode = "reader.readingMode"
        static let keepScreenAwake = "reader.keepScreenAwake"
        static let extraDimming = "reader.extraDimming"
        static let speechRate = "reader.speechRate"
        static let bookshelfGridMode = "reader.bookshelfGridMode"
    }

    @Published var theme: ReaderTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: Keys.theme) }
    }

    @Published var fontFamily: ReaderFontFamily {
        didSet { UserDefaults.standard.set(fontFamily.rawValue, forKey: Keys.fontFamily) }
    }

    @Published var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: Keys.fontSize) }
    }

    @Published var lineSpacing: Double {
        didSet { UserDefaults.standard.set(lineSpacing, forKey: Keys.lineSpacing) }
    }

    @Published var horizontalPadding: Double {
        didSet { UserDefaults.standard.set(horizontalPadding, forKey: Keys.horizontalPadding) }
    }

    @Published var readingMode: ReadingMode {
        didSet { UserDefaults.standard.set(readingMode.rawValue, forKey: Keys.readingMode) }
    }

    @Published var keepScreenAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepScreenAwake, forKey: Keys.keepScreenAwake)
            UIApplication.shared.isIdleTimerDisabled = keepScreenAwake
        }
    }

    @Published var extraDimming: Double {
        didSet { UserDefaults.standard.set(extraDimming, forKey: Keys.extraDimming) }
    }

    @Published var speechRate: Float {
        didSet { UserDefaults.standard.set(speechRate, forKey: Keys.speechRate) }
    }

    @Published var bookshelfGridMode: Bool {
        didSet { UserDefaults.standard.set(bookshelfGridMode, forKey: Keys.bookshelfGridMode) }
    }

    init() {
        let defaults = UserDefaults.standard

        if let raw = defaults.string(forKey: Keys.theme), let val = ReaderTheme(rawValue: raw) {
            self.theme = val
        } else {
            self.theme = .sepia
        }

        if let raw = defaults.string(forKey: Keys.fontFamily), let val = ReaderFontFamily(rawValue: raw) {
            self.fontFamily = val
        } else {
            self.fontFamily = .systemSans
        }

        let savedFontSize = defaults.double(forKey: Keys.fontSize)
        self.fontSize = savedFontSize > 0 ? min(max(savedFontSize, 14), 30) : 19.0

        let savedLineSpacing = defaults.double(forKey: Keys.lineSpacing)
        self.lineSpacing = savedLineSpacing > 0 ? min(max(savedLineSpacing, 4), 20) : 9.0

        let savedPadding = defaults.double(forKey: Keys.horizontalPadding)
        self.horizontalPadding = savedPadding > 0 ? min(max(savedPadding, 14), 32) : 20.0

        if let raw = defaults.string(forKey: Keys.readingMode) {
            if let val = ReadingMode(rawValue: raw) {
                self.readingMode = val
            } else if raw == "paged" {
                self.readingMode = .curl
            } else {
                self.readingMode = .curl
            }
        } else {
            self.readingMode = .curl
        }

        self.keepScreenAwake = defaults.bool(forKey: Keys.keepScreenAwake)
        self.extraDimming = min(max(defaults.double(forKey: Keys.extraDimming), 0.0), 0.6)

        if defaults.object(forKey: Keys.speechRate) != nil {
            let rate = defaults.float(forKey: Keys.speechRate)
            self.speechRate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        } else {
            self.speechRate = AVSpeechUtteranceDefaultSpeechRate
        }

        if defaults.object(forKey: Keys.bookshelfGridMode) != nil {
            self.bookshelfGridMode = defaults.bool(forKey: Keys.bookshelfGridMode)
        } else {
            self.bookshelfGridMode = true
        }
    }
}
