import SwiftUI
import UIKit
import CoreText

// MARK: - CoreText Exact Page Renderer

final class CTPageDrawingView: UIView {
    var attributedText: NSAttributedString? {
        didSet {
            setNeedsDisplay()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    override func draw(_ rect: CGRect) {
        guard let attr = attributedText,
              attr.length > 0,
              let ctx = UIGraphicsGetCurrentContext() else {
            return
        }

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1.0, y: -1.0)

        let path = CGPath(rect: bounds, transform: nil)
        let framesetter = CTFramesetterCreateWithAttributedString(attr as CFAttributedString)
        let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, attr.length), path, nil)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }
}

struct CoreTextPageView: UIViewRepresentable {
    let attributedText: NSAttributedString

    func makeUIView(context: Context) -> CTPageDrawingView {
        let view = CTPageDrawingView()
        view.attributedText = attributedText
        return view
    }

    func updateUIView(_ uiView: CTPageDrawingView, context: Context) {
        uiView.attributedText = attributedText
    }
}

// MARK: - Reader Main View

struct ReaderView: View {
    private enum ActiveSheet: Identifiable {
        case chapters
        case settings
        var id: Int { hashValue }
    }

    let bookID: UUID

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var bookStore: BookStore
    @EnvironmentObject private var settings: ReaderSettingsStore
    @StateObject private var speechManager = SpeechManager()

    @State private var chapters: [Chapter] = []
    @State private var isLoading: Bool = true
    @State private var currentChapterIndex: Int = 0
    @State private var currentCharOffset: Int = 0
    @State private var pages: [ReaderPage] = []
    @State private var currentPageIndex: Int = 0
    @State private var canvasSize: CGSize = .zero

    @State private var showControls: Bool = false
    @State private var activeSheet: ActiveSheet?
    @State private var clockString: String = Self.formatClock(Date())
    @State private var lastLightTheme: ReaderTheme = .sepia

    private let clockTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var currentBook: Book? {
        bookStore.book(withID: bookID)
    }

    private var currentChapter: Chapter? {
        guard currentChapterIndex >= 0 && currentChapterIndex < chapters.count else { return nil }
        return chapters[currentChapterIndex]
    }

    private var hasBookmarkOnCurrentPosition: Bool {
        guard let book = currentBook else { return false }
        return book.bookmarks.contains {
            $0.chapterIndex == currentChapterIndex && abs($0.charOffset - currentCharOffset) < 80
        }
    }

