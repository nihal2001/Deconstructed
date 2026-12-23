import SwiftUI

/// A friend's completed visit, flat on the ground between rules. The person, the visit and Save
/// are three separate targets.
struct FeedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var item: FeedItem

    var body: some View {
        let place = loadedPlace
        let hasVisited = place.map { model.hasCompletedVisit(placeID: $0.placeID) } ?? false
        VStack(alignment: .leading, spacing: 12) {
            authorRow
            NavigationLink(value: Route.visit(item.visit, author: item.author)) {
                FeedVisitBlock(visit: item.visit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let place {
                // Save says for itself whether the place is on Want to try; your own score, if
                // you've been, sits beside it.
                FlowLayout(spacing: 12, lineSpacing: 4) {
                    FeedSaveButton(place: place)
                    if hasVisited {
                        PlaceStatusTags(placeID: place.placeID, owner: "You")
                            .frame(minHeight: 44)
                    }
                }
            }
        }
        .padding(.vertical, 16)
        .animation(Motion.pop, value: hasVisited)
    }

    /// Nil until there is more than a coordinate to show, so nothing unnamed can be saved.
    private var loadedPlace: Place? {
        model.place(for: item.visit.restaurantID).flatMap { $0.name == nil ? nil : $0 }
    }

    private var authorRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            NavigationLink(value: Route.user(item.author)) {
                HStack(spacing: 10) {
                    Avatar(profile: item.author, size: 30)
                    Text(item.author.displayName)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    if model.isDemo { DemoBadge(label: "Demo profile, not a real person") }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens profile")
            HStack(spacing: 5) {
                if item.visit.visibility == .followers { FollowersOnlySymbol() }
                Text(item.visit.visitedOn.visitFormatted)
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkSoft)
            .fixedSize()
        }
    }
}

/// Save to Want to try, with its word beside the bookmark. Saved is "on": the bookmark fills and
/// the pen ring circles it.
private struct FeedSaveButton: View {
    @Environment(AppModel.self) private var model
    var place: Place

    var body: some View {
        let isSaved = model.isSaved(placeID: place.placeID)
        AsyncButton {
            try await model.setSaved(place, saved: !isSaved)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .penRing(isSaved, inset: EdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2))
                    .symbolEffect(.bounce, value: isSaved)
                Text(isSaved ? "Saved" : "Want to try")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .animation(Motion.pop, value: isSaved)
        }
        .buttonStyle(.squish)
        .accessibilityLabel(isSaved ? "Remove from Want to try" : "Save to Want to try")
    }
}

private struct FollowersOnlySymbol: View {
    var body: some View {
        Image(systemName: Visibility.followers.symbol).accessibilityLabel("Shared with followers")
    }
}

// MARK: - The visit in the feed

