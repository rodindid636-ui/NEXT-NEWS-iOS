import SwiftUI

struct BookmarksView: View {
    @Environment(AppState.self) private var state
    @State private var selectedArticle: NewsArticle?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if state.bookmarkedArticles.isEmpty {
                        Text(
                            state.preferences.preferredLanguage == .luganda
                                ? "Tewannabaawo mawulire gaterekeddwa. Nyiga 📑 ku mawulire gonna okugakuuma wano."
                                : "No saved bookmarks yet. Tap 📑 on any verified story in the Newsroom to keep it here."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 24)
                    } else {
                        ForEach(state.bookmarkedArticles) { article in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("\(article.verification.emoji) \(article.sourceName)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button {
                                        state.toggleBookmark(article.id)
                                    } label: {
                                        Text(state.preferences.preferredLanguage == .luganda ? "Ggyako" : "Remove")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Color(red: 0.86, green: 0.15, blue: 0.15))
                                    }
                                }

                                Button {
                                    selectedArticle = article
                                } label: {
                                    Text(article.headline.value(for: state.preferences.preferredLanguage))
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                        .multilineTextAlignment(.leading)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(16)
                            .background(Color(red: 0.07, green: 0.08, blue: 0.11))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(state.preferences.preferredLanguage == .luganda ? "🔖 Ebiterekeddwa" : "🔖 Bookmarks")
            .sheet(item: $selectedArticle) { article in
                ArticleDetailSheet(articleID: article.id)
            }
        }
    }
}
