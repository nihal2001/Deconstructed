import PhotosUI
import SwiftUI

/// Log a new visit, finish a draft, or edit an existing visit.
///
/// One question per slide, swiped or advanced through, with nothing that scrolls vertically:
/// the visit (date and system), one slide per criterion, notes and photos, then a summary to
/// check and submit from. Picking a score moves straight on, so a visit takes one tap per
/// criterion plus three more: start, review, submit. A score fixed from the summary goes
/// straight back to it.
///
/// Scores can only be entered through the criteria of the chosen system. There is no field
/// for an overall number anywhere in this flow.
struct LogVisitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let place: Place
    let existing: Visit?

    /// Whether the form is collecting scores or showing a completed rating that will be kept.
    private enum Mode: Equatable {
        case scoring
        case keeping(RatingRevision)
    }

    /// One slide of the flow.
    private enum Step: Hashable {
        case visit
        case criterion(Int)
        case details
        case summary
    }

    private enum Field: Hashable {
        case notes, dish, spend
    }

    /// A system waiting for the person to agree to clear their scores.
    private struct PendingSwitch {
        var system: RankingSystem
        var advances: Bool
    }

    /// What the form held when it opened, to tell whether closing would lose anything.
    private struct Baseline {
        var details: VisitDetails
        var versionID: UUID?
        var scores: [UUID: Int]
    }

    private static let photoLimit = 6

    @State private var mode: Mode
    @State private var step: Step = .visit
    @State private var advance: Task<Void, Never>?
    /// True while the pager animates to a slide it was sent to. A touch in that moment stops
    /// the paged TabView where it is while its selection has already moved on, so slides
    /// ignore touches until the move finishes.
    @State private var isMoving = false
    @State private var unlock: Task<Void, Never>?
    /// The slide opened from the summary to change something. Its answer leads back there;
    /// moving anywhere else forgets it.
    @State private var fixing: Step?
    @State private var details: VisitDetails
    @State private var versionID: UUID?
    @State private var scores: [UUID: Int]
    @State private var dishDraft = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var newPhotos: [Data] = []
    /// Picked photos that haven't arrived yet. Saving waits for them, so none are left behind.
    @State private var loadingPhotos = 0
    @State private var removedPhotoIDs: Set<UUID> = []
    @State private var showSystemPicker = false
    /// The systems offered as chips. Held so they don't change places when one is chosen.
    @State private var chipSystemIDs: [UUID] = []
    @State private var pendingSwitch: PendingSwitch?
    @State private var confirmDelete = false
    @State private var confirmClose = false
    @State private var confirmDiscardDraft = false
    @State private var isSaving = false
    /// The visit as stored by a save that then failed part way, so trying again updates it.
    @State private var stored: Visit?
    @State private var errorMessage: String?
    @State private var baseline: Baseline?
    @FocusState private var focus: Field?

    init(place: Place, existing: Visit?) {
        self.place = place
        self.existing = existing
        _details = State(initialValue: existing.map(VisitDetails.init) ?? VisitDetails())
        if let draft = existing?.draftRevision {
            _mode = State(initialValue: .scoring)
            _versionID = State(initialValue: draft.versionID)
            _scores = State(initialValue: draft.scores)
        } else if let active = existing?.activeRevision {
            _mode = State(initialValue: .keeping(active))
            _versionID = State(initialValue: active.versionID)
            _scores = State(initialValue: [:])
        } else {
            _mode = State(initialValue: .scoring)
            _versionID = State(initialValue: nil)
            _scores = State(initialValue: [:])
        }
    }

    private var version: SystemVersion? { model.version(versionID) }
    private var system: RankingSystem? { version.flatMap { model.systems[$0.systemID] } }
    private var isComplete: Bool { version.map { RatingEngine.isComplete(scores: scores, version: $0) } ?? false }
    private var criteria: [Criterion] { mode == .scoring ? version?.criteria ?? [] : [] }

    private var steps: [Step] {
        [.visit] + criteria.indices.map(Step.criterion) + [.details, .summary]
    }
    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }

    /// The first criterion still to score, or details once everything is scored.
    private var firstUnscoredStep: Step {
        criteria.firstIndex { scores[$0.id] == nil }.map(Step.criterion) ?? .details
    }

    private var keptPhotos: [VisitPhoto] {
        ((stored ?? existing)?.photos ?? []).filter { !removedPhotoIDs.contains($0.id) }
    }
    private var photoCount: Int { keptPhotos.count + newPhotos.count + loadingPhotos }
    /// While saving or waiting for photos, nothing can be submitted.
    private var isBusy: Bool { isSaving || loadingPhotos > 0 }

    /// Whether closing now would lose something the person entered.
    private var isDirty: Bool {
        guard let baseline else { return false }
        if details != baseline.details || !newPhotos.isEmpty || loadingPhotos > 0 || !removedPhotoIDs.isEmpty || !dishDraft.isBlank { return true }
        guard mode == .scoring else { return false }
        // Choosing a system without scoring anything is not worth asking about.
        if scores.isEmpty, baseline.scores.isEmpty || existing?.draftRevision == nil { return false }
        return scores != baseline.scores || versionID != baseline.versionID
    }

    private var canSaveDraft: Bool { mode == .scoring && version != nil && isDirty }

    var body: some View {
        NavigationStack {
            VStack(spacing: 2) {
                topBar
                if let errorMessage {
                    ErrorBanner(message: errorMessage).padding(.horizontal, Theme.margin)
                }
                StepProgressHeader(segments: segments, current: stepIndex, go: { go(toIndex: $0) })
                    .padding(.horizontal, 6)
                    .zIndex(1) // its tap targets reach a little over the slides

                // A paged TabView snaps to whole slides. Each slide is laid out to fit the
                // screen, so nothing scrolls vertically. Each lies on its own sheet of paper:
                // lilac for the visit and the notes, the criterion's colour while scoring it,
                // aubergine for the total.
                TabView(selection: $step) {
                    ForEach(steps, id: \.self) { step in
                        slide(step)
                            .padding(.horizontal, Theme.margin)
                            .padding(.top, 8)
                            .padding(.bottom, isCriterion(step) ? 8 : 12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .background { slideBackground(step) }
                            .environment(\.ground, ground(for: step))
                            .environment(\.colorScheme, ground(for: step).isDark ? .dark : .light)
                            .tag(step)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .allowsHitTesting(!isMoving)
            }
            // What was sent is what gets saved, so nothing can be changed while it is.
            .disabled(isSaving)
            // The keyboard covers the lower part of a slide rather than squashing it.
            .ignoresSafeArea(.keyboard)
            .background {
                currentGround.color
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.25), value: currentGround)
                    .accessibilityHidden(true)
            }
            .navigationTitle(existing == nil ? "Log a visit" : "Edit visit")
            // The sheet draws its own top row, so the close button and the place's name sit on
            // the sheet's paper in its ink, light or dark.
            .toolbar(.hidden, for: .navigationBar)
            .toolbar { keyboardToolbar }
            // An amount is only stored once its field is left, so typing one counts too.
            .interactiveDismissDisabled(isSaving || isDirty || focus == .spend)
            .onAppear(perform: setDefaults)
            .onChange(of: step) {
                advance?.cancel()
                focus = nil
                // Leaving the slide any way at all keeps a dish that was typed but not added.
                addDish()
                if step != fixing { fixing = nil }
            }
            .onChange(of: pickerItems) { loadPickedPhotos() }
            .sheet(isPresented: $showSystemPicker) {
                SystemPickerSheet(selectedSystemID: system?.id, clearsScores: mode == .scoring && !scores.isEmpty) { chosen in
                    choose(chosen, advances: true)
                }
            }
            .confirmationDialog(
                "Switch to \(pendingSwitch?.system.name ?? "this system")?",
                isPresented: Binding(get: { pendingSwitch != nil }, set: { if !$0 { pendingSwitch = nil } }),
                titleVisibility: .visible
            ) {
                Button("Switch and clear scores", role: .destructive) {
                    if let pendingSwitch { apply(pendingSwitch.system, advances: pendingSwitch.advances) }
                    pendingSwitch = nil
                }
                Button("Keep \(system?.name ?? "current system")", role: .cancel) { pendingSwitch = nil }
            } message: {
                Text("Each system has its own criteria, so the scores you've entered with \(system?.name ?? "the current system") can't be carried over. They'll be cleared and you'll score this visit again from scratch.")
            }
            .confirmationDialog("Delete this visit?", isPresented: $confirmDelete, titleVisibility: .visible) {
                AsyncButton("Delete visit", role: .destructive) {
                    if let existing { try await model.deleteVisit(existing) }
                    dismiss()
                }
            } message: {
                Text("Its scores, notes and photos are removed and your rankings update. This can't be undone.")
            }
            .confirmationDialog(canSaveDraft ? "Save this visit as a draft?" : "Discard your changes?",
                                isPresented: $confirmClose, titleVisibility: .visible) {
                if canSaveDraft { Button("Save draft", action: saveDraft).disabled(isBusy) }
                Button(existing == nil ? "Discard" : "Discard changes", role: .destructive, action: discard)
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text(canSaveDraft ? "A draft keeps your scores and notes. It won't affect your rankings until you submit."
                        : "What you've changed here won't be saved.")
            }
            .confirmationDialog("Discard the draft re-rating?", isPresented: $confirmDiscardDraft, titleVisibility: .visible) {
                AsyncButton("Discard draft", role: .destructive) {
                    if let existing { try await model.discardDraftRating(existing) }
                    dismiss()
                }
            } message: {
                Text("Your current rating stays as it is.\(isDirty ? " Anything else you've changed here is lost too." : "")")
            }
        }
        // The open slide's paper, outside the stack so the header, the dialogs and the sheet's
        // own background all follow it. Never glass.
        .environment(\.ground, currentGround)
        .environment(\.colorScheme, currentGround.isDark ? .dark : .light)
        .presentationBackground(currentGround.color)
    }

    // MARK: Navigation

    private func isCriterion(_ step: Step) -> Bool {
        if case .criterion = step { true } else { false }
    }

    /// The paper a slide lies on.
    private func ground(for step: Step) -> Ground {
        switch step {
        case .visit, .details: .place
        case .criterion(let index): Theme.sheet(index)
        case .summary: .total
        }
    }

    private var currentGround: Ground { ground(for: step) }

    /// The place's own dish, or nil when nothing fits its cuisine.
    private var dishKey: String? { Dish.key(cuisine: place.cuisine, name: place.name ?? "") }

    /// The slide's paper. A scoring sheet carries a quiet silhouette of the place's dish, one
    /// shade off the paper, cut off by the bottom corner, behind everything.
    private func slideBackground(_ step: Step) -> some View {
        let ground = ground(for: step)
        return ZStack(alignment: .bottomTrailing) {
            ground.color
            if isCriterion(step), let dishKey {
                DishArt(key: dishKey, tint: ground.tone)
                    .frame(width: 260, height: 260)
                    .offset(x: 96, y: 84)
            }
        }
        .clipped()
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A slide's name, big, over its caption.
    private func slideHeading(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title(for: step))
                .font(.display(.title))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(caption(for: step))
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func title(for step: Step) -> String {
        switch step {
        case .visit: "The visit"
        case .criterion(let index): criteria.indices.contains(index) ? criteria[index].name : ""
        case .details: "Notes and photos"
        case .summary: mode == .scoring ? "Check and submit" : "Check and save"
        }
    }

    private func caption(for step: Step) -> String {
        switch step {
        case .visit:
            return details.visitedOn.visitFormatted
        case .criterion(let index):
            guard criteria.indices.contains(index) else { return "" }
            let points = criteria[index].maxPoints
            return "\(index + 1) of \(criteria.count) · up to \(points) point\(points == 1 ? "" : "s")"
        case .details:
            return "All optional"
        case .summary:
            return mode == .scoring ? "Tap a row to change it" : "Your rating stays as it is"
        }
    }

    /// Hidden until something is scored, and on the summary, where the card shows the total.
    private var runningTotal: Int? {
        guard mode == .scoring, !scores.isEmpty, step != .summary, let version else { return nil }
        return RatingEngine.runningTotal(scores: scores, version: version)
    }

    private var segments: [StepSegment] {
        steps.enumerated().map { index, step in
            switch step {
            case .visit:
                return StepSegment(id: index, spoken: "Visit", symbol: "calendar")
            case .criterion(let c):
                let criterion = criteria[c]
                let score = scores[criterion.id]
                return StepSegment(
                    id: index,
                    spoken: "\(criterion.name), " + (score.map { "\($0) of \(criterion.maxPoints)" } ?? "not scored"),
                    word: criterion.name, isCriterion: true, points: score)
            case .details:
                return StepSegment(id: index, spoken: "Notes and photos", symbol: "square.and.pencil")
            case .summary:
                return StepSegment(id: index, spoken: "Review", symbol: "checkmark")
            }
        }
    }

    private func go(to target: Step) {
        guard target != step else { return }
        focus = nil
        isMoving = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { step = target }
        unlock?.cancel() // a second move on the heels of the first keeps the slides locked
        unlock = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled { isMoving = false }
        }
    }

    private func go(toIndex index: Int) {
        guard steps.indices.contains(index) else { return }
        go(to: steps[index])
    }

    /// Opens a slide from the summary to change one thing and come back.
    private func fix(_ target: Step) {
        fixing = target
        go(to: target)
    }

    /// Moves on after a short beat, so the selection registers before the slide moves away.
    private func scheduleAdvance(from current: Step) {
        advance?.cancel()
        advance = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled, step == current else { return }
            if fixing == current { go(to: .summary) } else { go(toIndex: stepIndex + 1) }
        }
    }

    @ViewBuilder
    private func slide(_ step: Step) -> some View {
        switch step {
        case .visit: visitSlide
        case .criterion(let index): criterionSlide(index)
        case .details: detailsSlide
        case .summary: summarySlide
        }
    }

    // MARK: Visit

    private var visitSlide: some View {
        VStack(spacing: 12) {
            slideHeading(.visit)
            switch mode {
            case .keeping(let revision):
                ViewThatFits(in: .vertical) {
                    keepingSetup(revision, showsBreakdown: true)
                    keepingSetup(revision, showsBreakdown: false)
                    keepingSetup(revision, showsBreakdown: false).dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            case .scoring:
                ViewThatFits(in: .vertical) {
                    visitSetup()
                    visitSetup(showsSummary: false)
                    visitSetup(showsSummary: false).dynamicTypeSize(...DynamicTypeSize.large)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            visitButton
        }
    }

    @ViewBuilder
    private var visitButton: some View {
        if fixing == .visit, mode != .scoring || isComplete {
            Button(reviewTitle) { go(to: .summary) }
                .buttonStyle(.primary)
        } else if mode == .scoring {
            Button(scores.isEmpty ? "Start scoring" : "Continue scoring") { go(to: firstUnscoredStep) }
                .buttonStyle(.primary)
                .disabled(version == nil)
        } else {
            Button("Continue") { go(to: .details) }
                .buttonStyle(.primary)
        }
    }

    private var reviewTitle: String { mode == .scoring ? "Review score" : "Review changes" }

    private var dateRow: some View {
        DatePicker("Date of visit", selection: $details.visitedOn, in: ...Date.now, displayedComponents: .date)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
    }

    /// The summary is the first thing to go on a small phone: the "More…" sheet shows it too.
    /// Everything lies on the paper, the date ruled off from the system.
    private func visitSetup(showsSummary: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            RowDivider(inset: 0)
            dateRow
            RowDivider(inset: 0)
            HStack(spacing: 8) {
                Text("Score it with").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                if let system { SystemKindTag(system: system) }
            }
            systemChips
            if let system, let version {
                if system.currentVersionID != version.id { Tag(text: "v\(version.number) · older version", tone: .warning) }
                if showsSummary, !system.summary.isBlank {
                    Text(system.summary).font(.subheadline).foregroundStyle(Theme.inkSoft).lineLimit(5)
                }
                AllocationStrip(criteria: version.criteria)
            } else {
                Text("Choose a ranking system to start scoring.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
        }
    }

    /// The likeliest systems, to switch between and compare without leaving the slide. The
    /// last chip opens every system, and is where new ones are made.
    private var systemChips: some View {
        FlowLayout(spacing: 8, lineSpacing: 2) {
            // An archived system stays only while this visit still uses it.
            ForEach(chipSystemIDs.compactMap { model.systems[$0] }
                .filter { $0.id == system?.id || !model.isArchived($0) }) { option in
                let isOn = option.id == system?.id
                Button {
                    if !isOn { choose(option, advances: false) }
                } label: {
                    WidthLimit(width: 145) { ChipLabel(text: option.name, isOn: isOn) }
                }
                .buttonStyle(.squish)
                .sensoryFeedback(.selection, trigger: isOn)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
            Button { showSystemPicker = true } label: {
                ChipLabel(text: version == nil ? "Choose a system…" : "More…")
            }
            .buttonStyle(.squish)
            .accessibilityHint("Choose a different ranking system or create a new one")
        }
    }

    private func keepingSetup(_ revision: RatingRevision, showsBreakdown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            RowDivider(inset: 0)
            dateRow
            RowDivider(inset: 0)
            currentRating(revision, showsBreakdown: showsBreakdown)
        }
    }

    private func currentRating(_ revision: RatingRevision, showsBreakdown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Current rating").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            RatingSummary(revision: revision, showsDescriptions: false, showsBreakdown: showsBreakdown)
            Text("Changing the scores saves a new rating and keeps this one in the visit's history.")
                .font(.footnote).foregroundStyle(Theme.inkSoft)
            HStack(spacing: 10) {
                Button("Edit scores") {
                    scores = revision.scores
                    versionID = revision.versionID
                    mode = .scoring
                    // Let the criterion slides appear before moving onto the first.
                    Task { @MainActor in go(to: .criterion(0)) }
                }
                .buttonStyle(.secondary)
                Button("Re-rate…") { showSystemPicker = true }
                    .buttonStyle(.secondary)
                    .accessibilityLabel("Re-rate with another system or a newer version")
            }
        }
    }

    // MARK: Criteria

    @ViewBuilder
    private func criterionSlide(_ index: Int) -> some View {
        // A slide can outlive its criterion for a moment while the system changes.
        if criteria.indices.contains(index) {
            let criterion = criteria[index]
            CriterionScorePicker(
                criterion: criterion,
                caption: caption(for: .criterion(index)),
                selection: Binding(
                    get: { scores[criterion.id] },
                    set: { scores[criterion.id] = $0 }),
                onPick: { scheduleAdvance(from: .criterion(index)) })
        }
    }

    // MARK: Notes and photos

    private var detailsSlide: some View {
        VStack(spacing: 10) {
            slideHeading(.details)
            detailsBody
        }
    }

    private var detailsBody: some View {
        GeometryReader { proxy in
            // Swapping layouts with ViewThatFits would drop the keyboard mid-word, so one
            // layout shrinks instead: for a small phone, or for larger text on a tall one.
            let isSmallPhone = proxy.size.height < 550
            let isShort = isSmallPhone || typeSize > .xLarge
            VStack(spacing: 12) {
                detailsCard(isShort: isShort)
                Spacer(minLength: 0)
                Button(reviewTitle) { go(to: .summary) }
                    .buttonStyle(.primary)
            }
            .dynamicTypeSize(...(isSmallPhone ? DynamicTypeSize.xLarge : .xxxLarge))
        }
    }

    private func detailsCard(isShort: Bool) -> some View {
        VStack(alignment: .leading, spacing: isShort ? 10 : 14) {
            labelled("Notes") {
                TextField("What stood out?", text: $details.notes, axis: .vertical)
                    .lineLimit(isShort ? 2...2 : 3...5)
                    .focused($focus, equals: .notes)
                    .inputField()
                    .accessibilityLabel("Notes")
            }
            labelled("Dishes") {
                dishField
                if !details.dishes.isEmpty { dishChips }
            }
            spendRow
            // Last, so the typed fields stay above the keyboard.
            labelled(photoCount == 0 ? "Photos" : "Photos · \(photoCount) of \(Self.photoLimit)") {
                if photoCount == 0 {
                    emptyPhotosTile(height: isShort ? 48 : 64)
                } else {
                    photosRow(size: isShort ? 52 : 60)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labelled(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            content()
        }
    }

    /// Return adds the dish and stays in the field, so several can be entered in a row.
    private var dishField: some View {
        HStack(spacing: 8) {
            TextField("Add a dish", text: $dishDraft)
                .focused($focus, equals: .dish)
                .submitLabel(.next)
                .onSubmit {
                    guard !dishDraft.isBlank else { return }
                    addDish()
                    focus = .dish
                }
                .accessibilityLabel("Add a dish")
            if !dishDraft.isBlank {
                Button(action: addDish) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
                // A 44pt target that doesn't make the field taller when it appears.
                .padding(.vertical, -12)
                .padding(.trailing, -12)
                .accessibilityLabel("Add \(dishDraft.trimmed)")
            }
        }
        .inputField()
    }

    /// One line that scrolls sideways, so a long order never pushes the photos off the slide.
    private var dishChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(details.dishes, id: \.self) { dish in
                    Button {
                        details.dishes.removeAll { $0 == dish }
                    } label: {
                        HStack(spacing: 4) {
                            Text(dish).lineLimit(1)
                            Image(systemName: "xmark").imageScale(.small)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.fill, in: Capsule())
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.squish)
                    .accessibilityLabel("Remove \(dish)")
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var spendRow: some View {
        HStack {
            Text("Spent per person").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            Spacer()
            TextField("Optional", value: $details.spendPerPerson, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .focused($focus, equals: .spend)
                .multilineTextAlignment(.trailing)
                .inputField()
                .frame(maxWidth: 110)
                .accessibilityLabel("Amount spent per person in \(details.currencyCode)")
            Text(details.currencyCode).font(.subheadline).foregroundStyle(Theme.inkSoft)
        }
    }

    private func photosPicker(@ViewBuilder label: () -> some View) -> some View {
        PhotosPicker(selection: $pickerItems, maxSelectionCount: max(1, Self.photoLimit - photoCount), matching: .images) {
            label()
        }
        .buttonStyle(.squish)
        .disabled(photoCount >= Self.photoLimit)
        .accessibilityLabel("Add photos")
    }

    private func emptyPhotosTile(height: CGFloat) -> some View {
        photosPicker {
            Label("Add photos", systemImage: "camera")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
    }

    /// The photos in one line that scrolls sideways. The add tile leads on the notes slide and
    /// follows the photos on the summary, where the photos are the point.
    private func photosRow(size: CGFloat, addsLast: Bool = false) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !addsLast { addPhotoTile(size: size, symbol: "camera") }

                ForEach(keptPhotos) { photo in
                    removable { PhotoThumbnail(photo: photo, size: size) } remove: { removedPhotoIDs.insert(photo.id) }
                }
                ForEach(Array(newPhotos.enumerated()), id: \.offset) { index, data in
                    removable {
                        if let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: size, height: size)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                                .accessibilityLabel("New photo \(index + 1)")
                        }
                    } remove: { newPhotos.remove(at: index) }
                }

                if addsLast, photoCount < Self.photoLimit { addPhotoTile(size: size, symbol: "plus") }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .accessibilityLabel("Your photos")
    }

    private func addPhotoTile(size: CGFloat, symbol: String) -> some View {
        photosPicker {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(photoCount < Self.photoLimit ? Theme.ink : Theme.inkSoft)
                .frame(width: size, height: size)
                .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        }
    }

    private func removable(@ViewBuilder _ content: () -> some View, remove: @escaping () -> Void) -> some View {
        content().overlay(alignment: .topTrailing) {
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.pale, Theme.night.opacity(0.7))
                    .padding(2)
                    .frame(width: 32, height: 32, alignment: .topTrailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove photo")
        }
    }

    // MARK: Summary

    private var summarySlide: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .vertical) {
                // The photos themselves first, when there are any; then only their count.
                if photoCount > 0 { review(.roomy, showsPhotos: true) }
                review(.roomy)
                review(.compact)
                review(.columns)
                review(.columns).dynamicTypeSize(...DynamicTypeSize.large)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            summaryActions
        }
    }

    private func review(_ density: VisitReviewCard.Density, showsPhotos: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: density == .roomy ? 12 : 8) {
            summaryLine
            reviewCard(density)
            if showsPhotos { photosRow(size: 84, addsLast: true) }
            AudienceMenu(visibility: $details.visibility, isCompact: density != .roomy)
        }
    }

    /// "Check and submit · Tap a row to change it": small, since the total is the headline.
    private var summaryLine: some View {
        Text("\(Text(title(for: .summary)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)) · \(caption(for: .summary))")
            .font(.subheadline)
            .foregroundStyle(Theme.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
    }

    private func reviewCard(_ density: VisitReviewCard.Density) -> some View {
        // A kept rating is read from its revision; `scores` is only for the one being made.
        var kept: RatingRevision?
        if case .keeping(let revision) = mode { kept = revision }
        let version = kept.map { model.version($0.versionID) } ?? self.version
        let system = version.flatMap { model.systems[$0.systemID] }
        return VisitReviewCard(
            version: version, scores: kept?.scores ?? scores,
            systemName: version.map { model.systemName($0.systemID) } ?? "",
            isCustom: !(system?.isStandard ?? true),
            showsVersion: version.map { $0.number > 1 || system?.currentVersionID != $0.id } ?? false,
            keptRating: kept, attachments: attachments, visitedOn: details.visitedOn, dishKey: dishKey, density: density,
            editCriterion: kept == nil ? { fix(.criterion($0)) } : nil,
            editNotes: { fix(.details) }, editVisit: { fix(.visit) })
    }

    /// What else is attached, so the summary covers the whole visit. Empty when nothing is.
    private var attachments: String {
        [
            details.notes.isBlank ? nil : "Notes",
            details.dishes.isEmpty ? nil : "\(details.dishes.count) dish\(details.dishes.count == 1 ? "" : "es")",
            details.spendPerPerson.map { "\($0.formatted()) \(details.currencyCode) pp" },
            photoCount == 0 ? nil : "\(photoCount) photo\(photoCount == 1 ? "" : "s")",
        ].compactMap { $0 }.joined(separator: " · ")
    }

    /// Always one primary action. Save draft sits beside it, not above, to leave a small
    /// phone's height to the review.
    private var summaryActions: some View {
        HStack(spacing: 10) {
            if canSaveDraft {
                // A quiet word beside the pill, so the one main action stands alone.
                Button(action: saveDraft) {
                    Text("Save draft")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 54)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
                .fixedSize(horizontal: true, vertical: false)
                .opacity(isBusy ? 0.5 : 1)
                .disabled(isBusy)
                .accessibilityHint("Saves this visit without ranking it")
            }
            summaryPrimary
                .buttonStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .disabled(isBusy)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var summaryPrimary: some View {
        if mode != .scoring {
            Button(busyTitle ?? "Save changes") { save(rating: nil) }
        } else if version == nil {
            Button("Choose a system") { go(to: .visit) }
        } else if let index = criteria.firstIndex(where: { scores[$0.id] == nil }) {
            Button("Score \(criteria[index].name)") { fix(.criterion(index)) }
        } else {
            Button(busyTitle ?? "Submit rating") { save(rating: ratingInput(complete: true)) }
        }
    }

    private var busyTitle: String? {
        isSaving ? "Saving…" : loadingPhotos > 0 ? "Adding photos…" : nil
    }

    // MARK: Top row

    /// The place's name, the running total, the visit's menu and the close button, drawn on the
    /// sheet's paper rather than in a system bar so they take its ink on dark sheets too.
    private var topBar: some View {
        HStack(spacing: 0) {
            placeTitle.padding(.leading, Theme.margin)
            Spacer(minLength: 8)
            if let runningTotal { RunningTotalLabel(total: runningTotal).padding(.trailing, 6) }
            if let existing { moreMenu(existing) }
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.squish)
            .disabled(isSaving)
            .accessibilityLabel("Close")
        }
        .padding(.trailing, 8)
        .padding(.top, 8)
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func moreMenu(_ existing: Visit) -> some View {
        Menu {
            if canSaveDraft {
                Button("Save draft", systemImage: "tray.and.arrow.down", action: saveDraft)
                    .disabled(isBusy)
            }
            if existing.isCompleted, existing.draftRevision != nil {
                Button("Discard draft re-rating") { confirmDiscardDraft = true }
            }
            Button("Delete visit", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(isSaving)
        .accessibilityLabel("More")
    }

    @ToolbarContentBuilder
    private var keyboardToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focus = nil }
        }
    }

    /// The place, so no slide has to repeat it. VoiceOver also hears what the sheet is for.
    private var placeTitle: some View {
        HStack(spacing: 6) {
            Text(place.name ?? "Restaurant").font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
            if place.isDemo { DemoBadge() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(existing == nil ? "Log a visit" : "Edit visit"), \(place.name ?? "Restaurant")\(place.isDemo ? ", demo data" : "")")
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Actions

    /// Closes at once when nothing would be lost, and asks otherwise.
    private func close() {
        let wasTypingAmount = focus == .spend
        focus = nil
        Task { @MainActor in
            // The amount is stored when its field gives up the keyboard, which takes a moment.
            if wasTypingAmount { try? await Task.sleep(for: .milliseconds(100)) }
            if isDirty { confirmClose = true } else { dismiss() }
        }
    }

    private func setDefaults() {
        guard baseline == nil else { return }
        if existing == nil {
            details.visibility = model.profile?.defaultVisibility ?? .followers
        }
        if versionID == nil {
            // Start from the user's default system. Scores are never pre-selected.
            versionID = model.defaultSystem?.currentVersionID
        }
        offerChips()
        // A draft's scores, or the kept rating's, so "Edit scores" alone is not a change.
        let opened = existing?.draftRevision ?? existing?.activeRevision
        baseline = Baseline(details: details, versionID: versionID, scores: opened?.scores ?? [:])
        // A draft picks up where it was left.
        if existing?.draftRevision != nil, !scores.isEmpty { step = firstUnscoredStep }
    }

    /// The default system and the next two, always with the one in use among them.
    private func offerChips() {
        let selectable = model.selectableSystems.map(\.id)
        var ids = Array(selectable.filter { $0 == model.defaultSystem?.id } + selectable.filter { $0 != model.defaultSystem?.id })
        if let current = system?.id, !ids.prefix(3).contains(current) {
            ids = [current] + ids.filter { $0 != current }
        }
        chipSystemIDs = Array(ids.prefix(3))
    }

    /// Called with the user's pick. If scores exist for a different rubric, ask before clearing.
    private func choose(_ chosen: RankingSystem, advances: Bool) {
        guard chosen.currentVersionID != nil else { return }
        if mode == .scoring, !scores.isEmpty, chosen.currentVersionID != versionID {
            pendingSwitch = PendingSwitch(system: chosen, advances: advances)
        } else {
            apply(chosen, advances: advances)
        }
    }

    /// A chip leaves the slide where it is, so systems can be compared. Choosing from the
    /// sheet is a decision, so it goes straight to scoring.
    private func apply(_ chosen: RankingSystem, advances: Bool) {
        let changed = chosen.currentVersionID != versionID
        versionID = chosen.currentVersionID
        if changed || mode != .scoring { scores = [:] }
        mode = .scoring
        if !chipSystemIDs.contains(chosen.id) { offerChips() }
        if advances {
            Task { @MainActor in go(to: firstUnscoredStep) }
        }
    }

    private func ratingInput(complete: Bool) -> RatingInput? {
        versionID.map { RatingInput(versionID: $0, scores: scores, complete: complete) }
    }

    private func addDish() {
        let dish = dishDraft.trimmed
        guard !dish.isEmpty else { return }
        if !details.dishes.contains(dish) { details.dishes.append(dish) }
        dishDraft = ""
    }

    private func loadPickedPhotos() {
        let items = pickerItems
        guard !items.isEmpty else { return }
        pickerItems = []
        loadingPhotos += items.count
        Task {
            for item in items {
                defer { loadingPhotos -= 1 }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let jpeg = PhotoEncoder.jpeg(from: data) else { continue }
                newPhotos.append(jpeg)
            }
        }
    }

    /// Closing without saving. A new visit that a failed save had already stored goes as well.
    private func discard() {
        if existing == nil, let stored {
            Task { try? await model.deleteVisit(stored) }
        }
        dismiss()
    }

    private func saveDraft() {
        save(rating: ratingInput(complete: false))
    }

    private func save(rating: RatingInput?) {
        guard !isBusy else { return }
        addDish()
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                let saved = try await model.saveVisit(
                    existing: stored ?? existing, place: place, details: details, rating: rating,
                    newPhotos: newPhotos, removedPhotoIDs: Array(removedPhotoIDs)) { progress in
                        switch progress {
                        case .stored(let visit): stored = visit
                        case .uploadedPhoto: newPhotos.removeFirst()
                        }
                    }
                if let revision = saved.activeRevision, rating?.complete == true {
                    model.toast = "Saved · \(model.ratingLabel(revision))"
                } else if rating != nil {
                    model.toast = "Draft saved. It won't affect your rankings until you submit."
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Offers its one child at most `width`, so a long name is cut short while a short one keeps its
/// own size. A `frame(maxWidth:)` would stretch the short ones.
private struct WidthLimit: Layout {
    var width: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: min(proposal.width ?? width, width), height: proposal.height)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

enum PhotoEncoder {
    /// Downscales to a sensible upload size and strips metadata by re-encoding.
    static func jpeg(from data: Data, maxDimension: CGFloat = 1_600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxDimension / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