/// A friend's visit as the feed shows it: their photo with the score beside it, then the place,
/// their note and any credit. Without a photo, the place and the note take the photo's side.
struct FeedVisitBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var visit: Visit

    private var text: VisitText { VisitText(model: model, visit: visit) }
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let text = text
        VStack(alignment: .leading, spacing: 12) {
            if visit.photos.isEmpty, !isLargeText {
                // The same halves as a card with a photo, so scores line up down the feed.
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        placeLines(text)
                        note(lines: 6)
                    }
                    // The lines keep their own heights instead of sharing out the row's.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8) // the name's cap height meets the big number's
                    .frame(maxWidth: .infinity, alignment: .leading)
                    score(text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                scoreArea(text)
                placeLines(text)
                note(lines: 3)
            }
            if let attribution = text.attribution {
                Text(attribution).font(.caption).foregroundStyle(Theme.inkSoft)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken(showsDate: false))
        .task(id: model.placeReloadToken) { await model.ensurePlace(for: visit.restaurantID) }
    }

    @ViewBuilder
    private func note(lines: Int) -> some View {
        if !visit.notes.isBlank {
            Text(visit.notes).font(.subheadline).foregroundStyle(Theme.ink).lineLimit(lines)
        }
    }

    /// The photo takes half the width with the score beside it; at the largest text sizes they stack.
    @ViewBuilder
    private func scoreArea(_ text: VisitText) -> some View {
        let photo = visit.photos.first
        if isLargeText {
            VStack(alignment: .leading, spacing: 12) {
                if let photo {
                    // The whole width of the screen.
                    OwnVisitPhoto(photo: photo, cornerRadius: Theme.cornerRadius, points: 380)
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                }
                score(text)
            }
        } else if let photo {
            HStack(alignment: .top, spacing: 14) {
                // Half the width, at 0.9 wide to 1 tall: about 190pt at its tallest.
                OwnVisitPhoto(photo: photo, cornerRadius: Theme.cornerRadius, points: 190)
                    .aspectRatio(0.9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                score(text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            score(text)
        }
    }

    @ViewBuilder
    private func score(_ text: VisitText) -> some View {
        if let revision = text.revision {
            VStack(alignment: .leading, spacing: 10) {
                total(revision, text)
                criteria(revision, text)
            }
        } else {
            unavailable
        }
    }

    /// "9/10 General": the system's name always travels with the number.
    private func total(_ revision: RatingRevision, _ text: VisitText) -> some View {
        let number = HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(revision.total.map(String.init) ?? "–")
                .font(.display(size: 52, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
            Text("/\(RankingRules.totalPoints)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.inkSoft)
        }
        .monospacedDigit()
        .fixedSize()
        let system = VStack(alignment: .leading, spacing: 0) {
            Text(text.systemName).lineLimit(2)
            if !text.systemSuffix.isEmpty { Text(text.systemSuffix) }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Theme.inkSoft)
        // Beside the number when it fits, under it when the name is long.
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                number
                system.fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                number
                system
            }
        }
    }

    /// One tally per criterion, with the level the friend picked beside it. The labels share a
    /// column; when they can't fit beside the widest tally, each goes under its own.
    @ViewBuilder
    private func criteria(_ revision: RatingRevision, _ text: VisitText) -> some View {
        if let version = text.version {
            let rows = Array(version.criteria.enumerated())
            ViewThatFits(in: .horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                    ForEach(rows, id: \.element.id) { index, criterion in
                        GridRow {
                            tally(criterion, index: index, revision: revision)
                            levelLabel(criterion, revision: revision).fixedSize()
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows, id: \.element.id) { index, criterion in
                        VStack(alignment: .leading, spacing: 2) {
                            tally(criterion, index: index, revision: revision)
                            levelLabel(criterion, revision: revision)
                        }
                    }
                }
            }
        } else {
            unavailable
        }
    }

    private func tally(_ criterion: Criterion, index: Int, revision: RatingRevision) -> some View {
        TallyRow(points: revision.scores[criterion.id], max: criterion.maxPoints,
                 color: Theme.criterionColor(index), slot: index)
    }

    private func levelLabel(_ criterion: Criterion, revision: RatingRevision) -> some View {
        let label = revision.scores[criterion.id].map { score in
            criterion.level(for: score)?.displayLabel ?? (score == 1 ? "1 point" : "\(score) points")
        } ?? "Not scored"
        return Text(label)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .lineLimit(2)
    }

    private var unavailable: some View {
        Text("The criteria for this rating aren't available.").font(.footnote).foregroundStyle(Theme.inkSoft)
    }

    private func placeLines(_ text: VisitText) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            let isHalf = visit.photos.isEmpty && !isLargeText
            // In half the width the badge goes under the name, which needs the whole line.
            let title = isHalf ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            title {
                PlaceName(model.displayName(for: visit.restaurantID), sizes: [24, 20, 17], relativeTo: .title2,
                          lines: isHalf ? 3 : 2)
                    .redacted(reason: model.isLoadingName(of: visit.restaurantID) ? .placeholder : [])
                if text.place?.isDemo == true { DemoBadge() }
            }
            if let subtitle = text.place?.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.inkSoft)
                    .lineLimit(isLargeText ? nil : isHalf ? 2 : 1)
            }
        }
    }
}

// MARK: - A visit as a row

