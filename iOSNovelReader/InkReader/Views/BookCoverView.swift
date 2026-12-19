import SwiftUI

struct BookCoverView: View {
    let book: Book

    private static let palettes: [(Color, Color)] = [
        (Color(red: 0.22, green: 0.30, blue: 0.38), Color(red: 0.13, green: 0.18, blue: 0.24)),
        (Color(red: 0.42, green: 0.29, blue: 0.24), Color(red: 0.26, green: 0.17, blue: 0.14)),
        (Color(red: 0.24, green: 0.36, blue: 0.31), Color(red: 0.15, green: 0.23, blue: 0.19)),
        (Color(red: 0.36, green: 0.28, blue: 0.40), Color(red: 0.22, green: 0.16, blue: 0.26)),
        (Color(red: 0.45, green: 0.36, blue: 0.22), Color(red: 0.29, green: 0.22, blue: 0.13)),
        (Color(red: 0.25, green: 0.27, blue: 0.30), Color(red: 0.14, green: 0.15, blue: 0.18))
    ]

    private var gradientColors: [Color] {
        let pair = Self.palettes[abs(book.coverSeed) % Self.palettes.count]
        return [pair.0, pair.1]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(0.16), radius: 5, x: 0, y: 3)

            // Subtle book spine crease
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 6)
                Rectangle()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: 1.5)
                Spacer()
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(book.format.badgeText)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.18))
                        .clipShape(Capsule())
                    Spacer()
                }

                Text(book.title)
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundColor(.white)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 2)

                Spacer()

                Text(book.author)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(.leading, 13)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
        }
        .aspectRatio(0.72, contentMode: .fit)
    }
}
