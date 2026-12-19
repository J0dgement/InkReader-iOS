import SwiftUI
import UIKit

// MARK: - Single Rendered Book Page ViewController

final class SinglePageViewController: UIViewController {
    let chapterIndex: Int
    let pageIndex: Int
    let totalPagesInChapter: Int
    let charOffset: Int
    let styleSignature: String

    private let chapterTitle: String
    private let pageContent: ReaderPageContent
    private let imagesFolderURL: URL
    private let theme: ReaderTheme
    private let horizontalPadding: CGFloat
    private let clockString: String
    private let overallProgressText: String

    init(
        chapterIndex: Int,
        pageIndex: Int,
        totalPagesInChapter: Int,
        charOffset: Int,
        styleSignature: String,
        chapterTitle: String,
        pageContent: ReaderPageContent,
        imagesFolderURL: URL,
        theme: ReaderTheme,
        horizontalPadding: CGFloat,
        clockString: String,
        overallProgressText: String
    ) {
        self.chapterIndex = chapterIndex
        self.pageIndex = pageIndex
        self.totalPagesInChapter = totalPagesInChapter
        self.charOffset = charOffset
        self.styleSignature = styleSignature
        self.chapterTitle = chapterTitle
        self.pageContent = pageContent
        self.imagesFolderURL = imagesFolderURL
        self.theme = theme
        self.horizontalPadding = horizontalPadding
        self.clockString = clockString
        self.overallProgressText = overallProgressText
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = theme.uiBackgroundColor
        buildLayout()
    }

    private func buildLayout() {
        let secondaryColor = theme.uiTextColor.withAlphaComponent(0.55)

        // Header
        let headerLabel = UILabel()
        headerLabel.text = chapterTitle
        headerLabel.font = UIFont.systemFont(ofSize: 12)
        headerLabel.textColor = secondaryColor
        headerLabel.lineBreakMode = .byTruncatingTail
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerLabel)

        // Footer
        let clockLabel = UILabel()
        clockLabel.text = clockString
        clockLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        clockLabel.textColor = secondaryColor
        clockLabel.translatesAutoresizingMaskIntoConstraints = false

        let pageLabel = UILabel()
        pageLabel.text = "第 \(pageIndex + 1) / \(max(totalPagesInChapter, 1)) 页"
        pageLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        pageLabel.textColor = secondaryColor
        pageLabel.textAlignment = .center
        pageLabel.translatesAutoresizingMaskIntoConstraints = false

        let percentLabel = UILabel()
        percentLabel.text = overallProgressText
        percentLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        percentLabel.textColor = secondaryColor
        percentLabel.textAlignment = .right
        percentLabel.translatesAutoresizingMaskIntoConstraints = false

        let footerStack = UIStackView(arrangedSubviews: [clockLabel, pageLabel, percentLabel])
        footerStack.axis = .horizontal
        footerStack.distribution = .fillEqually
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footerStack)

        // Center body container
        let bodyContainer = UIView()
        bodyContainer.backgroundColor = .clear
        bodyContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bodyContainer)

        NSLayoutConstraint.activate([
            headerLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
            headerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: horizontalPadding),
            headerLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -horizontalPadding),
            headerLabel.heightAnchor.constraint(equalToConstant: 24),

            footerStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -2),
            footerStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: horizontalPadding),
            footerStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -horizontalPadding),
            footerStack.heightAnchor.constraint(equalToConstant: 24),

            bodyContainer.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 4),
            bodyContainer.bottomAnchor.constraint(equalTo: footerStack.topAnchor, constant: -4),
            bodyContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: horizontalPadding),
            bodyContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -horizontalPadding)
        ])

        switch pageContent {
        case .text(let attr):
            let textView = CTPageDrawingView()
            textView.attributedText = attr
            textView.translatesAutoresizingMaskIntoConstraints = false
            bodyContainer.addSubview(textView)
            NSLayoutConstraint.activate([
                textView.topAnchor.constraint(equalTo: bodyContainer.topAnchor),
                textView.bottomAnchor.constraint(equalTo: bodyContainer.bottomAnchor),
                textView.leadingAnchor.constraint(equalTo: bodyContainer.leadingAnchor),
                textView.trailingAnchor.constraint(equalTo: bodyContainer.trailingAnchor)
            ])

        case .image(let imageName, let caption):
            let imgURL = imagesFolderURL.appendingPathComponent(imageName)
            let imageView = UIImageView()
            imageView.contentMode = .scaleAspectFit
            imageView.clipsToBounds = true
            imageView.layer.cornerRadius = 8
            imageView.image = UIImage(contentsOfFile: imgURL.path)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            bodyContainer.addSubview(imageView)

            if let cap = caption, !cap.isEmpty {
                let capLabel = UILabel()
                capLabel.text = cap
                capLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
                capLabel.textColor = theme.uiTextColor
                capLabel.textAlignment = .center
                capLabel.numberOfLines = 2
                capLabel.translatesAutoresizingMaskIntoConstraints = false
                bodyContainer.addSubview(capLabel)

                NSLayoutConstraint.activate([
                    capLabel.topAnchor.constraint(equalTo: bodyContainer.topAnchor, constant: 8),
                    capLabel.leadingAnchor.constraint(equalTo: bodyContainer.leadingAnchor),
                    capLabel.trailingAnchor.constraint(equalTo: bodyContainer.trailingAnchor),

                    imageView.topAnchor.constraint(equalTo: capLabel.bottomAnchor, constant: 12),
                    imageView.bottomAnchor.constraint(equalTo: bodyContainer.bottomAnchor, constant: -8),
                    imageView.leadingAnchor.constraint(equalTo: bodyContainer.leadingAnchor),
                    imageView.trailingAnchor.constraint(equalTo: bodyContainer.trailingAnchor)
                ])
            } else {
                NSLayoutConstraint.activate([
                    imageView.topAnchor.constraint(equalTo: bodyContainer.topAnchor, constant: 6),
                    imageView.bottomAnchor.constraint(equalTo: bodyContainer.bottomAnchor, constant: -6),
                    imageView.leadingAnchor.constraint(equalTo: bodyContainer.leadingAnchor),
                    imageView.trailingAnchor.constraint(equalTo: bodyContainer.trailingAnchor)
                ])
            }
        }
    }
}

