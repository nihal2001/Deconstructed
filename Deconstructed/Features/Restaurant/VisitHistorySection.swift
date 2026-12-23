import SwiftUI

/// Your visits to one restaurant, unfinished ones first. Draws nothing when the Scores section
/// already shows, and links to, the only visit there is.
struct VisitHistorySection: View {
    /// Newest first.
    var visits: [Visit]

    @State private var showsAll = false
    private static let shortCount = 5

    var body: some View {
        let completed = visits.filter(\.isCompleted)
        let drafts = visits.filter { !$0.isCompleted }
        let ordered = drafts + completed
        if !drafts.isEmpty || completed.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Your visits")
                RowPanel(showsAll ? ordered : Array(ordered.prefix(Self.shortCount))) { visit in
                    NavigationLink(value: Route.visit(visit, author: nil)) {
                        // With one completed visit there's nothing to tell it apart from.
                        VisitHistoryRow(visit: visit, countsInRankings: completed.count > 1 && visit.id == completed.first?.id)
                    }
                    .buttonStyle(.plain)
                }
                if !showsAll, ordered.count > Self.shortCount {
                    Button("Show all \(ordered.count) visits") {
                        withAnimation(Motion.pop) { showsAll = true }
                    }
                    .buttonStyle(.secondary)
                }
                if completed.count > 1 {
                    Text("Earlier scores are kept as they were.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
        }
    }
}

private struct VisitHistoryRow: View {
    @Environment(AppModel.self) private var model
    var visit: Visit
    var countsInRankings: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // The score drops under the date when the two don't fit on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        date
                        Spacer(minLength: 12)
                        status
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        date
                        status
                    }
                }
                if countsInRankings {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark").imageScale(.small).accessibilityHidden(true)
                        Text("Counts in your rankings")
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.positive)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 28)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var date: some View {
        Text(visit.visitedOn.visitFormatted)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
    }

    @ViewBuilder
    private var status: some View {
        if let revision = visit.activeRevision {
            ScoreBadge(total: revision.total, systemName: model.systemName(revision.systemID), size: .compact)
        } else {
            Tag(text: "Draft · finish scoring", symbol: "pencil", tone: .warning)
        }
    }
}
