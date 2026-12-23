import SwiftUI

/// Personal rankings. One system and version at a time by default, because totals from
/// different rubrics measure different things.
struct RankingsView: View {
    @Environment(AppModel.self) private var model

    private enum Choice: Hashable {
        case all
        case system(UUID)
    }

    @State private var choice: Choice?
    @State private var versionOverride: UUID?
    @State private var cuisine: String?
    @State private var area: String?
    @State private var path = NavigationPath()
    @State private var showInfo = false
    @State private var showPicker = false
    /// What was chosen in the picker, acted on once it has closed so two sheets never overlap.
    @State private var pickerChoice: LogPlacePicker.Choice?
    @State private var logRequest: LogRequest?

    // MARK: Derived state

    /// Systems worth offering: anything selectable, plus archived ones that still hold ratings.
    private var systemOptions: [RankingSystem] {
        model.mySystems.filter { $0.currentVersionID != nil && (!model.isArchived($0) || model.hasRatings($0)) }
    }

    private var resolvedChoice: Choice {
        if let choice { return choice }
        return model.defaultSystem.map { .system($0.id) } ?? .all
    }

    private var selectedSystem: RankingSystem? {
        if case .system(let id) = resolvedChoice { return model.systems[id] }
        return nil
    }

    /// Versions of the selected system that have at least one of your ratings, plus the current one.
    private var versionOptions: [SystemVersion] {
        guard let system = selectedSystem else { return [] }
        let used = Set(model.visits.compactMap(\.activeRevision).filter { $0.systemID == system.id }.map(\.versionID))
        return model.versions(of: system.id).filter { used.contains($0.id) || $0.id == system.currentVersionID }
    }

    private var selectedVersion: SystemVersion? {
        versionOptions.first { $0.id == versionOverride } ?? versionOptions.first { $0.id == selectedSystem?.currentVersionID }
            ?? versionOptions.first
    }

    private var scope: SystemScope {
        if let system = selectedSystem, let version = selectedVersion {
            return .version(systemID: system.id, versionID: version.id)
        }
        return .allSystems
    }

    private var unfiltered: [RankedRestaurant] { model.ranked(scope: scope) }

    private var isFiltered: Bool { cuisine != nil || area != nil }

    /// Ranks run within the filtered places, which the count line says.
    private func filtered(_ all: [RankedRestaurant]) -> [RankedRestaurant] {
        guard isFiltered else { return all }
        let allowed = Set(all.map(\.restaurantID).filter { id in
            let place = model.place(for: id)
            return (cuisine == nil || place?.cuisine == cuisine) && (area == nil || place?.area == area)
        })
        return RankingEngine.rank(visits: model.visits.filter { allowed.contains($0.restaurantID) }, scope: scope) {
            model.place(for: $0)?.name ?? ""
        }
    }

