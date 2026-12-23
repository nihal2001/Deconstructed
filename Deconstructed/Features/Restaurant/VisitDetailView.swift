import SwiftUI

/// One visit in full. Used for your own visits (editable) and for other people's reviews.
struct VisitDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var visitID: UUID
    /// What was known when the screen opened. Your own visits are then read live.
    var snapshot: Visit
    var author: UserProfile?

    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var showsEarlierRatings = false
    @State private var reportTarget: ReportRequest?

    private struct ReportRequest: Identifiable {
        var target: ReportTarget
        var title: String
        var id: ReportTarget { target }
    }

    private var visit: Visit { model.visits.first { $0.id == visitID } ?? snapshot }
    private var isMine: Bool { visit.userID == model.profile?.id }
    private var place: Place? { model.place(for: visit.restaurantID) }

    private var dishKey: String? {
        Dish.key(cuisine: place?.cuisine, name: place?.name ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if place?.name == nil, let ref = model.restaurants[visit.restaurantID],
                   let error = model.loadError(placeID: ref.providerPlaceID) {
                    ErrorBanner(message: error.localizedDescription,
                                retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                }
                if let revision = visit.activeRevision {
                    if isMine, visit.draftRevision != nil { reratingNotice }
                    breakdown(revision)
                } else if isMine {
                    draftSection
                }
                ordered
                if !visit.notes.isEmpty {
                    Text(visit.notes)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                infoRows
                if isMine { bottomActions }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .ground(.place)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isMine {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Edit visit", systemImage: "pencil") { showEdit = true }.disabled(place == nil)
                        Button("Delete visit", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Label("Visit options", systemImage: "ellipsis")
                    }
                    .tint(Theme.ink)
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Report review", systemImage: "flag") {
                            reportTarget = ReportRequest(target: .visit(visit.id), title: "Report review")
                        }
                        ForEach(Array(visit.photos.enumerated()), id: \.element.id) { index, photo in
                            let title = visit.photos.count == 1 ? "Report photo" : "Report photo \(index + 1)"
                            Button(title, systemImage: "photo") {
                                reportTarget = ReportRequest(target: .photo(photo.id), title: title)
                            }
                        }
                    } label: {
                        Label("Review options", systemImage: "ellipsis")
                    }
                    .tint(Theme.ink)
                }
            }
        }
        .sheet(item: $reportTarget) { request in
            ReportSheet(target: request.target, title: request.title)
        }
        .task(id: model.placeReloadToken) {
            await model.ensurePlace(for: visit.restaurantID)
            await model.ensureDefinitions(for: [visit])
        }
        .sheet(isPresented: $showEdit, onDismiss: {
            // The form can delete the visit too. This page has nothing left to show then.
            if isMine, !model.visits.contains(where: { $0.id == visitID }) { dismiss() }
        }) {
            if let place { LogVisitView(place: place, existing: visit) }
        }
        .confirmationDialog("Delete this visit?", isPresented: $confirmDelete, titleVisibility: .visible) {
            AsyncButton("Delete visit", role: .destructive) {
                try await model.deleteVisit(visit)
                dismiss()
            }
        } message: {
            Text("Its scores, notes and photos are removed and your rankings update. This can't be undone.")
        }
    }

    // MARK: Header

    /// Whose visit, the restaurant as an eyebrow, the date as the title and the total big under
    /// it, with the restaurant's dish in the corner.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let author, !isMine {
                HStack(spacing: 10) {
                    Avatar(profile: author, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(author.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text("@\(author.username)").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                }
                .accessibilityElement(children: .combine)
                .padding(.bottom, 8)
            }
            if let ref = model.restaurants[visit.restaurantID] {
                NavigationLink(value: Route.restaurant(placeID: ref.providerPlaceID)) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(model.displayName(for: visit.restaurantID))
                            .font(.callout)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.leading)
                        if place?.isDemo == true { DemoBadge() }
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.inkSoft)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -8) // a full-height target that sits snug over the title
            }
            Text(dateTitle)
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Visited \(visit.visitedOn.visitFormatted)")
                .accessibilityAddTraits(.isHeader)
            if let revision = visit.activeRevision {
                total(revision).padding(.top, 6)
            }
        }
        .dishCorner(dishKey)
    }

    /// "Dec 7", with the year when it isn't this one.
    private var dateTitle: String {
        let date = visit.visitedOn
        let sameYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        return sameYear
            ? date.formatted(.dateTime.month(.abbreviated).day())
            : date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// The total in big Bricolage with "/10", then the system it was scored with.
    @ViewBuilder
    private func total(_ revision: RatingRevision) -> some View {
        let isCustom = model.systems[revision.systemID].map { !$0.isStandard } ?? false
        let systemName = model.systemName(revision.systemID)
        if let version = model.version(revision.versionID) {
            let showsVersion = version.number > 1 || model.systems[version.systemID]?.currentVersionID != version.id
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(revision.total.map(String.init) ?? "–")
                        .font(.display(size: 112, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text("/\(RankingRules.totalPoints)")
                        .font(.system(.title3, weight: .medium))
                        .foregroundStyle(Theme.inkSoft)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                FlowLayout(spacing: 6, lineSpacing: 4) {
                    Text(systemName).font(.subheadline).foregroundStyle(Theme.inkSoft)
                    if isCustom { Tag(text: "Custom", tone: .saved) }
                    if showsVersion { Tag(text: "v\(version.number)") }
                }
                if revision.total == nil {
                    Text("\(RatingEngine.answeredCount(scores: revision.scores, version: version)) of \(version.criteria.count) criteria scored")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(totalSpoken(revision, version: version, systemName: systemName, isCustom: isCustom,
                                            showsVersion: showsVersion))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ScoreBadge(total: revision.total, systemName: systemName, size: .large, isCustom: isCustom)
                Text("The criteria for this rating aren't available.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private func totalSpoken(_ revision: RatingRevision, version: SystemVersion, systemName: String,
                             isCustom: Bool, showsVersion: Bool) -> String {
        let score = revision.total.map { "\($0) out of \(RankingRules.totalPoints)" }
            ?? "No score yet, \(RatingEngine.answeredCount(scores: revision.scores, version: version)) of \(version.criteria.count) criteria scored"
        return [score, "\(systemName) system", isCustom ? "custom" : nil,
                showsVersion ? "version \(version.number)" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: A finished rating

    /// Each criterion as a tally row, split by rules. Left out when the criteria couldn't be
    /// loaded, which the header already says.
    @ViewBuilder
    private func breakdown(_ revision: RatingRevision) -> some View {
        if let version = model.version(revision.versionID) {
            criteriaRows(version: version, scores: revision.scores, showsDescriptions: true)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("How it adds up")
        }
    }

    private func criteriaRows(version: SystemVersion, scores: [UUID: Int], showsDescriptions: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                RowDivider(inset: 0)
                BreakdownRow(criterion: criterion, score: scores[criterion.id], color: Theme.criterionColor(index),
                             showsDescription: showsDescriptions, slot: index)
                    .padding(.vertical, 12)
                    .frame(minHeight: 50)
            }
            RowDivider(inset: 0)
        }
    }

    private var earlierRatings: some View {
        DisclosureGroup(isExpanded: $showsEarlierRatings) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Kept exactly as they were. Only the current one counts.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                ForEach(visit.supersededRevisions) { revision in
                    RowDivider(inset: 0)
                    EarlierRatingRow(revision: revision)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 14)
        } label: {
            HStack {
                Text("Earlier ratings")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text("\(visit.supersededRevisions.count)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(minHeight: 44)
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Earlier ratings (\(visit.supersededRevisions.count))")
        }
        .tint(Theme.ink)
    }

    // MARK: An unfinished one

    private var draftSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Tag(text: "Draft · not ranked", symbol: "pencil", tone: .warning)
            if let draft = visit.draftRevision {
                Text(model.systemName(draft.systemID)).font(.display(.title3, weight: .bold)).foregroundStyle(Theme.ink)
            }
            Text(draftProgress).font(.subheadline).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let draft = visit.draftRevision, let version = model.version(draft.versionID) {
                criteriaRows(version: version, scores: draft.scores, showsDescriptions: false)
            }
            Button("Finish scoring") { showEdit = true }
                .buttonStyle(.primary)
                .disabled(place == nil)
                .padding(.top, 4)
        }
    }

    private var draftProgress: String {
        let next = "Finish to add it to your rankings."
        guard let draft = visit.draftRevision, let version = model.version(draft.versionID) else { return next }
        let answered = RatingEngine.answeredCount(scores: draft.scores, version: version)
        return "\(answered) of \(version.criteria.count) criteria scored. \(next)"
    }

    private var reratingNotice: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You started re-rating this visit. The score below counts until you submit the new one.")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Finish re-rating") { showEdit = true }
                .buttonStyle(.secondary)
                .disabled(place == nil)
        }
    }

    // MARK: Ordered, photos and the rest

    /// What was ordered: the photos as a strip that scrolls to the screen's edges, then the
    /// dishes by name.
    @ViewBuilder
    private var ordered: some View {
        if !visit.dishes.isEmpty || !visit.photos.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(visit.dishes.isEmpty ? "Photos" : "Ordered")
                if !visit.photos.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(visit.photos) { PhotoThumbnail(photo: $0, size: 140, height: 168) }
                        }
                    }
                    .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
                    .padding(.horizontal, -Theme.margin)
                }
                if !visit.dishes.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(visit.dishes, id: \.self) { Tag(text: $0) }
                    }
                }
            }
        }
    }

    /// Who can read it, the spend, and earlier ratings, as rows split by rules.
    private var infoRows: some View {
        VStack(spacing: 0) {
            RowDivider(inset: 0)
            infoRow("Shared with") {
                HStack(spacing: 5) {
                    Image(systemName: visit.visibility.symbol).imageScale(.small)
                    Text(visit.visibility.title)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Visibility: \(visit.visibility.title)")
            if let spend = visit.spendPerPerson {
                RowDivider(inset: 0)
                infoRow("Spend") {
                    Text("\(spend.formatted(.currency(code: visit.currencyCode))) per person")
                }
                .accessibilityElement(children: .combine)
            }
            if visit.activeRevision != nil, isMine, !visit.supersededRevisions.isEmpty {
                RowDivider(inset: 0)
                earlierRatings
            }
            RowDivider(inset: 0)
        }
    }

    private func infoRow<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            value()
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 44)
        .padding(.vertical, 4)
    }

    /// Delete as quiet warning text, edit as the dark pill.
    private var bottomActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                deleteButton
                Spacer(minLength: 0)
                if visit.isCompleted { editButton.frame(maxWidth: 240) }
            }
            VStack(alignment: .leading, spacing: 8) {
                if visit.isCompleted { editButton }
                deleteButton
            }
        }
    }

    private var editButton: some View {
        Button("Edit visit") { showEdit = true }
            .buttonStyle(.primary)
            .disabled(place == nil)
    }

    private var deleteButton: some View {
        Button {
            confirmDelete = true
        } label: {
            Text("Delete visit")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warning)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
    }
}

