import SwiftUI
import UniformTypeIdentifiers

struct BookshelfView: View {
    @EnvironmentObject private var bookStore: BookStore
    @EnvironmentObject private var settings: ReaderSettingsStore

    @State private var searchText: String = ""
    @State private var activeBook: Book?
    @State private var showFileImporter: Bool = false
    @State private var showURLPrompt: Bool = false
    @State private var remoteURLText: String = ""

    @State private var bookToRename: Book?
    @State private var editTitleText: String = ""
    @State private var editAuthorText: String = ""
    @State private var bookToDelete: Book?

    private let gridColumns = [
        GridItem(.adaptive(minimum: 100, maximum: 132), spacing: 18)
    ]

    private var continueReadingBook: Book? {
        bookStore.books.first { $0.lastReadAt != nil } ?? bookStore.books.first
    }

    private var recentBooks: [Book] {
        let read = bookStore.books.filter { $0.lastReadAt != nil }
        return read.isEmpty ? bookStore.books : read
    }

    private var searchedBooks: [Book] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return bookStore.books }
        return bookStore.books.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.author.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ZStack {
            // Native iOS 26 / iOS 27 Liquid Glass TabView
            TabView {
                Tab("书架", systemImage: "books.vertical.fill") {
                    NavigationStack {
                        shelfScrollPage(books: bookStore.books, emptyTitle: "书架还是空的")
                            .navigationTitle("书架")
                            .toolbar { shelfToolbarItems }
                    }
                }

                Tab("最近", systemImage: "clock.fill") {
                    NavigationStack {
                        shelfScrollPage(books: recentBooks, emptyTitle: "暂无最近阅读")
                            .navigationTitle("最近阅读")
                            .toolbar { shelfToolbarItems }
                    }
                }

                Tab("搜索", systemImage: "magnifyingglass", role: .search) {
                    NavigationStack {
                        shelfScrollPage(books: searchedBooks, emptyTitle: "未找到匹配的书籍")
                            .navigationTitle("搜索")
                            .searchable(text: $searchText, prompt: "搜索书名或作者")
                    }
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tabViewBottomAccessory {
                if let recent = continueReadingBook {
                    ContinueReadingAccessoryView(book: recent) {
                        activeBook = recent
                    }
                }
            }

            if bookStore.isImporting {
                importingOverlay
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, .epub],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                bookStore.importSecurityScopedFiles(urls)
            case .failure(let error):
                bookStore.alertMessage = "选择文件失败：\(error.localizedDescription)"
            }
        }
        .fullScreenCover(item: $activeBook) { selectedBook in
            ReaderView(bookID: selectedBook.id)
                .environmentObject(bookStore)
                .environmentObject(settings)
        }
        .alert("通过直链导入", isPresented: $showURLPrompt) {
            TextField("https://example.com/novel.txt", text: $remoteURLText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("取消", role: .cancel) {}
            Button("下载导入") {
                let target = remoteURLText
                Task {
                    await bookStore.importFromRemoteURL(target)
                }
            }
        } message: {
            Text("支持直接下载 .txt 或 .epub 文件的 http/https 链接")
        }
        .alert(
            "编辑书籍信息",
            isPresented: Binding(
                get: { bookToRename != nil },
                set: { if !$0 { bookToRename = nil } }
            )
        ) {
            TextField("书名", text: $editTitleText)
            TextField("作者", text: $editAuthorText)
            Button("取消", role: .cancel) { bookToRename = nil }
            Button("保存") {
                if let target = bookToRename {
                    bookStore.renameBook(
                        bookID: target.id,
                        newTitle: editTitleText,
                        newAuthor: editAuthorText
                    )
                }
                bookToRename = nil
            }
        }
        .confirmationDialog(
            "确定要从书架删除《\(bookToDelete?.title ?? "")》吗？",
            isPresented: Binding(
                get: { bookToDelete != nil },
                set: { if !$0 { bookToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除书籍及本地缓存", role: .destructive) {
                if let target = bookToDelete {
                    bookStore.deleteBook(target)
                }
                bookToDelete = nil
            }
            Button("取消", role: .cancel) {
                bookToDelete = nil
            }
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { bookStore.alertMessage != nil },
                set: { if !$0 { bookStore.alertMessage = nil } }
            )
        ) {
            Button("知道了", role: .cancel) {
                bookStore.alertMessage = nil
            }
        } message: {
            Text(bookStore.alertMessage ?? "")
        }
    }

    // MARK: - Native System Liquid Glass Toolbar

    @ToolbarContentBuilder
    private var shelfToolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                TactileHaptic.selection()
                withAnimation(AppleMotion.standard) {
                    settings.bookshelfGridMode.toggle()
                }
            } label: {
                Image(systemName: settings.bookshelfGridMode ? "list.bullet" : "square.grid.2x2")
            }
            .accessibilityLabel("切换视图布局")

            Menu {
                Button {
                    showFileImporter = true
                } label: {
                    Label("从“文件”导入 (TXT / EPUB)", systemImage: "folder.badge.plus")
                }

                Button {
                    remoteURLText = ""
                    showURLPrompt = true
                } label: {
                    Label("通过链接直链导入", systemImage: "link.badge.plus")
                }

                Button {
                    bookStore.scanDocumentsSharedFiles()
                } label: {
                    Label("扫描“文件共享”目录", systemImage: "arrow.triangle.2.circlepath")
                }
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("导入小说")
        }
    }

    // MARK: - Shelf Content Page

    private func shelfScrollPage(books: [Book], emptyTitle: String) -> some View {
        ScrollView {
            if books.isEmpty {
                emptyStateView(title: emptyTitle)
                    .padding(.top, 90)
            } else if settings.bookshelfGridMode {
                gridContentView(books: books)
            } else {
                listContentView(books: books)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func gridContentView(books: [Book]) -> some View {
        LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 22) {
            ForEach(books) { book in
                Button {
                    activeBook = book
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        BookCoverView(book: book)

                        Text(book.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(height: 34, alignment: .topLeading)

                        HStack {
                            Text(book.progressPercentText)
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(book.totalChapters)章")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96))
                .contextMenu {
                    bookContextMenu(for: book)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func listContentView(books: [Book]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                Button {
                    activeBook = book
                } label: {
                    HStack(spacing: 14) {
                        BookCoverView(book: book, compact: true)
                            .frame(width: 44)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(book.title)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text(book.author)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                GeometryReader { barGeo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Color.primary.opacity(0.08))
                                        Capsule()
                                            .fill(Color.blue.opacity(0.75))
                                            .frame(width: max(barGeo.size.width * book.progressRatio, book.lastReadAt == nil ? 0 : 4))
                                    }
                                }
                                .frame(width: 56, height: 3)

                                Text(book.lastReadAt == nil ? "未读 · 共 \(book.totalChapters) 章" : "\(book.progressPercentText) · \(book.currentChapterTitle)")
                                    .font(.system(size: 11.5))
                                    .monospacedDigit()
                                    .foregroundColor(.secondary.opacity(0.85))
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color(uiColor: .tertiaryLabel))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.985))
                .contextMenu {
                    bookContextMenu(for: book)
                }

                if index < books.count - 1 {
                    Divider()
                        .padding(.leading, 74)
                }
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func bookContextMenu(for book: Book) -> some View {
        Button {
            activeBook = book
        } label: {
            Label("开始阅读", systemImage: "book")
        }

        Button {
            editTitleText = book.title
            editAuthorText = book.author
            bookToRename = book
        } label: {
            Label("修改书名与作者", systemImage: "pencil")
        }

        Divider()

        Button(role: .destructive) {
            bookToDelete = book
        } label: {
            Label("删除书籍", systemImage: "trash")
        }
    }

    private func emptyStateView(title: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "books.vertical")
                .font(.system(size: 44))
                .foregroundColor(.secondary.opacity(0.45))

            Text(title)
                .font(.headline)
                .foregroundColor(.primary)

            if bookStore.books.isEmpty {
                Text("支持导入本地 TXT（自动识别 UTF-8 / GBK）与 EPUB 电子书")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)

                Button {
                    showFileImporter = true
                } label: {
                    Label("从“文件”导入小说", systemImage: "folder.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.glassProminent)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var importingOverlay: some View {
        ZStack {
            Color.black.opacity(0.20)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.15)
                Text("正在解析并分章...")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .nativeLiquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

// MARK: - Native iOS 26 / iOS 27 TabView Bottom Accessory (Apple Music Style)

private struct ContinueReadingAccessoryView: View {
    let book: Book
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                BookCoverView(book: book, compact: true)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(book.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(book.currentChapterTitle.isEmpty ? "点击开始阅读" : book.currentChapterTitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
        }
        .buttonStyle(.plain)
    }
}