    private func values(_ field: KeyPath<Place, String?>, in entries: [RankedRestaurant]) -> [String] {
        Array(Set(entries.compactMap { model.place(for: $0.restaurantID)?[keyPath: field] })).sorted()
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                content
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 8)
                    .padding(.bottom, Theme.spacing)
                    // Between the title and "Log a visit".
                    .background(alignment: .top) { TitleStickers(set: .rankings, size: 66, trailing: 62, top: 4) }
                    .background(alignment: .top) { TitleShapes() }
                    .stickersBelow(.rankings)
            }
            .screenBackground()
            // The title is set big in the page, with "Log a visit" beside it, so the bar is hidden
            // here. The title still names the screen for the Back button of anything pushed.
            .navigationTitle("Rankings")
            .toolbar(.hidden, for: .navigationBar)
            .appRoutes()
            .onChange(of: model.tabToReset, initial: true) { _, tab in
                guard tab == .rankings else { return }
                path = NavigationPath()
                model.tabToReset = nil
            }
            .onChange(of: scope) { dropStaleFilters() }
            .task(id: "\(model.visits.count)-\(model.placeReloadToken)") {
                // Names are needed for the list and for A–Z order inside ties.
                for id in model.visitedRestaurantIDs.union(model.draftVisits.map(\.restaurantID)) {
                    guard !Task.isCancelled else { return }
                    await model.ensurePlace(for: id)
                }
            }
        }
        .sheet(isPresented: $showPicker, onDismiss: followPickerChoice) {
            LogPlacePicker { pickerChoice = $0 }
        }
        .sheet(item: $logRequest) { request in
            LogVisitView(place: request.place, existing: request.existing)
        }
        .sheet(isPresented: $showInfo) {
            RankingInfoSheet(isAllSystems: scope == .allSystems, hasVersions: versionOptions.count > 1)
        }
    }

    private var content: some View {
        let all = unfiltered
        let shown = filtered(all)
        let drafts = model.draftVisits
        return VStack(alignment: .leading, spacing: 0) {
            TabTitleRow(title: "Rankings") {
                TabGlyphButton(title: "Log a visit", symbol: "square.and.pencil") { showPicker = true }
            }
            scopeBlock
            if let error = model.placeLoadError {
                ErrorBanner(message: error.localizedDescription,
                            retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                    .padding(.top, 14)
            }
            RowDivider(inset: 0).padding(.top, 14)
            if !drafts.isEmpty {
                DraftsCard(drafts: drafts, onResume: { logRequest = $0 },
                           onView: { path.append(Route.visit($0, author: nil)) })
                RowDivider(inset: 0)
            }
            if all.count > 1 || isFiltered { filters(for: all) }
            if shown.isEmpty {
                emptyState(all: all).multilineTextAlignment(.center).padding(.top, 8)
            } else {
                rankedList(shown, of: all.count)
            }
            if !shown.isEmpty || !drafts.isEmpty {
                ProviderAttribution(isDemo: model.isDemo,
                                    thirdParty: model.thirdPartyCredits(
                                        for: shown.map(\.restaurantID) + drafts.map(\.restaurantID)))
                    .padding(.top, 20)
            }
        }
    }

    // MARK: Actions

    private func followPickerChoice() {
        switch pickerChoice {
        case .log(let request): logRequest = request
        case .search: model.openRoot(of: .discover)
        case nil: break
        }
        pickerChoice = nil
    }

    private func clearFilters() {
        withAnimation(Motion.pop) {
            cuisine = nil
            area = nil
        }
    }

    /// A filter the newly chosen system has no places for would empty the list unexplained.
    private func dropStaleFilters() {
        let all = unfiltered
        if let cuisine, !values(\.cuisine, in: all).contains(cuisine) { self.cuisine = nil }
        if let area, !values(\.area, in: all).contains(area) { self.area = nil }
    }

    // MARK: Scope

    /// Which system the list ranks by, flat under the title: the system as a menu, the rules
    /// one tap away, and the system's ten points as a tally.
    private var scopeBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                scopeMenu
                Spacer(minLength: 0)
                Button { showInfo = true } label: {
                    Image(systemName: "info.circle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
                .accessibilityLabel("How this ranking works")
                .padding(.trailing, -10) // lines the glyph up with the margin, not its target
            }
            .padding(.vertical, -6)

            if let version = selectedVersion {
                AllocationStrip(criteria: version.criteria)
            } else {
                Text("Scores from different systems aren't directly comparable.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private var scopeMenu: some View {
        Menu {
            Picker("System", selection: Binding(get: { resolvedChoice }, set: { newValue in
                choice = newValue
                versionOverride = nil
            })) {
                ForEach(systemOptions) { system in
                    Text(model.isArchived(system) ? "\(system.name) (archived)" : system.name).tag(Choice.system(system.id))
                }
                Text("All systems").tag(Choice.all)
            }
            .pickerStyle(.inline)
            if versionOptions.count > 1, let version = selectedVersion {
                Picker("Version", selection: Binding(get: { version.id }, set: { versionOverride = $0 })) {
                    ForEach(versionOptions) { option in
                        Text("Version \(option.number)\(option.id == selectedSystem?.currentVersionID ? " · current" : "")")
                            .tag(option.id)
                    }
                }
                .pickerStyle(.inline)
            }
            Divider()
            Button("Manage ranking systems", systemImage: "slider.horizontal.3") {
                path.append(Route.rankingSystems)
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(selectedSystem?.name ?? "All systems")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                if let number = shownVersionNumber {
                    Text("· v\(number)").font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize()
                }
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Ranking system: \(selectedSystem?.name ?? "All systems")\(shownVersionNumber.map { ", version \($0)" } ?? "")")
    }

    /// Set only when there is more than one version to tell apart.
    private var shownVersionNumber: Int? {
        versionOptions.count > 1 ? selectedVersion?.number : nil
    }

    // MARK: List

    @ViewBuilder
    private func filters(for all: [RankedRestaurant]) -> some View {
        // A filter with one value can't narrow anything, so it only shows while it is on.
        let cuisines = values(\.cuisine, in: all), areas = values(\.area, in: all)
        let showsCuisine = cuisines.count > 1 || cuisine != nil
        let showsArea = areas.count > 1 || area != nil
        if showsCuisine || showsArea {
            ChipRow {
                if showsCuisine { FilterMenu(title: "Cuisine", options: cuisines, selection: $cuisine) }
                if showsArea { FilterMenu(title: "Area", options: areas, selection: $area) }
                if isFiltered { clearButton }
            }
            .padding(.vertical, 10)
        }
    }

    private var clearButton: some View {
        Button(action: clearFilters) {
            Text("Clear")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityLabel("Clear filters")
    }

    private func rankedList(_ entries: [RankedRestaurant], of total: Int) -> some View {
        let showsSystem = scope == .allSystems
        // Only places the app knows can be opened, so only those get a row (and a rule).
        let rows = entries.compactMap { entry in model.restaurants[entry.restaurantID].map { (entry, $0) } }
        // Lazy, so each row's photo loads only as it scrolls into view.
        return LazyVStack(alignment: .leading, spacing: 0) {
            // Ranks restart inside a filter, so that is said here. An unfiltered list needs no caption.
            if isFiltered {
                Text(countLine(shown: entries.count, of: total))
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
                    .padding(.top, 4)
            }
            ForEach(Array(rows.enumerated()), id: \.element.0.id) { index, row in
                VStack(alignment: .leading, spacing: 0) {
                    if index > 0 { RowDivider(inset: 0) }
                    NavigationLink(value: Route.restaurant(placeID: row.1.providerPlaceID)) {
                        RankedRow(entry: row.0, showsSystem: showsSystem)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func countLine(shown: Int, of total: Int) -> String {
        let places = total == 1 ? "place" : "places"
        let within = [cuisine, area].compactMap { $0 }.joined(separator: ", ")
        return "\(shown) of \(total) \(places) · ranked within \(within)"
    }

    // MARK: Empty states

    @ViewBuilder
    private func emptyState(all: [RankedRestaurant]) -> some View {
        if !all.isEmpty {
            EmptyState(symbol: "list.number", title: "No matches",
                       message: all.count == 1 ? "Your one ranked place doesn't fit these filters."
                           : "None of your \(all.count) ranked places fit these filters.",
                       actionTitle: "Clear filters", action: clearFilters)
        } else if let alternative {
            EmptyState(symbol: "list.number", title: "Nothing ranked with \(scopeName) yet",
                       message: "You have \(alternative.count) place\(alternative.count == 1 ? "" : "s") ranked with \(alternative.name).",
                       // The button can't wrap, so a long custom name stays in the message only.
                       actionTitle: alternative.name.count > 24 ? "Show that ranking" : "Show \(alternative.name)") {
                choice = .system(alternative.systemID)
                versionOverride = alternative.versionID
            }
        } else {
            EmptyState(symbol: "list.number", title: "No places ranked yet",
                       message: "Score a visit and it appears here in order.",
                       actionTitle: "Log a visit") { showPicker = true }
        }
    }

    private var scopeName: String {
        "\(selectedSystem?.name ?? "any system")\(shownVersionNumber.map { " version \($0)" } ?? "")"
    }

    private struct Alternative {
        var systemID: UUID
        var versionID: UUID
        var name: String
        var count: Int
    }

    /// Where the ratings are when the chosen system and version has none: another version of the
    /// same system if there is one, otherwise whichever system ranks the most places.
    private var alternative: Alternative? {
        var sameSystem: [Alternative] = []
        var others: [Alternative] = []
        for system in systemOptions {
            for version in model.versions(of: system.id) {
                let count = model.ranked(scope: .version(systemID: system.id, versionID: version.id)).count
                guard count > 0 else { continue }
                let versionName = "version \(version.number)"
                if system.id == selectedSystem?.id {
                    sameSystem.append(Alternative(systemID: system.id, versionID: version.id, name: versionName, count: count))
                } else {
                    let isCurrent = version.id == system.currentVersionID
                    others.append(Alternative(systemID: system.id, versionID: version.id,
                                              name: isCurrent ? system.name : "\(system.name) \(versionName)", count: count))
                }
            }
        }
        return (sameSystem.isEmpty ? others : sameSystem).max { $0.count < $1.count }
    }
}

struct RankedRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var entry: RankedRestaurant
    /// Under "All systems" each score carries the name of the system that produced it.
    var showsSystem = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    /// "New American · Hayes Valley · 2 visits".
    private var detail: String {
        let visits = entry.completedVisitCount > 1 ? "\(entry.completedVisitCount) visits" : ""
        return [model.place(for: entry.restaurantID)?.subtitle ?? "", visits].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        let place = model.place(for: entry.restaurantID)
        let systemName = model.systemName(entry.revision.systemID)
        let photo = entry.visit.photos.first
        Group {
            if typeSize.isAccessibilitySize {
                // At the largest sizes the name gets the whole width under the rank and total.
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 12) {
                        rank
                        if let photo { OwnVisitPhoto(photo: photo, points: 64).frame(width: 64, height: 64) }
                        Spacer(minLength: 8)
                        total
                    }
                    details(place: place, systemName: systemName)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    rank
                    if let photo { OwnVisitPhoto(photo: photo, points: 76).frame(width: 76, height: 76) }
                    details(place: place, systemName: systemName)
                    total
                }
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .onAppear { shown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rank \(entry.rank)\(entry.isTied ? ", tied" : ""). \(model.displayName(for: entry.restaurantID)). \(entry.total) out of 10, \(systemName) system.\(detail.isEmpty ? "" : " \(detail).")\(place?.isDemo == true ? " Demo data, not a real restaurant." : "")")
        .accessibilityValue(model.versions[entry.revision.versionID].map { ScoreText.spoken(version: $0, scores: entry.revision.scores) } ?? "")
        .accessibilityHint("Opens the restaurant")
    }

    /// The place in the list, plain on the ground. Tied ranks say so.
    private var rank: some View {
        VStack(spacing: 0) {
            Text("\(entry.rank)")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
                .scaleEffect(shown || reduceMotion ? 1 : 0.5)
                .animation(reduceMotion ? nil : Motion.pop.delay(0.05), value: shown)
            if entry.isTied {
                Text("tied").font(.caption2.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(minWidth: 26)
    }

    private func details(place: Place?, systemName: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(model.displayName(for: entry.restaurantID))
                    .font(.display(.title3, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                if place?.isDemo == true { DemoBadge() }
            }
            if !detail.isEmpty {
                Text(detail).font(.subheadline).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.leading)
            }
            if showsSystem {
                Text("Scored with \(systemName)")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.leading)
            }
            if let version = model.versions[entry.revision.versionID] {
                ScoreBar(version: version, scores: entry.revision.scores)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The total, big and bare: the system's out-of-ten is the same on every row.
    private var total: some View {
        Text("\(entry.total)")
            .font(.display(size: 44, relativeTo: .title).monospacedDigit())
            .foregroundStyle(Theme.ink)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .frame(minWidth: 34, alignment: .trailing)
    }
}
