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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if place?.name == nil, let ref = model.restaurants[visit.restaurantID],
                   let error = model.loadError(placeID: ref.providerPlaceID) {
                    ErrorBanner(message: error.localizedDescription,
                                retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                }
                if let revision = visit.activeRevision {
                    if isMine, visit.draftRevision != nil { reratingCard }
                    verdict(revision)
                    photos
                    breakdown(revision)
                    if isMine, !visit.supersededRevisions.isEmpty { earlierRatings }
                } else {
                    if isMine { draftCard }
                    if hasDetails { details.card() }
                    photos
                }
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isMine {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Edit visit", systemImage: "pencil") { showEdit = true }.disabled(place == nil)
                        Button("Delete visit", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Label("Visit options", systemImage: "ellipsis.circle")
                    }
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
                        Label("Review options", systemImage: "ellipsis.circle")
                    }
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let author, !isMine {
                HStack(spacing: 10) {
                    Avatar(profile: author, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(author.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text("@\(author.username)").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                }
            }
            if let ref = model.restaurants[visit.restaurantID] {
                NavigationLink(value: Route.restaurant(placeID: ref.providerPlaceID)) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(model.displayName(for: visit.restaurantID))
                            .font(.display(.title, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                        if place?.isDemo == true { DemoBadge() }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.inkSoft)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            dateAndVisibility
        }
    }

    private var dateAndVisibility: some View {
        FlowLayout(spacing: 6, lineSpacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "calendar").imageScale(.small)
                Text(visit.visitedOn.visitFormatted)
            }
            Text("·")
            HStack(spacing: 4) {
                Image(systemName: visit.visibility.symbol).imageScale(.small)
                Text(visit.visibility.title)
            }
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkSoft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Visited \(visit.visitedOn.visitFormatted). Visibility: \(visit.visibility.title)")
    }

    // MARK: A finished rating

    /// The score with the person's own words, before the working behind it.
    private func verdict(_ revision: RatingRevision) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            RatingSummary(revision: revision, size: .large, showsBreakdown: false)
            if hasDetails {
                RowDivider(inset: 0)
                details
            }
        }
        .card()
    }

    /// Left out when the criteria couldn't be loaded, which the card above already says.
    @ViewBuilder
    private func breakdown(_ revision: RatingRevision) -> some View {
        if let version = model.version(revision.versionID) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("How it adds up")
                BreakdownList(version: version, scores: revision.scores).card()
            }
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
            .padding(.bottom, 12)
        } label: {
            Text("Earlier ratings (\(visit.supersededRevisions.count))")
                .font(.display(.headline))
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 44)
        }
        .tint(Theme.inkSoft)
        .padding(.horizontal, Theme.spacing)
        .padding(.vertical, 4)
        .card(padding: 0)
    }

    // MARK: An unfinished one

    private var draftCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tag(text: "Draft · not ranked", symbol: "pencil", tone: .warning)
            if let draft = visit.draftRevision {
                Text(model.systemName(draft.systemID)).font(.display(.headline)).foregroundStyle(Theme.ink)
            }
            Text(draftProgress).font(.subheadline).foregroundStyle(Theme.ink)
            if let draft = visit.draftRevision, let version = model.version(draft.versionID) {
                BreakdownList(version: version, scores: draft.scores, showsDescriptions: false)
            }
            Button("Finish scoring") { showEdit = true }
                .buttonStyle(.primary)
                .disabled(place == nil)
        }
        .card()
    }

    private var draftProgress: String {
        let next = "Finish to add it to your rankings."
        guard let draft = visit.draftRevision, let version = model.version(draft.versionID) else { return next }
        let answered = RatingEngine.answeredCount(scores: draft.scores, version: version)
        return "\(answered) of \(version.criteria.count) criteria scored. \(next)"
    }

    private var reratingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You started re-rating this visit. The score below counts until you submit the new one.")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
            Button("Finish re-rating") { showEdit = true }
                .buttonStyle(.secondary)
                .disabled(place == nil)
        }
        .card()
    }

    // MARK: Notes and photos

    private var hasDetails: Bool {
        !visit.notes.isEmpty || !visit.dishes.isEmpty || visit.spendPerPerson != nil
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !visit.notes.isEmpty {
                Text(visit.notes).font(.body).foregroundStyle(Theme.ink)
            }
            if !visit.dishes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ordered").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    FlowLayout(spacing: 6) {
                        ForEach(visit.dishes, id: \.self) { Tag(text: $0) }
                    }
                }
            }
            if let spend = visit.spendPerPerson {
                LabeledRow(symbol: "banknote",
                           text: "\(spend.formatted(.currency(code: visit.currencyCode))) per person")
            }
        }
    }

    /// A strip that scrolls to the edges of the screen.
    @ViewBuilder
    private var photos: some View {
        if !visit.photos.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(visit.photos) { PhotoThumbnail(photo: $0, size: 150) }
                }
            }
            .contentMargins(.horizontal, Theme.spacing, for: .scrollContent)
            .padding(.horizontal, -Theme.spacing)
        }
    }
}

/// A superseded rating, kept quieter than the one that counts: no ring and no descriptions.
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
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.fill
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .task(id: photo.id) {
            if let data = await model.photoData(photo) { image = UIImage(data: data) }
        }
        .accessibilityLabel("Photo from this visit")
    }
}
