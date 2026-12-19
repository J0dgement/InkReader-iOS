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
        GridItem(.adaptive(minimum: 100, maximum: 135), spacing: 18)
    ]

    private var filteredBooks: [Book] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return bookStore.books }
        return bookStore.books.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.author.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Group {
                    if filteredBooks.isEmpty {
                        emptyStateView
                    } else if settings.bookshelfGridMode {
                        gridContentView
                    } else {
                        listContentView
                    }
                }

                if bookStore.isImporting {
                    importingOverlay
                }
            }
            .navigationTitle("墨阅书架")
            .searchable(text: $searchText, prompt: "搜索书名或作者")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            settings.bookshelfGridMode.toggle()
                        }
                    } label: {
                        Image(systemName: settings.bookshelfGridMode ? "list.bullet" : "square.grid.2x2")
                    }
                    .accessibilityLabel("切换视图布局")
                }

                ToolbarItem(placement: .navigationBarTrailing) {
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
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                    }
                    .accessibilityLabel("导入小说")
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
    }

    // MARK: - Subviews

    private var gridContentView: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 22) {
                ForEach(filteredBooks) { book in
                    Button {
                        activeBook = book
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            BookCoverView(book: book)
                            Text(book.title)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(height: 36, alignment: .topLeading)
                            HStack {
                                Text(book.progressPercentText)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(book.totalChapters)章")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        bookContextMenu(for: book)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
    }

    private var listContentView: some View {
        List {
            ForEach(filteredBooks) { book in
                Button {
                    activeBook = book
                } label: {
                    HStack(spacing: 14) {
                        BookCoverView(book: book)
                            .frame(width: 58)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(book.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text("\(book.author) · \(book.formattedWordCount) · 共 \(book.totalChapters) 章")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .lineLimit(1)

                            Text(book.currentChapterTitle.isEmpty ? "尚未开始阅读" : "读至：\(book.currentChapterTitle)")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(book.progressPercentText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    bookContextMenu(for: book)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        bookToDelete = book
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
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

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "books.vertical")
                .font(.system(size: 52))
                .foregroundColor(.secondary.opacity(0.6))

            Text(searchText.isEmpty ? "书架还是空的" : "未找到匹配的书籍")
                .font(.headline)
                .foregroundColor(.primary)

            if searchText.isEmpty {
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
                        .padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var importingOverlay: some View {
        ZStack {
            Color.black.opacity(0.25)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text("正在解析并分章...")
                    .font(.subheadline)
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
