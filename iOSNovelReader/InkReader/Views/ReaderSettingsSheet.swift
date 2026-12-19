import SwiftUI

struct ReaderSettingsSheet: View {
    @EnvironmentObject private var settings: ReaderSettingsStore
    @ObservedObject var speechManager: SpeechManager
    let onToggleSpeech: () -> Void

    @Environment(\.dismiss) private var dismiss

    private struct SpeechPreset: Identifiable {
        let label: String
        let rate: Float
        var id: String { label }
    }

    private let speechPresets: [SpeechPreset] = [
        SpeechPreset(label: "慢速", rate: 0.42),
        SpeechPreset(label: "标准", rate: 0.50),
        SpeechPreset(label: "较快", rate: 0.56),
        SpeechPreset(label: "快速", rate: 0.62)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("翻页与主题") {
                    Picker("阅读模式", selection: $settings.readingMode) {
                        ForEach(ReadingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(ReaderTheme.allCases) { item in
                                Button {
                                    settings.theme = item
                                } label: {
                                    VStack(spacing: 6) {
                                        Circle()
                                            .fill(item.backgroundColor)
                                            .frame(width: 38, height: 38)
                                            .overlay(
                                                Circle()
                                                    .stroke(
                                                        settings.theme == item ? Color.accentColor : Color.gray.opacity(0.35),
                                                        lineWidth: settings.theme == item ? 2.5 : 1
                                                    )
                                            )
                                            .overlay(
                                                Text("文")
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(item.textColor)
                                            )
                                        Text(item.displayName)
                                            .font(.system(size: 12))
                                            .foregroundColor(settings.theme == item ? .accentColor : .primary)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("字体与排版") {
                    Picker("字体风格", selection: $settings.fontFamily) {
                        ForEach(ReaderFontFamily.allCases) { font in
                            Text(font.displayName).tag(font)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text("字号")
                        Spacer()
                        Button {
                            settings.fontSize = max(14, settings.fontSize - 1)
                        } label: {
                            Text("A-")
                                .font(.system(size: 15, weight: .medium))
                                .frame(width: 44, height: 32)
                                .background(Color.secondary.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)

                        Text("\(Int(settings.fontSize)) pt")
                            .font(.system(size: 15, design: .monospaced))
                            .frame(width: 58, alignment: .center)

                        Button {
                            settings.fontSize = min(30, settings.fontSize + 1)
                        } label: {
                            Text("A+")
                                .font(.system(size: 15, weight: .medium))
                                .frame(width: 44, height: 32)
                                .background(Color.secondary.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("行间距")
                            Spacer()
                            Text("\(Int(settings.lineSpacing))")
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.lineSpacing, in: 4...20, step: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("左右页边距")
                            Spacer()
                            Text("\(Int(settings.horizontalPadding))")
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.horizontalPadding, in: 14...32, step: 2)
                    }
                }

                Section("屏幕与护眼") {
                    Toggle("阅读时保持屏幕常亮", isOn: $settings.keepScreenAwake)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("夜间额外暗度遮罩")
                            Spacer()
                            Text("\(Int(round(settings.extraDimming * 100)))%")
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.extraDimming, in: 0.0...0.6, step: 0.05)
                    }
                }

                Section("语音听书 (TTS)") {
                    HStack {
                        Text("语速")
                        Spacer()
                        ForEach(speechPresets) { preset in
                            let isSelected = abs(settings.speechRate - preset.rate) < 0.025
                            Button {
                                settings.speechRate = preset.rate
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                                    .foregroundColor(isSelected ? .accentColor : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        onToggleSpeech()
                    } label: {
                        HStack {
                            Image(systemName: speechManager.isSpeaking ? "stop.circle.fill" : "headphones")
                            Text(speechManager.isSpeaking ? "停止语音朗读" : "朗读当前章节（自动连读下一章）")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("阅读设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
        .liquidSheetBackground()
    }
}
