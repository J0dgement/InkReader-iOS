import SwiftUI

@main
struct InkReaderApp: App {
    @StateObject private var bookStore = BookStore()
    @StateObject private var settings = ReaderSettingsStore()

    var body: some Scene {
        WindowGroup {
            BookshelfView()
                .environmentObject(bookStore)
                .environmentObject(settings)
                .onOpenURL { incomingURL in
                    bookStore.importIncomingOpenURL(incomingURL)
                }
        }
    }
}