// MARK: - UIPageViewController Wrapper (3D Page Curl & Interactive Horizontal Slide)

struct PageTurnContainerView: UIViewControllerRepresentable {
    let transitionStyle: UIPageViewController.TransitionStyle
    let chapters: [Chapter]
    let currentChapterIndex: Int
    let currentPageIndex: Int
    let bodyCanvasSize: CGSize
    let imagesFolderURL: URL
    let theme: ReaderTheme
    let fontFamily: ReaderFontFamily
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let horizontalPadding: CGFloat
    let clockString: String
    let onPageChanged: (_ chapterIndex: Int, _ pageIndex: Int, _ totalPages: Int, _ charOffset: Int) -> Void
    let onCenterTap: () -> Void

    private var styleSignature: String {
        let w = Int(round(bodyCanvasSize.width))
        let h = Int(round(bodyCanvasSize.height))
        return "\(theme.rawValue)|\(fontFamily.rawValue)|\(Int(fontSize))|\(Int(lineSpacing))|\(Int(horizontalPadding))|\(w)x\(h)"
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pageVC = UIPageViewController(
            transitionStyle: transitionStyle,
            navigationOrientation: .horizontal,
            options: nil
        )
        pageVC.dataSource = context.coordinator
        pageVC.delegate = context.coordinator
        pageVC.view.backgroundColor = theme.uiBackgroundColor

        // Replace default edge-tap recognizers with our clean 3-zone tap handler while keeping drag curl/slide
        for recognizer in pageVC.gestureRecognizers where recognizer is UITapGestureRecognizer {
            recognizer.isEnabled = false
        }
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        pageVC.view.addGestureRecognizer(tap)

        context.coordinator.pageVC = pageVC

        if let initialVC = context.coordinator.makePageViewController(
            chapterIndex: currentChapterIndex,
            pageIndex: currentPageIndex
        ) {
            pageVC.setViewControllers([initialVC], direction: .forward, animated: false)
        }
        return pageVC
    }