/// A superseded rating, kept quieter than the one that counts: no big total and no descriptions.
private struct EarlierRatingRow: View {
    @Environment(AppModel.self) private var model
    var revision: RatingRevision

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    date
                    Spacer(minLength: 12)
                    badge
                }
                VStack(alignment: .leading, spacing: 4) {
                    date
                    badge
                }
            }
            if let version = model.version(revision.versionID) {
                BreakdownList(version: version, scores: revision.scores, showsDescriptions: false)
            } else {
                Text("The criteria for this rating aren't available.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private var date: some View {
        Text("Rated \((revision.completedAt ?? revision.createdAt).visitFormatted)")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.inkSoft)
    }

    private var badge: some View {
        ScoreBadge(total: revision.total, systemName: model.systemName(revision.systemID), size: .compact,
                   isCustom: model.systems[revision.systemID].map { !$0.isStandard } ?? false)
    }
}

struct PhotoThumbnail: View {
    @Environment(AppModel.self) private var model
    var photo: VisitPhoto
    var size: CGFloat = 84
    /// Taller or shorter than it is wide; nil keeps it square.
    var height: CGFloat? = nil
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.fill
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(Theme.inkSoft.opacity(0.6))
            }
        }
        .frame(width: size, height: height ?? size)
        .clipShape(RoundedRectangle(cornerRadius: min(Theme.cornerRadius, size * 0.22), style: .continuous))
        .task(id: photo.id) {
            if let data = await model.photoData(photo) { image = UIImage(data: data) }
        }
        .accessibilityLabel("Photo from this visit")
    }
}
