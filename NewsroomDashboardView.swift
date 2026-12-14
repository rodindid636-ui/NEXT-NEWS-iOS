import SwiftUI

struct NewsroomDashboardView: View {
    @Environment(AppState.self) private var state
    @State private var selectedArticle: NewsArticle?

    var body: some View {
        @Bindable var bindableState = state

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    dashboardMetricsRow
                    languageSwitcher
                    categoryStrip

                    if let banner = state.statusBanner {
                        Text("⚠️ \(banner)")
                            .font(.caption)
                            .foregroundStyle(Color(red: 0.99, green: 0.65, blue: 0.65))
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.12, green: 0.08, blue: 0.09))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if state.isLoadingNews {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(
                                state.preferences.preferredLanguage == .luganda
                                    ? "Okunoonya amawulire amakakafu..."
                                    : "Discovering verified Uganda & World news..."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        .padding(12)
                    }

                    ForEach(state.filteredArticles) { article in
                        articleCard(article)
                    }
                }
                .padding(16)
            }
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(state.preferences.preferredLanguage == .luganda ? "📰 AMAWULIRE" : "📰 NEXT NEWS")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await state.refreshNews() }
                    } label: {
                        Text(state.preferences.preferredLanguage == .luganda ? "🔄 Amapya" : "🔄 Live")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .searchable(
                text: $bindableState.searchQuery,
                prompt: state.preferences.preferredLanguage == .luganda
                    ? "Noonya amawulire..."
                    : "Search headlines, sources..."
            )
            .refreshable {
                await state.refreshNews()
            }
            .sheet(item: $selectedArticle) { article in
                ArticleDetailSheet(articleID: article.id)
            }
        }
    }

    private var dashboardMetricsRow: some View {
        let confirmedCount = state.articles.filter { $0.verification == .confirmedFact }.count
        let savedCount = state.bookmarkedIDs.count
        let pendingDrafts = state.drafts.filter { $0.publishState != .publishedWithApproval }.count
        let isLg = state.preferences.preferredLanguage == .luganda

        return HStack(spacing: 10) {
            metricBox(title: isLg ? "Amakakafu" : "Confirmed", value: "\(confirmedCount)")
            metricBox(title: isLg ? "Ebiterekeddwa" : "Saved", value: "\(savedCount)")
            metricBox(title: isLg ? "Entegeka" : "Drafts", value: "\(pendingDrafts)")
        }
    }

    private func metricBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(red: 0.07, green: 0.08, blue: 0.11))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var languageSwitcher: some View {
        HStack(spacing: 8) {
            Text("🌐")
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    state.preferences.preferredLanguage = lang
                    state.savePreferences()
                } label: {
                    Text(lang.shortLabel)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            state.preferences.preferredLanguage == lang
                                ? Color(red: 0.86, green: 0.15, blue: 0.15)
                                : Color(red: 0.10, green: 0.12, blue: 0.15)
                        )
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            Spacer()
        }
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NewsCategory.allCases) { cat in
                    Button {
                        state.selectedCategory = cat
                    } label: {
                        Text("\(cat.emoji) \(cat.title(for: state.preferences.preferredLanguage))")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                state.selectedCategory == cat
                                    ? Color(red: 0.17, green: 0.20, blue: 0.25)
                                    : Color(red: 0.07, green: 0.08, blue: 0.11)
                            )
                            .foregroundStyle(.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    private func articleCard(_ article: NewsArticle) -> some View {
        let isSaved = state.bookmarkedIDs.contains(article.id)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(article.verification.emoji)
                Text(article.verification.label.value(for: state.preferences.preferredLanguage))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        article.verification == .confirmedFact
                            ? Color(red: 0.06, green: 0.73, blue: 0.51)
                            : Color(red: 0.96, green: 0.62, blue: 0.04)
                    )
                Text("·")
                    .foregroundStyle(.secondary)
                Text(article.sourceName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    state.toggleBookmark(article.id)
                } label: {
                    Text(isSaved ? "🔖" : "📑")
                        .font(.subheadline)
                }
            }

            Button {
                selectedArticle = article
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(article.headline.value(for: state.preferences.preferredLanguage))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)

                    Text(article.summary.value(for: state.preferences.preferredLanguage))
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.74))
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color(red: 0.07, green: 0.08, blue: 0.11))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct ArticleDetailSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let articleID: String

    @State private var commentText = ""
    @State private var commentStatus: String?
    @State private var isSubmittingComment = false

    private var article: NewsArticle? {
        state.articles.first { $0.id == articleID }
    }

    var body: some View {
        let isLg = state.preferences.preferredLanguage == .luganda

        NavigationStack {
            if let article {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("\(article.verification.emoji) \(article.verification.label.value(for: state.preferences.preferredLanguage)) · \(article.sourceName)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                state.toggleBookmark(article.id)
                            } label: {
                                Text(
                                    state.bookmarkedIDs.contains(article.id)
                                        ? (isLg ? "🔖 Kiterekeddwa" : "🔖 Saved")
                                        : (isLg ? "📑 Tereka" : "📑 Save")
                                )
                                .font(.caption.weight(.semibold))
                            }
                        }

                        Text(article.headline.en)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text(article.body.en)
                            .font(.body)
                            .foregroundStyle(Color(white: 0.85))

                        Divider()

                        Text(article.headline.lg)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text(article.body.lg)
                            .font(.body)
                            .foregroundStyle(Color(white: 0.85))

                        if let url = URL(string: article.sourceURL) {
                            Link(isLg ? "🔗 Laba Ensibuko Entongole" : "🔗 View Original Source", destination: url)
                                .font(.caption.weight(.semibold))
                        }

                        HStack(spacing: 12) {
                            Button {
                                Task {
                                    await state.createDraft(from: article, platform: .tiktok)
                                    dismiss()
                                }
                            } label: {
                                Text(isLg ? "🎵 Tegeka TikTok" : "🎵 Draft TikTok")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(red: 0.12, green: 0.14, blue: 0.18))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            Button {
                                Task {
                                    await state.createDraft(from: article, platform: .facebook)
                                    dismiss()
                                }
                            } label: {
                                Text(isLg ? "📘 Tegeka Facebook" : "📘 Draft Facebook")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(red: 0.12, green: 0.14, blue: 0.18))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        Divider()

                        Text(isLg ? "💬 Ebirowoozo (EN ↔ Luganda)" : "💬 Comments (EN ↔ Luganda)")
                            .font(.headline)

                        HStack(spacing: 8) {
                            TextField(
                                isLg ? "Wandiika mu Luganda oba Olungereza..." : "Write in English or Luganda...",
                                text: $commentText
                            )
                            .textFieldStyle(.roundedBorder)
                            Button(isSubmittingComment ? "..." : (isLg ? "Weereza" : "Post")) {
                                let clean = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !clean.isEmpty, !isSubmittingComment else { return }
                                guard state.preferences.externalAIEnabled else {
                                    commentStatus = isLg
                                        ? "Kkiriza AI ey'ebweru mu Obukuumi okukyusa n'okukebera ebirowoozo."
                                        : "Enable External AI in Privacy Settings to translate and moderate comments."
                                    return
                                }
                                isSubmittingComment = true
                                Task {
                                    defer { isSubmittingComment = false }
                                    commentStatus = nil
                                    do {
                                        let res = try await state.newsService.moderateAndTranslateComment(clean)
                                        if res.isFlagged {
                                            commentStatus = isLg
                                                ? "Ekigambo kino kigaaniddwa: \(res.moderationReason ?? "Ebirimu obulabe")"
                                                : "Blocked by moderation: \(res.moderationReason ?? "Harmful content")"
                                            return
                                        }
                                        state.addComment(
                                            to: article.id,
                                            comment: ArticleComment(
                                                id: UUID().uuidString,
                                                author: "Reader",
                                                originalLanguage: res.detectedLanguage,
                                                text: BilingualText(en: res.en, lg: res.lg),
                                                createdAt: Date(),
                                                isFlagged: false,
                                                moderationReason: nil
                                            )
                                        )
                                        commentText = ""
                                    } catch let serviceErr as NewsServiceError {
                                        commentStatus = serviceErr.localizedMessage(for: state.preferences.preferredLanguage)
                                    } catch {
                                        commentStatus = error.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        if let commentStatus {
                            Text("⚠️ \(commentStatus)")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }

                        ForEach(article.comments) { c in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("\(c.author) · \(c.originalLanguage.uppercased())")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button(
                                        c.isFlagged
                                            ? (isLg ? "🛡️ Kikwekeddwa" : "🛡️ Hidden")
                                            : (isLg ? "🚩 Loopa" : "🚩 Report")
                                    ) {
                                        state.toggleCommentFlag(articleID: article.id, commentID: c.id)
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                Text(
                                    c.isFlagged
                                        ? (isLg ? "Ekirowoozo kikwekeddwa nga kikeberebwa." : "Comment hidden pending review.")
                                        : c.text.value(for: state.preferences.preferredLanguage)
                                )
                                .font(.subheadline)
                                .foregroundStyle(c.isFlagged ? .secondary : .white)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(16)
                }
                .background(Color(red: 0.035, green: 0.043, blue: 0.055))
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(isLg ? "Kiggale" : "Done") { dismiss() }
                    }
                }
            }
        }
    }
}
