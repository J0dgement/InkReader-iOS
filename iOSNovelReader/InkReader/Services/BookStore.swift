import Foundation

final class BookStore: ObservableObject {
    @Published private(set) var books: [Book] = []
    @Published var isImporting: Bool = false
    @Published var alertMessage: String?

    private let fileManager = FileManager.default
    private let seededKey = "inkreader.sampleSeeded.v1"

    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var libraryDirectory: URL {
        documentsDirectory.appendingPathComponent("InkLibrary", isDirectory: true)
    }

    private var indexFileURL: URL {
        libraryDirectory.appendingPathComponent("books_index.json")
    }

    init() {
        ensureLibraryDirectory()
        loadBooksIndex()
        seedSampleBookIfNeeded()
    }

    // MARK: - Index & Content Persistence

    private func ensureLibraryDirectory() {
        if !fileManager.fileExists(atPath: libraryDirectory.path) {
            try? fileManager.createDirectory(at: libraryDirectory, withIntermediateDirectories: true)
        }
    }

    private func bookFolderURL(for bookID: UUID) -> URL {
        libraryDirectory.appendingPathComponent(bookID.uuidString, isDirectory: true)
    }

    private func contentFileURL(for bookID: UUID) -> URL {
        bookFolderURL(for: bookID).appendingPathComponent("content.json")
    }

    func imagesFolderURL(for bookID: UUID) -> URL {
        bookFolderURL(for: bookID).appendingPathComponent("images", isDirectory: true)
    }

    func imageFileURL(for bookID: UUID, imageName: String) -> URL {
        imagesFolderURL(for: bookID).appendingPathComponent(imageName)
    }

    func coverImageFileURL(for book: Book) -> URL? {
        guard let name = book.coverImageName, !name.isEmpty else { return nil }
        return bookFolderURL(for: book.id).appendingPathComponent(name)
    }

    func loadBooksIndex() {
        guard fileManager.fileExists(atPath: indexFileURL.path),
              let data = try? Data(contentsOf: indexFileURL),
              let decoded = try? JSONDecoder().decode([Book].self, from: data) else {
            books = []
            return
        }
        books = sortBooks(decoded)
    }

    private func saveBooksIndex() {
        ensureLibraryDirectory()
        books = sortBooks(books)
        if let data = try? JSONEncoder().encode(books) {
            try? data.write(to: indexFileURL, options: .atomic)
        }
    }

    private func sortBooks(_ list: [Book]) -> [Book] {
        list.sorted { a, b in
            let dateA = a.lastReadAt ?? a.addedAt
            let dateB = b.lastReadAt ?? b.addedAt
            return dateA > dateB
        }
    }