    var body: some View {
        ZStack {
            settings.theme.backgroundColor
                .ignoresSafeArea()

            if isLoading {
                ProgressView("正在打开书籍...")
                    .tint(settings.theme.textColor)
            } else if chapters.isEmpty {
                VStack(spacing: 16) {
                    Text("未能加载书籍内容")
                        .foregroundColor(settings.theme.textColor)
                    Button("返回书架") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                readerCanvas
            }

            // Control bars (scale from 0.96 + opacity, never scale(0); critically damped spring)
            if showControls {
                controlsOverlay
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.96))
                    )
            } else if speechManager.isSpeaking {
                miniSpeechPill
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .bottom).combined(with: .opacity)
                    )
            }

            // Extra software night dimming overlay
            if settings.extraDimming > 0.01 {
                Color.black
                    .opacity(settings.extraDimming)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .statusBarHidden(!showControls)
        .preferredColorScheme(settings.theme.isDark ? .dark : .light)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = settings.keepScreenAwake
            if !settings.theme.isDark {
                lastLightTheme = settings.theme
            }
            setupSpeechCallback()
            loadBookContent()
        }
        .onDisappear {
            saveReadingProgress()
            speechManager.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onReceive(clockTimer) { now in
            clockString = Self.formatClock(now)
        }
        .onChange(of: settings.fontSize) { _ in repaginateKeepingOffset() }
        .onChange(of: settings.lineSpacing) { _ in repaginateKeepingOffset() }
        .onChange(of: settings.fontFamily) { _ in repaginateKeepingOffset() }
        .onChange(of: settings.horizontalPadding) { _ in repaginateKeepingOffset() }
        .onChange(of: settings.readingMode) { _ in repaginateKeepingOffset() }
        .onChange(of: settings.theme) { newTheme in
            if !newTheme.isDark { lastLightTheme = newTheme }
            repaginateKeepingOffset()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .chapters:
                ChapterListSheet(
                    book: currentBook,
                    chapters: chapters,
                    currentChapterIndex: currentChapterIndex,
                    onSelectChapter: { targetIdx in
                        activeSheet = nil
                        jumpToChapter(targetIdx, charOffset: 0)
                    },
                    onSelectBookmark: { bookmark in
                        activeSheet = nil
                        jumpToChapter(bookmark.chapterIndex, charOffset: bookmark.charOffset)
                    },
                    onDeleteBookmark: { bookmark in
                        bookStore.removeBookmark(bookID: bookID, bookmarkID: bookmark.id)
                    }
                )
            case .settings:
                ReaderSettingsSheet(
                    speechManager: speechManager,
                    onToggleSpeech: { toggleSpeechPlayback() }
                )
                .environmentObject(settings)
                .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Main Reading Area

    private var readerCanvas: some View {
        Group {
            if settings.readingMode == .curl || settings.readingMode == .slide {
                GeometryReader { geo in
                    let bodyWidth = max(geo.size.width - CGFloat(settings.horizontalPadding) * 2, 40)
                    let bodyHeight = max(geo.size.height - 60, 40)
                    let bodySize = CGSize(width: bodyWidth, height: bodyHeight)

                    PageTurnContainerView(
                        transitionStyle: settings.readingMode == .curl ? .pageCurl : .scroll,
                        chapters: chapters,
                        currentChapterIndex: currentChapterIndex,
                        currentPageIndex: currentPageIndex,
                        bodyCanvasSize: bodySize,
                        imagesFolderURL: bookStore.imagesFolderURL(for: bookID),
                        theme: settings.theme,
                        fontFamily: settings.fontFamily,
                        fontSize: CGFloat(settings.fontSize),
                        lineSpacing: CGFloat(settings.lineSpacing),
                        horizontalPadding: CGFloat(settings.horizontalPadding),
                        clockString: clockString,
                        onPageChanged: { chIdx, pIdx, _, offset in
                            currentChapterIndex = chIdx
                            currentPageIndex = pIdx
                            currentCharOffset = offset
                            repaginateKeepingOffset()
                            saveReadingProgress()
                        },
                        onCenterTap: {
                            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : AppleMotion.standard) {
                                showControls.toggle()
                            }
                        }
                    )
                    .id(settings.readingMode)
                    .onAppear {
                        updateCanvasSize(bodySize)
                    }
                    .onChange(of: geo.size) { newGeoSize in
                        let updated = CGSize(
                            width: max(newGeoSize.width - CGFloat(settings.horizontalPadding) * 2, 40),
                            height: max(newGeoSize.height - 60, 40)
                        )
                        updateCanvasSize(updated)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    // Top subtle chapter header
                    HStack {
                        Text(currentChapter?.title ?? "")
                            .font(.system(size: 12))
                            .foregroundColor(settings.theme.secondaryTextColor)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, settings.horizontalPadding)
                    .frame(height: 28)

                    // Central reading body (Fade paged or Vertical scroll)
                    GeometryReader { geo in
                        Group {
                            if settings.readingMode == .fade {
                                fadePagedBodyView(in: geo.size)
                            } else {
                                scrollBodyView
                            }
                        }
                        .onAppear {
                            updateCanvasSize(geo.size)
                        }
                        .onChange(of: geo.size) { newSize in
                            updateCanvasSize(newSize)
                        }
                    }
                    .padding(.horizontal, settings.horizontalPadding)

                    // Bottom subtle status footer
                    HStack {
                        Text(clockString)
                        Spacer()
                        if settings.readingMode.isPaged && !pages.isEmpty {
                            Text("第 \(currentPageIndex + 1) / \(pages.count) 页")
                        } else {
                            Text("第 \(currentChapterIndex + 1) / \(chapters.count) 章")
                        }
                        Spacer()
                        Text(overallProgressPercentText)
                    }
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundColor(settings.theme.secondaryTextColor)
                    .padding(.horizontal, settings.horizontalPadding)
                    .frame(height: 28)
                }
            }
        }
    }

    private func fadePagedBodyView(in size: CGSize) -> some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())

            if currentPageIndex >= 0 && currentPageIndex < pages.count {
                let page = pages[currentPageIndex]
                Group {
                    switch page.content {
                    case .text(let attr):
                        CoreTextPageView(attributedText: attr)
                            .frame(width: size.width, height: size.height)
                            .allowsHitTesting(false)
                    case .image(let imgName, let caption):
                        let imgURL = bookStore.imageFileURL(for: bookID, imageName: imgName)
                        VStack(spacing: 12) {
                            if let cap = caption, !cap.isEmpty {
                                Text(cap)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(settings.theme.textColor)
                                    .multilineTextAlignment(.center)
                            }
                            if let uiImg = UIImage(contentsOfFile: imgURL.path) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .frame(width: size.width, height: size.height)
                        .allowsHitTesting(false)
                    }
                }
                .id("\(currentChapterIndex)-\(currentPageIndex)")
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: "\(currentChapterIndex)-\(currentPageIndex)")
        .contentShape(Rectangle())
        .onTapGesture { location in
            handlePagedTap(at: location, width: size.width)
        }
        .gesture(
            DragGesture(minimumDistance: 32)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) else { return }
                    if showControls {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showControls = false
                        }
                        return
                    }
                    if dx < -36 {
                        goToNextPage()
                    } else if dx > 36 {
                        goToPreviousPage()
                    }
                }
        )
    }

    private var scrollBodyView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: settings.lineSpacing * 0.9) {
                    Text(currentChapter?.title ?? "")
                        .font(.system(size: settings.fontSize + 4, weight: .semibold))
                        .foregroundColor(settings.theme.textColor)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                        .id("chapterTop")

                    let paragraphs = (currentChapter?.body ?? "").components(separatedBy: "\n")
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, para in
                        if let imgName = Paginator.extractImageName(from: para) {
                            let imgURL = bookStore.imageFileURL(for: bookID, imageName: imgName)
                            if let uiImg = UIImage(contentsOfFile: imgURL.path) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                        } else if !para.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(para)
                                .font(Font(settings.fontFamily.uiFont(size: CGFloat(settings.fontSize)) as CTFont))
                                .foregroundColor(settings.theme.textColor)
                                .lineSpacing(CGFloat(settings.lineSpacing))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 14) {
                        Button {
                            if currentChapterIndex > 0 {
                                jumpToChapter(currentChapterIndex - 1, charOffset: 0)
                                proxy.scrollTo("chapterTop", anchor: .top)
                            }
                        } label: {
                            Text("上一章")
                                .font(.system(size: 15, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .foregroundColor(settings.theme.textColor)
                                .nativeLiquidGlass(in: Capsule())
                        }
                        .disabled(currentChapterIndex <= 0)
                        .opacity(currentChapterIndex <= 0 ? 0.35 : 1.0)

                        Button {
                            if currentChapterIndex + 1 < chapters.count {
                                jumpToChapter(currentChapterIndex + 1, charOffset: 0)
                                proxy.scrollTo("chapterTop", anchor: .top)
                            }
                        } label: {
                            Text("下一章")
                                .font(.system(size: 15, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .foregroundColor(settings.theme.textColor)
                                .nativeLiquidGlass(in: Capsule())
                        }
                        .disabled(currentChapterIndex + 1 >= chapters.count)
                        .opacity(currentChapterIndex + 1 >= chapters.count ? 0.35 : 1.0)
                    }
                    .padding(.vertical, 24)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls.toggle()
                }
            }
            .onChange(of: currentChapterIndex) { _ in
                proxy.scrollTo("chapterTop", anchor: .top)
            }
        }
    }

    // MARK: - Native iOS 26 / iOS 27 Liquid Glass Controls Overlay

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            // Native GlassEffectContainer Top Bar
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 10) {
                    Button {
                        TactileHaptic.lightImpact()
                        saveReadingProgress()
                        speechManager.stop()
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 42, height: 42)
                    }
                    .nativeLiquidGlass(in: Circle())
                    .accessibilityLabel("返回书架")

                    Spacer(minLength: 4)

                    Text(currentBook?.title ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .nativeLiquidGlass(in: Capsule())

                    Spacer(minLength: 4)

                    Button {
                        TactileHaptic.selection()
                        toggleCurrentBookmark()
                    } label: {
                        Image(systemName: hasBookmarkOnCurrentPosition ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(hasBookmarkOnCurrentPosition ? .orange : settings.theme.textColor)
                            .frame(width: 42, height: 42)
                    }
                    .nativeLiquidGlass(in: Circle())
                    .accessibilityLabel("添加或移除书签")
                }
            }
            .foregroundColor(settings.theme.textColor)
            .padding(.horizontal, 16)
            .padding(.top, 8)

            // Middle tap-to-dismiss area
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.15) : AppleMotion.standard) {
                        showControls = false
                    }
                }

            // Native GlassEffectContainer Bottom Pills
            GlassEffectContainer(spacing: 12) {
                VStack(spacing: 10) {
                    if speechManager.isSpeaking {
                        HStack(spacing: 12) {
                            Image(systemName: "waveform")
                                .foregroundColor(.blue)
                            Text(speechManager.isPaused ? "听书已暂停" : "正在朗读本章")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Button(speechManager.isPaused ? "继续" : "暂停") {
                                speechManager.togglePause()
                            }
                            .font(.system(size: 13, weight: .semibold))
                            Button("停止") {
                                speechManager.stop()
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.red)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .nativeLiquidGlass(in: Capsule())
                    }

                    // Floating Chapter / Page Slider Capsule
                    HStack(spacing: 12) {
                        Button {
                            if currentChapterIndex > 0 {
                                jumpToChapter(currentChapterIndex - 1, charOffset: 0)
                            }
                        } label: {
                            Text("上一章")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .disabled(currentChapterIndex <= 0)
                        .opacity(currentChapterIndex <= 0 ? 0.35 : 1.0)

                        if settings.readingMode.isPaged && pages.count > 1 {
                            Slider(
                                value: Binding(
                                    get: { Double(currentPageIndex) },
                                    set: { newVal in
                                        let idx = min(max(Int(round(newVal)), 0), pages.count - 1)
                                        if idx != currentPageIndex {
                                            currentPageIndex = idx
                                            currentCharOffset = pages[idx].charRange.location
                                            saveReadingProgress()
                                        }
                                    }
                                ),
                                in: 0...Double(max(pages.count - 1, 1)),
                                step: 1
                            )
                        } else if chapters.count > 1 {
                            Slider(
                                value: Binding(
                                    get: { Double(currentChapterIndex) },
                                    set: { newVal in
                                        let idx = min(max(Int(round(newVal)), 0), chapters.count - 1)
                                        if idx != currentChapterIndex {
                                            jumpToChapter(idx, charOffset: 0)
                                        }
                                    }
                                ),
                                in: 0...Double(max(chapters.count - 1, 1)),
                                step: 1
                            )
                        } else {
                            Spacer()
                        }

                        Button {
                            if currentChapterIndex + 1 < chapters.count {
                                jumpToChapter(currentChapterIndex + 1, charOffset: 0)
                            }
                        } label: {
                            Text("下一章")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .disabled(currentChapterIndex + 1 >= chapters.count)
                        .opacity(currentChapterIndex + 1 >= chapters.count ? 0.35 : 1.0)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .nativeLiquidGlass(in: Capsule())

                    // Floating 4-Tab Liquid Glass Pill Bar
                    HStack(spacing: 4) {
                        toolbarActionButton(icon: "list.bullet", title: "目录", isActive: false) {
                            activeSheet = .chapters
                        }

                        toolbarActionButton(
                            icon: settings.theme.isDark ? "sun.max.fill" : "moon.fill",
                            title: settings.theme.isDark ? "日间" : "夜间",
                            isActive: settings.theme.isDark
                        ) {
                            if settings.theme.isDark {
                                settings.theme = lastLightTheme
                            } else {
                                lastLightTheme = settings.theme
                                settings.theme = .oledBlack
                            }
                        }

                        toolbarActionButton(
                            icon: speechManager.isSpeaking ? "stop.circle.fill" : "headphones",
                            title: speechManager.isSpeaking ? "停听" : "听书",
                            isActive: speechManager.isSpeaking
                        ) {
                            toggleSpeechPlayback()
                        }

                        toolbarActionButton(icon: "textformat.size", title: "设置", isActive: false) {
                            activeSheet = .settings
                        }
                    }
                    .padding(5)
                    .nativeLiquidGlass(in: Capsule())
                }
            }
            .foregroundColor(settings.theme.textColor)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    private var miniSpeechPill: some View {
        VStack {
            Spacer()
            HStack(spacing: 14) {
                Image(systemName: "waveform")
                    .foregroundColor(.blue)
                Text(speechManager.isPaused ? "已暂停" : "听书中")
                    .font(.system(size: 13, weight: .medium))
                Button {
                    speechManager.togglePause()
                } label: {
                    Image(systemName: speechManager.isPaused ? "play.fill" : "pause.fill")
                }
                Button {
                    speechManager.stop()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
            .foregroundColor(settings.theme.textColor)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .nativeLiquidGlass(in: Capsule())
            .padding(.bottom, 34)
        }
    }

    private func toolbarActionButton(icon: String, title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: isActive ? .semibold : .regular))
                Text(title)
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
            }
            .foregroundColor(isActive ? .blue : settings.theme.textColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if isActive {
                    Capsule()
                        .fill(settings.theme.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.06))
                }
            }
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95))
    }

    // MARK: - Pagination & Navigation Logic

    private var overallProgressPercentText: String {
        guard !chapters.isEmpty else { return "0%" }
        let chapterBase = Double(currentChapterIndex) / Double(chapters.count)
        let intraChapter: Double
        if settings.readingMode.isPaged && !pages.isEmpty {
            intraChapter = (Double(currentPageIndex + 1) / Double(pages.count)) / Double(chapters.count)
        } else {
            intraChapter = 1.0 / Double(chapters.count)
        }
        let pct = min(max((chapterBase + intraChapter) * 100.0, 0.0), 100.0)
        return String(format: "%.1f%%", pct)
    }

    private func loadBookContent() {
        let savedChapter = currentBook?.currentChapterIndex ?? 0
        let savedOffset = currentBook?.currentCharOffset ?? 0
        let id = bookID
        let store = bookStore

        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = store.loadContent(for: id)
            let list = loaded?.chapters ?? []
            DispatchQueue.main.async {
                chapters = list
                if !list.isEmpty {
                    currentChapterIndex = min(max(savedChapter, 0), list.count - 1)
                    currentCharOffset = max(0, savedOffset)
                    repaginateKeepingOffset()
                }
                isLoading = false
            }
        }
    }

    private func updateCanvasSize(_ newSize: CGSize) {
        guard newSize.width > 40, newSize.height > 40 else { return }
        if abs(newSize.width - canvasSize.width) > 1 || abs(newSize.height - canvasSize.height) > 1 {
            canvasSize = newSize
            repaginateKeepingOffset()
        }
    }

    private func repaginateKeepingOffset() {
        guard let chapter = currentChapter,
              canvasSize.width > 40,
              canvasSize.height > 40 else {
            return
        }

        let computed = Paginator.paginate(
            chapterTitle: chapter.title,
            chapterBody: chapter.body,
            canvasSize: canvasSize,
            fontFamily: settings.fontFamily,
            fontSize: CGFloat(settings.fontSize),
            lineSpacing: CGFloat(settings.lineSpacing),
            textColor: settings.theme.uiTextColor
        )
        pages = computed
        currentPageIndex = Paginator.pageIndex(containing: currentCharOffset, in: computed)
    }

    private func handlePagedTap(at point: CGPoint, width: CGFloat) {
        let toggleAnim: Animation = reduceMotion ? .easeOut(duration: 0.15) : AppleMotion.standard
        if showControls {
            withAnimation(toggleAnim) {
                showControls = false
            }
            return
        }

        let leftZone = width * 0.32
        let rightZone = width * 0.68

        if point.x < leftZone {
            goToPreviousPage()
        } else if point.x > rightZone {
            goToNextPage()
        } else {
            withAnimation(toggleAnim) {
                showControls = true
            }
        }
    }

    private func goToNextPage() {
        if currentPageIndex + 1 < pages.count {
            currentPageIndex += 1
            currentCharOffset = pages[currentPageIndex].charRange.location
            saveReadingProgress()
        } else if currentChapterIndex + 1 < chapters.count {
            jumpToChapter(currentChapterIndex + 1, charOffset: 0)
        }
    }

    private func goToPreviousPage() {
        if currentPageIndex > 0 {
            currentPageIndex -= 1
            currentCharOffset = pages[currentPageIndex].charRange.location
            saveReadingProgress()
        } else if currentChapterIndex > 0 {
            currentChapterIndex -= 1
            if let prevChapter = currentChapter {
                let computed = Paginator.paginate(
                    chapterTitle: prevChapter.title,
                    chapterBody: prevChapter.body,
                    canvasSize: canvasSize,
                    fontFamily: settings.fontFamily,
                    fontSize: CGFloat(settings.fontSize),
                    lineSpacing: CGFloat(settings.lineSpacing),
                    textColor: settings.theme.uiTextColor
                )
                pages = computed
                currentPageIndex = max(0, computed.count - 1)
                currentCharOffset = computed.last?.charRange.location ?? 0
                saveReadingProgress()
                if speechManager.isSpeaking {
                    startSpeakingCurrentChapter()
                }
            }
        }
    }

    private func jumpToChapter(_ targetIndex: Int, charOffset: Int) {
        guard targetIndex >= 0 && targetIndex < chapters.count else { return }
        currentChapterIndex = targetIndex
        currentCharOffset = max(0, charOffset)
        repaginateKeepingOffset()
        saveReadingProgress()
        if speechManager.isSpeaking {
            startSpeakingCurrentChapter()
        }
    }

    private func saveReadingProgress() {
        guard let chapter = currentChapter else { return }
        bookStore.updateProgress(
            bookID: bookID,
            chapterIndex: currentChapterIndex,
            chapterTitle: chapter.title,
            charOffset: currentCharOffset
        )
    }

    private func toggleCurrentBookmark() {
        guard let chapter = currentChapter else { return }
        let excerpt: String
        if settings.readingMode.isPaged,
           currentPageIndex >= 0,
           currentPageIndex < pages.count {
            excerpt = pages[currentPageIndex].plainPreview
        } else {
            let clean = chapter.body
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "　", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            excerpt = String(clean.prefix(36))
        }

        bookStore.toggleBookmark(
            bookID: bookID,
            chapterIndex: currentChapterIndex,
            chapterTitle: chapter.title,
            charOffset: currentCharOffset,
            excerpt: excerpt
        )
    }

    // MARK: - TTS Speech Integration

    private func setupSpeechCallback() {
        speechManager.onChapterFinished = {
            if currentChapterIndex + 1 < chapters.count {
                currentChapterIndex += 1
                currentCharOffset = 0
                repaginateKeepingOffset()
                saveReadingProgress()
                startSpeakingCurrentChapter()
            }
        }
    }

    private func toggleSpeechPlayback() {
        if speechManager.isSpeaking {
            speechManager.stop()
        } else {
            startSpeakingCurrentChapter()
        }
    }

    private func startSpeakingCurrentChapter() {
        guard let chapter = currentChapter else { return }
        let spokenBody = chapter.body
            .components(separatedBy: "\n")
            .filter { Paginator.extractImageName(from: $0) == nil }
            .joined(separator: "\n")
        speechManager.speak(
            title: chapter.title,
            body: spokenBody,
            rate: settings.speechRate
        )
    }

    private static func formatClock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
