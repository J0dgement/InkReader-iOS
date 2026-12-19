import SwiftUI
import UIKit

struct BookCoverView: View {
    let book: Book
    var compact: Bool = false
    @EnvironmentObject private var bookStore: BookStore

    private struct EditorialPalette {
        let top: Color
        let bottom: Color
        let ink: Color
        let mutedInk: Color
        let accent: Color
        let isDark: Bool
    }

    private static let palettes: [EditorialPalette] = [
        // 1. Ivory Editorial Paper
        EditorialPalette(
            top: Color(red: 0.973, green: 0.961, blue: 0.933),
            bottom: Color(red: 0.941, green: 0.922, blue: 0.882),
            ink: Color(red: 0.11, green: 0.11, blue: 0.12),
            mutedInk: Color(red: 0.45, green: 0.42, blue: 0.38),
            accent: Color(red: 0.72, green: 0.56, blue: 0.38),
            isDark: false
        ),
        // 2. Mist Slate
        EditorialPalette(
            top: Color(red: 0.929, green: 0.945, blue: 0.965),
            bottom: Color(red: 0.886, green: 0.910, blue: 0.941),
            ink: Color(red: 0.10, green: 0.14, blue: 0.20),
            mutedInk: Color(red: 0.40, green: 0.47, blue: 0.55),
            accent: Color(red: 0.38, green: 0.54, blue: 0.72),
            isDark: false
        ),
        // 3. Pale Sage
        EditorialPalette(
            top: Color(red: 0.925, green: 0.949, blue: 0.929),
            bottom: Color(red: 0.882, green: 0.918, blue: 0.890),
            ink: Color(red: 0.11, green: 0.18, blue: 0.13),
            mutedInk: Color(red: 0.39, green: 0.49, blue: 0.42),
            accent: Color(red: 0.42, green: 0.62, blue: 0.48),
            isDark: false
        ),
        // 4. Warm Sand
        EditorialPalette(
            top: Color(red: 0.957, green: 0.929, blue: 0.910),
            bottom: Color(red: 0.925, green: 0.886, blue: 0.859),
            ink: Color(red: 0.18, green: 0.13, blue: 0.11),
            mutedInk: Color(red: 0.52, green: 0.42, blue: 0.38),
            accent: Color(red: 0.74, green: 0.47, blue: 0.36),
            isDark: false
        ),
        // 5. Pine Ink Charcoal
        EditorialPalette(
            top: Color(red: 0.145, green: 0.153, blue: 0.173),
            bottom: Color(red: 0.098, green: 0.102, blue: 0.118),
            ink: Color(red: 0.96, green: 0.96, blue: 0.97),
            mutedInk: Color(red: 0.64, green: 0.65, blue: 0.68),
            accent: Color(red: 0.76, green: 0.66, blue: 0.48),
            isDark: true
        ),
        // 6. Deep Indigo Cloth
        EditorialPalette(
            top: Color(red: 0.141, green: 0.192, blue: 0.267),
            bottom: Color(red: 0.094, green: 0.133, blue: 0.192),
            ink: Color(red: 0.95, green: 0.96, blue: 0.98),
            mutedInk: Color(red: 0.62, green: 0.69, blue: 0.78),
            accent: Color(red: 0.52, green: 0.68, blue: 0.86),
            isDark: true
        )
    ]

    private var palette: EditorialPalette {
        Self.palettes[abs(book.coverSeed) % Self.palettes.count]
    }

    private var monogram: String {
        String(book.title.prefix(1))
    }

    private var coverUIImage: UIImage? {
        guard let url = bookStore.coverImageFileURL(for: book) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 4.5 : 6, style: .continuous)

        ZStack(alignment: .topLeading) {
            if let uiImage = coverUIImage {
                Color.clear
                    .overlay(
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    )
                    .clipShape(shape)

                // Subtle book spine crease over real cover
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: compact ? 3 : 5)
                    Rectangle()
                        .fill(Color.black.opacity(0.18))
                        .frame(width: 0.6)
                    Spacer()
                }
                .clipShape(shape)
            } else {
                shape
                    .fill(
                        LinearGradient(
                            colors: [palette.top, palette.bottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // Delicate bookbinding spine groove
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(palette.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.03))
                        .frame(width: compact ? 4 : 6)
                    Rectangle()
                        .fill(palette.isDark ? Color.black.opacity(0.30) : Color.black.opacity(0.08))
                        .frame(width: 0.6)
                    Spacer()
                }
                .clipShape(shape)

                if compact {
                    VStack(spacing: 3) {
                        Spacer()
                        Text(monogram)
                            .font(.system(size: 19, weight: .semibold, design: .serif))
                            .foregroundColor(palette.ink)
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 12, height: 1.5)
                            .clipShape(Capsule())
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.leading, 3)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 4) {
                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 12, height: 2)
                                .clipShape(Capsule())
                            Spacer()
                            Text(book.format.badgeText)
                                .font(.system(size: 8.5, weight: .medium))
                                .tracking(0.8)
                                .foregroundColor(palette.mutedInk.opacity(0.85))
                        }

                        Text(book.title)
                            .font(.system(size: 13.5, weight: .semibold, design: .serif))
                            .foregroundColor(palette.ink)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .padding(.top, 4)

                        Spacer()

                        Text(book.author)
                            .font(.system(size: 10))
                            .foregroundColor(palette.mutedInk)
                            .lineLimit(1)
                    }
                    .padding(.leading, 13)
                    .padding(.trailing, 9)
                    .padding(.vertical, 10)
                }
            }
        }
        .overlay(
            shape.strokeBorder(
                palette.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08),
                lineWidth: 0.6
            )
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.22 : 0.10), radius: compact ? 4 : 8, x: 0, y: compact ? 2 : 4)
        .aspectRatio(0.68, contentMode: .fit)
    }
}