    func updateUIViewController(_ pageVC: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        pageVC.view.backgroundColor = theme.uiBackgroundColor

        let newSig = styleSignature
        if context.coordinator.cachedSignature != newSig {
            context.coordinator.cachedSignature = newSig
            context.coordinator.pageCache.removeAll()
        }

        guard !context.coordinator.isTransitioning else { return }

        let currentVC = pageVC.viewControllers?.first as? SinglePageViewController
        let needsSync = currentVC == nil
            || currentVC?.chapterIndex != currentChapterIndex
            || currentVC?.pageIndex != currentPageIndex
            || currentVC?.styleSignature != newSig

        if needsSync,
           let freshVC = context.coordinator.makePageViewController(
               chapterIndex: currentChapterIndex,
               pageIndex: currentPageIndex
           ) {
            pageVC.setViewControllers([freshVC], direction: .forward, animated: false)
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageTurnContainerView
        weak var pageVC: UIPageViewController?
        var pageCache: [Int: [ReaderPage]] = [:]
        var cachedSignature: String = ""
        var isTransitioning: Bool = false

        init(parent: PageTurnContainerView) {
            self.parent = parent
            self.cachedSignature = parent.styleSignature
        }

        func pages(for chapterIndex: Int) -> [ReaderPage] {
            guard chapterIndex >= 0 && chapterIndex < parent.chapters.count else { return [] }
            if let cached = pageCache[chapterIndex] {
                return cached
            }
            let chapter = parent.chapters[chapterIndex]
            let computed = Paginator.paginate(
                chapterTitle: chapter.title,
                chapterBody: chapter.body,
                canvasSize: parent.bodyCanvasSize,
                fontFamily: parent.fontFamily,
                fontSize: parent.fontSize,
                lineSpacing: parent.lineSpacing,
                textColor: parent.theme.uiTextColor
            )
            // Keep memory small: cache up to 5 nearby chapters
            if pageCache.count >= 5 {
                pageCache.removeAll()
            }
            pageCache[chapterIndex] = computed
            return computed
        }

        func makePageViewController(chapterIndex: Int, pageIndex: Int) -> SinglePageViewController? {
            guard chapterIndex >= 0 && chapterIndex < parent.chapters.count else { return nil }
            let list = pages(for: chapterIndex)
            guard !list.isEmpty else { return nil }
            let clampedPage = min(max(pageIndex, 0), list.count - 1)
            let page = list[clampedPage]
            let chapter = parent.chapters[chapterIndex]

            let totalCh = max(parent.chapters.count, 1)
            let chapterBase = Double(chapterIndex) / Double(totalCh)
            let intra = (Double(clampedPage + 1) / Double(max(list.count, 1))) / Double(totalCh)
            let pct = min(max((chapterBase + intra) * 100.0, 0.0), 100.0)
            let pctText = String(format: "%.1f%%", pct)

            return SinglePageViewController(
                chapterIndex: chapterIndex,
                pageIndex: clampedPage,
                totalPagesInChapter: list.count,
                charOffset: page.charRange.location,
                styleSignature: parent.styleSignature,
                chapterTitle: chapter.title,
                pageContent: page.content,
                imagesFolderURL: parent.imagesFolderURL,
                theme: parent.theme,
                horizontalPadding: parent.horizontalPadding,
                clockString: parent.clockString,
                overallProgressText: pctText
            )
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            let pt = gesture.location(in: view)
            let width = max(view.bounds.width, 1)
            if pt.x < width * 0.32 {
                turnPage(forward: false)
            } else if pt.x > width * 0.68 {
                turnPage(forward: true)
            } else {
                parent.onCenterTap()
            }
        }

        func turnPage(forward: Bool) {
            guard !isTransitioning,
                  let pageVC = pageVC,
                  let current = pageVC.viewControllers?.first as? SinglePageViewController else {
                return
            }

            let targetVC: SinglePageViewController?
            if forward {
                targetVC = nextViewController(after: current)
            } else {
                targetVC = previousViewController(before: current)
            }

            guard let destination = targetVC else { return }
            isTransitioning = true
            pageVC.setViewControllers(
                [destination],
                direction: forward ? .forward : .reverse,
                animated: true
            ) { [weak self] finished in
                guard let self = self else { return }
                self.isTransitioning = false
                if finished {
                    self.parent.onPageChanged(
                        destination.chapterIndex,
                        destination.pageIndex,
                        destination.totalPagesInChapter,
                        destination.charOffset
                    )
                }
            }
        }

        private func previousViewController(before current: SinglePageViewController) -> SinglePageViewController? {
            if current.pageIndex > 0 {
                return makePageViewController(chapterIndex: current.chapterIndex, pageIndex: current.pageIndex - 1)
            }
            if current.chapterIndex > 0 {
                let prevCh = current.chapterIndex - 1
                let prevPages = pages(for: prevCh)
                return makePageViewController(chapterIndex: prevCh, pageIndex: max(0, prevPages.count - 1))
            }
            return nil
        }

        private func nextViewController(after current: SinglePageViewController) -> SinglePageViewController? {
            let curPages = pages(for: current.chapterIndex)
            if current.pageIndex + 1 < curPages.count {
                return makePageViewController(chapterIndex: current.chapterIndex, pageIndex: current.pageIndex + 1)
            }
            if current.chapterIndex + 1 < parent.chapters.count {
                return makePageViewController(chapterIndex: current.chapterIndex + 1, pageIndex: 0)
            }
            return nil
        }

        // MARK: - UIPageViewControllerDataSource

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let current = viewController as? SinglePageViewController else { return nil }
            return previousViewController(before: current)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let current = viewController as? SinglePageViewController else { return nil }
            return nextViewController(after: current)
        }

        // MARK: - UIPageViewControllerDelegate

        func pageViewController(
            _ pageViewController: UIPageViewController,
            willTransitionTo pendingViewControllers: [UIViewController]
        ) {
            isTransitioning = true
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController],
            transitionCompleted completed: Bool
        ) {
            isTransitioning = false
            if completed, let displayed = pageViewController.viewControllers?.first as? SinglePageViewController {
                parent.onPageChanged(
                    displayed.chapterIndex,
                    displayed.pageIndex,
                    displayed.totalPagesInChapter,
                    displayed.charOffset
                )
            }
        }
    }
}
