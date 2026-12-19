import SwiftUI

struct ChapterListSheet: View {
    private enum Tab: String, CaseIterable, Identifiable {
        case chapters = "目录"
        case bookmarks = "书签"
        var id: String { rawValue }
    }

    let book: Book?
    let chapters: [Chapter]
    let currentChapterIndex: Int
    let onSelectChapter: (Int) -> Void
    let onSelectBookmark: (Bookmark) -> Void
    let onDeleteBookmark: (Bookmark) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: Tab = .chapters
    @State private var searchText: String = ""
    @State private var reversedOrder: Bool = false

    private var displayedChapters: [Chapter] {
        let base = reversedOrder ? Array(chapters.reversed()) : chapters
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("面板", selection: $selectedTab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if selectedTab == .chapters {
                    chaptersListView
                } else {
                    bookmarksListView
                }
            }
            .navigationTitle(book?.title ?? "目录与书签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if selectedTab == .chapters {
                        Button {
                            reversedOrder.toggle()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.up.arrow.down")
                                Text(reversedOrder ? "正序" : "倒序")
                            }
                            .font(.system(size: 14))
                        }
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
        }
        .liquidSheetBackground()
    }

    private var chaptersListView: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(displayedChapters) { chapter in
                    Button {
                        onSelectChapter(chapter.index)
                    } label: {
                        HStack {
                            Text(chapter.title)
                                .font(.system(
                                    size: 15,
                                    weight: chapter.index == currentChapterIndex ? .semibold : .regular
                                ))
                                .foregroundColor(chapter.index == currentChapterIndex ? .accentColor : .primary)
                                .lineLimit(1)

                            Spacer()

                            if chapter.index == currentChapterIndex {
                                Text("当前")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.accentColor)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .id(chapter.index)
                }
            }
            .listStyle(.plain)
            .searchable(text: $searchText, prompt: "搜索章节标题（共 \(chapters.count) 章）")
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    proxy.scrollTo(currentChapterIndex, anchor: .center)
                }
            }
        }
    }

    private var bookmarksListView: some View {
        let marks = book?.bookmarks ?? []
        return Group {
            if marks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "bookmark.slash")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("暂无书签")
                        .font(.headline)
                    Text("阅读时点击屏幕中央呼出顶部栏，点右上角书签图标即可添加")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(marks) { mark in
                        Button {
                            onSelectBookmark(mark)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(mark.chapterTitle)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(Self.formatDate(mark.createdAt))
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                Text(mark.excerpt)
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 4)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                onDeleteBookmark(mark)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