/// A visit in a list of someone's visits: photo, place, day and system, the tally, and the
/// total big and bare on the right.
struct VisitRowBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var visit: Visit

    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let text = VisitText(model: model, visit: visit)
        let photo = visit.photos.first
        Group {
            if isLargeText {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 12) {
                        if let photo { OwnVisitPhoto(photo: photo, points: 64).frame(width: 64, height: 64) }
                        Spacer(minLength: 8)
                        total(text)
                    }
                    details(text)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    if let photo { OwnVisitPhoto(photo: photo, points: 72).frame(width: 72, height: 72) }
                    details(text)
                    total(text)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken(showsDate: true))
        .task(id: model.placeReloadToken) { await model.ensurePlace(for: visit.restaurantID) }
    }

    private func details(_ text: VisitText) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                PlaceName(model.displayName(for: visit.restaurantID), sizes: [20, 17], relativeTo: .title3)
                    .redacted(reason: model.isLoadingName(of: visit.restaurantID) ? .placeholder : [])
                if text.place?.isDemo == true { DemoBadge() }
            }
            // "Dec 13 · General", then the place itself.
            HStack(spacing: 5) {
                if visit.visibility == .followers { FollowersOnlySymbol().imageScale(.small) }
                Text(([text.shortDate] + (text.revision == nil ? [] : [text.systemName, text.systemSuffix]))
                    .filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkSoft)
            if let subtitle = text.place?.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.footnote).foregroundStyle(Theme.inkSoft).lineLimit(isLargeText ? nil : 1)
            }
            if let revision = text.revision, let version = text.version {
                ScoreBar(version: version, scores: revision.scores).padding(.top, 3)
            } else if text.revision != nil {
                Text("The criteria for this rating aren't available.").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            if !visit.notes.isBlank {
                Text(visit.notes).font(.subheadline).foregroundStyle(Theme.inkSoft).lineLimit(2).padding(.top, 2)
            }
            if let attribution = text.attribution {
                Text(attribution).font(.caption).foregroundStyle(Theme.inkSoft)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func total(_ text: VisitText) -> some View {
        if let revision = text.revision {
            Text(revision.total.map(String.init) ?? "–")
                .font(.display(size: 44, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(minWidth: 34, alignment: .trailing)
        }
    }
}

// MARK: - Words about a visit

/// What a visit's views say about it, worked out once: the place, the system and the spoken label.
@MainActor
private struct VisitText {
    let model: AppModel
    let visit: Visit

    var place: Place? { model.place(for: visit.restaurantID) }
    var revision: RatingRevision? { visit.activeRevision }
    var version: SystemVersion? { revision.flatMap { model.versions[$0.versionID] } }
    var systemName: String { revision.map { model.systemName($0.systemID) } ?? "" }

    var shortDate: String { visit.visitedOn.formatted(.dateTime.day().month(.abbreviated)) }

    var attribution: String? {
        place?.thirdPartyAttribution.flatMap { $0.isBlank ? nil : $0 }
    }

    var isCustom: Bool {
        revision.flatMap { model.systems[$0.systemID] }.map { !$0.isStandard } ?? false
    }

    /// The version's number, when it isn't simply the first and current one.
    var notableVersion: Int? {
        guard let version else { return nil }
        let isCurrent = model.systems[version.systemID]?.currentVersionID == version.id
        return version.number > 1 || !isCurrent ? version.number : nil
    }

    var systemSuffix: String {
        [isCustom ? "custom" : nil, notableVersion.map { "v\($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    func spoken(showsDate: Bool) -> String {
        var parts = [model.displayName(for: visit.restaurantID)]
        if place?.isDemo == true { parts.append("demo data, not a real restaurant") }
        if let subtitle = place?.subtitle, !subtitle.isEmpty { parts.append(subtitle) }
        if showsDate {
            parts.append(shortDate)
            if visit.visibility == .followers { parts.append("shared with followers") }
        }
        var sentences = [parts.joined(separator: ", ")]
        if let revision {
            let score = revision.total.map { "\($0) out of \(RankingRules.totalPoints)" } ?? "No score"
            sentences.append([score, "\(model.systemName(revision.systemID)) system", isCustom ? "custom" : nil,
                              notableVersion.map { "version \($0)" }].compactMap { $0 }.joined(separator: ", "))
            sentences.append(version.map { spokenCriteria($0, revision: revision) }
                ?? "The criteria for this rating aren't available")
        }
        if !visit.notes.isBlank { sentences.append(visit.notes) }
        if let attribution { sentences.append(attribution) }
        return sentences.joined(separator: ". ")
    }

    /// Each criterion's points, and the level picked where it has a name.
    private func spokenCriteria(_ version: SystemVersion, revision: RatingRevision) -> String {
        version.criteria.map { criterion in
            guard let score = revision.scores[criterion.id] else { return "\(criterion.name) not scored" }
            let label = criterion.level(for: score).map(\.label).flatMap { $0.isBlank ? nil : $0 }
            return "\(criterion.name) \(score) of \(criterion.maxPoints)\(label.map { ", \($0)" } ?? "")"
        }.joined(separator: ", ")
    }
}