    func loadContent(for bookID: UUID) -> BookContent? {
        let url = contentFileURL(for: bookID)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BookContent.self, from: data)
    }

    private func saveParsedBook(_ parsed: ParsedBookResult) throws -> Book {
        let id = UUID()
        let folder = bookFolderURL(for: id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let content = BookContent(bookID: id, chapters: parsed.chapters)
        let contentData = try JSONEncoder().encode(content)
        try contentData.write(to: contentFileURL(for: id), options: .atomic)

        var savedCoverName: String?
        if let coverData = parsed.coverImageData, !coverData.isEmpty {
            let coverName = "cover.img"
            let coverURL = folder.appendingPathComponent(coverName)
            try? coverData.write(to: coverURL, options: .atomic)
            savedCoverName = coverName
        }

        if !parsed.images.isEmpty {
            let imgDir = imagesFolderURL(for: id)
            try? fileManager.createDirectory(at: imgDir, withIntermediateDirectories: true)
            for (imgName, imgData) in parsed.images {
                let imgURL = imgDir.appendingPathComponent(imgName)
                try? imgData.write(to: imgURL, options: .atomic)
            }
        }

        let seed = parsed.title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF } % 6
        let firstTitle = parsed.chapters.first?.title ?? "第一章"
        let book = Book(
            id: id,
            title: parsed.title,
            author: parsed.author,
            format: parsed.format,
            addedAt: Date(),
            lastReadAt: nil,
            currentChapterIndex: 0,
            currentChapterTitle: firstTitle,
            currentCharOffset: 0,
            totalChapters: parsed.chapters.count,
            totalWords: parsed.totalWords,
            coverSeed: seed,
            coverImageName: savedCoverName,
            bookmarks: []
        )

        books.insert(book, at: 0)
        saveBooksIndex()
        return book
    }

    // MARK: - Import Operations

    func importSecurityScopedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        isImporting = true

        Task {
            var importedResults: [ParsedBookResult] = []
            var lastError: String?

            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer {
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }

                do {
                    let data = try Data(contentsOf: url)
                    let fileName = url.lastPathComponent
                    let parsed = try BookParser.parseData(data, fileName: fileName)
                    importedResults.append(parsed)
                } catch {
                    lastError = "《\(url.lastPathComponent)》导入失败：\(error.localizedDescription)"
                }
            }

            let finalResults = importedResults
            let finalError = lastError
            await MainActor.run {
                var savedCount = 0
                var saveErr = finalError
                for item in finalResults {
                    do {
                        _ = try self.saveParsedBook(item)
                        savedCount += 1
                    } catch {
                        saveErr = error.localizedDescription
                    }
                }
                self.isImporting = false
                if let err = saveErr, savedCount == 0 {
                    self.alertMessage = err
                } else if let err = saveErr {
                    self.alertMessage = "成功导入 \(savedCount) 本，部分失败：\(err)"
                }
            }
        }
    }

    func importIncomingOpenURL(_ url: URL) {
        importSecurityScopedFiles([url])
    }

    func importFromRemoteURL(_ urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let remoteURL = URL(string: trimmed),
              let scheme = remoteURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            await MainActor.run {
                self.alertMessage = "请输入有效的 http:// 或 https:// 小说文件直链（支持 .txt / .epub）"
            }
            return
        }

        await MainActor.run { self.isImporting = true }

        do {
            let (data, response) = try await URLSession.shared.data(from: remoteURL)
            let suggested = response.suggestedFilename ?? remoteURL.lastPathComponent
            let fileName = suggested.isEmpty ? "下载书籍.txt" : suggested
            let parsed = try BookParser.parseData(data, fileName: fileName)
            await MainActor.run {
                do {
                    _ = try self.saveParsedBook(parsed)
                } catch {
                    self.alertMessage = "保存书籍失败：\(error.localizedDescription)"
                }
                self.isImporting = false
            }
        } catch {
            await MainActor.run {
                self.isImporting = false
                self.alertMessage = "链接下载或解析失败：\(error.localizedDescription)"
            }
        }
    }

    /// Scans root Documents folder (files dropped via Finder / iTunes / 爱思助手 File Sharing)
    func scanDocumentsSharedFiles() {
        guard let items = try? fileManager.contentsOfDirectory(
            at: documentsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let candidates = items.filter { url in
            let ext = url.pathExtension.lowercased()
            return ext == "txt" || ext == "epub"
        }

        guard !candidates.isEmpty else {
            alertMessage = "未在“文件共享”目录发现待导入的 TXT 或 EPUB 文件。你可以通过电脑爱思助手/iTunes 将小说拖入本应用文档目录后再点此扫描。"
            return
        }

        isImporting = true
        let fm = fileManager
        Task {
            var parsedList: [(URL, ParsedBookResult)] = []
            var errText: String?
            for url in candidates {
                do {
                    let parsed = try BookParser.parseFile(at: url)
                    parsedList.append((url, parsed))
                } catch {
                    errText = "扫描导入《\(url.lastPathComponent)》失败：\(error.localizedDescription)"
                }
            }

            let finalParsed = parsedList
            let finalErr = errText
            await MainActor.run {
                var count = 0
                for (fileURL, item) in finalParsed {
                    if (try? self.saveParsedBook(item)) != nil {
                        try? fm.removeItem(at: fileURL)
                        count += 1
                    }
                }
                self.isImporting = false
                if count > 0 {
                    self.alertMessage = "已从文件共享目录成功导入 \(count) 本书籍"
                } else if let err = finalErr {
                    self.alertMessage = err
                }
            }
        }
    }

    // MARK: - Reading State & Bookmarks

    func book(withID id: UUID) -> Book? {
        books.first { $0.id == id }
    }

    func updateProgress(bookID: UUID, chapterIndex: Int, chapterTitle: String, charOffset: Int) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[idx].currentChapterIndex = chapterIndex
        books[idx].currentChapterTitle = chapterTitle
        books[idx].currentCharOffset = max(0, charOffset)
        books[idx].lastReadAt = Date()
        saveBooksIndex()
    }

    func renameBook(bookID: UUID, newTitle: String, newAuthor: String) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        let cleanTitle = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAuthor = newAuthor.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty { books[idx].title = cleanTitle }
        if !cleanAuthor.isEmpty { books[idx].author = cleanAuthor }
        saveBooksIndex()
    }

    func toggleBookmark(bookID: UUID, chapterIndex: Int, chapterTitle: String, charOffset: Int, excerpt: String) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        if let existingIdx = books[idx].bookmarks.firstIndex(where: {
            $0.chapterIndex == chapterIndex && abs($0.charOffset - charOffset) < 60
        }) {
            books[idx].bookmarks.remove(at: existingIdx)
        } else {
            let mark = Bookmark(
                chapterIndex: chapterIndex,
                chapterTitle: chapterTitle,
                charOffset: charOffset,
                excerpt: excerpt
            )
            books[idx].bookmarks.insert(mark, at: 0)
        }
        saveBooksIndex()
    }

    func removeBookmark(bookID: UUID, bookmarkID: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[idx].bookmarks.removeAll { $0.id == bookmarkID }
        saveBooksIndex()
    }

    func deleteBook(_ book: Book) {
        books.removeAll { $0.id == book.id }
        try? fileManager.removeItem(at: bookFolderURL(for: book.id))
        saveBooksIndex()
    }

    // MARK: - Sample Book Seeding

    private func seedSampleBookIfNeeded() {
        guard books.isEmpty, !UserDefaults.standard.bool(forKey: seededKey) else { return }
        UserDefaults.standard.set(true, forKey: seededKey)

        let sampleText = """
        作者：墨阅内置指南

        第一章 欢迎使用墨阅 iOS 阅读器
        欢迎使用「墨阅」！这是一款专为 iPhone 与 iPad 打造的轻量、纯净、无广告本地小说阅读器。
        你可以通过以下三种方式将小说导入书架：
        一、从系统“文件”导入：点击书架右上角的“＋”按钮，选择“从文件导入”，即可直接选取手机“文件”App 或 iCloud 云盘中的 TXT、EPUB 小说，自动识别 UTF-8、GBK/GB18030 与繁体 Big5 编码并提取章节目录。
        二、从微信或其他应用直接打开：在微信、浏览器或网盘中收到 .txt 或 .epub 文件时，点击“用其他应用打开”并选择「墨阅」，即可一键入库。
        三、电脑文件共享或直链导入：通过数据线连接电脑（使用爱思助手、Finder 或 iTunes 文件共享）将小说拖入「墨阅」文档目录，再在书架右上角点击“扫描文件共享目录”；或者直接粘贴小说下载直链导入。
        在阅读界面中，点击屏幕左侧三分之一翻到上一页，点击右侧三分之一翻到下一页，点击屏幕中央即可呼出目录、书签、护眼主题、字号排版与语音听书菜单。

        第二章 桃花源记（陶渊明）
        晋太元中，武陵人捕鱼为业。缘溪行，忘路之远近。忽逢桃花林，夹岸数百步，中无杂树，芳草鲜美，落英缤纷。渔人甚异之，复前行，欲穷其林。
        林尽水源，便得一山，山有小口，仿佛若有光。便舍船，从口入。初极狭，才通人。复行数十步，豁然开朗。土地平旷，屋舍俨然，有良田、美池、桑竹之属。阡陌交通，鸡犬相闻。其中往来种作，男女衣着，悉如外人。黄发垂髫，并怡然自乐。
        见渔人，乃大惊，问所从来。具答之。便要还家，设酒杀鸡作食。村中闻有此人，咸来问讯。自云先世避秦时乱，率妻子邑人来此绝境，不复出焉，遂与外人间隔。问今是何世，乃不知有汉，无论魏晋。此人一一为具言所闻，皆叹惋。余人各复延至其家，皆出酒食。停数日，辞去。此中人语云：“不足为外人道也。”
        既出，得其船，便扶向路，处处志之。及郡下，诣太守，说如此。太守即遣人随其往，寻向所志，遂迷，不复得路。
        南阳刘子骥，高尚士也，闻之，欣然规往。未果，寻病终。后遂无问津者。

        第三章 醉翁亭记（欧阳修）
        环滁皆山也。其西南诸峰，林壑尤美，望之蔚然而深秀者，琅琊也。山行六七里，渐闻水声潺潺，而泻出于两峰之间者，酿泉也。峰回路转，有亭翼然临于泉上者，醉翁亭也。作亭者谁？山之僧智仙也。名之者谁？太守自谓也。太守与客来饮于此，饮少辄醉，而年又最高，故自号曰醉翁也。醉翁之意不在酒，在乎山水之间也。山水之乐，得之心而寓之酒也。
        若夫日出而林霏开，云归而岩穴暝，晦明变化者，山间之朝暮也。野芳发而幽香，佳木秀而繁阴，风霜高洁，水落而石出者，山间之四时也。朝而往，暮而归，四时之景不同，而乐亦无穷也。
        至于负者歌于途，行者休于树，前者呼，后者应，伛偻提携，往来而不绝者，滁人游也。临溪而渔，溪深而鱼肥，酿泉为酒，泉香而酒洌，山肴野蔌，杂然而前陈者，太守宴也。宴酣之乐，非丝非竹，射者中，弈者胜，觥筹交错，起坐而喧哗者，众宾欢也。苍颜白发，颓然乎其间者，太守醉也。
        已而夕阳在山，人影散乱，太守归而宾客从也。树林阴翳，鸣声上下，游人去而禽鸟乐也。然而禽鸟知山林之乐，而不知人之乐；人知从太守游而乐，而不知太守之乐其乐也。醉能同其乐，醒能述以文者，太守也。太守谓谁？庐陵欧阳修也。
        """

        if let data = sampleText.data(using: .utf8),
           let parsed = try? BookParser.parseTXT(data: data, title: "墨阅使用指南与名篇示例") {
            _ = try? saveParsedBook(parsed)
        }
    }
}
