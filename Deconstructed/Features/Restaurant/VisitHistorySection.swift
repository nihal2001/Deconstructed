import SwiftUI

/// Your visits to one restaurant as plain rows on the ground, unfinished ones first. Draws
/// nothing when the Scores section already shows, and links to, the only visit there is.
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
                SectionTitle("Visits")
                VStack(spacing: 0) {
                    ForEach(showsAll ? ordered : Array(ordered.prefix(Self.shortCount))) { visit in
                        if visit.id != ordered.first?.id { RowDivider(inset: 0) }
                        NavigationLink(value: Route.visit(visit, author: nil)) {
                            // With one completed visit there's nothing to tell it apart from.
                            VisitHistoryRow(visit: visit, countsInRankings: completed.count > 1 && visit.id == completed.first?.id)
                        }
                        .buttonStyle(.plain)
                    }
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

/// A photo from the visit if it has one, the date and the start of the note, then the total
/// big on the right (or what's left to do on a draft).
private struct VisitHistoryRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var visit: Visit
    var countsInRankings: Bool

    var body: some View {
        HStack(spacing: 14) {
            if let photo = visit.photos.first, !typeSize.isAccessibilitySize {
                PhotoThumbnail(photo: photo, size: 76)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(visit.visitedOn.visitFormatted)
                    .font(.display(.headline, weight: .bold))
                    .foregroundStyle(Theme.ink)
                if let revision = visit.activeRevision {
                    Text(model.systemName(revision.systemID))
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                } else {
                    Tag(text: "Draft · finish scoring", symbol: "pencil", tone: .warning)
                        .padding(.vertical, 2)
                }
                if !visit.notes.isEmpty {
                    Text(visit.notes)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(2)
                }
                if countsInRankings {
                    // Ink words on the lilac, with the green only in the mark.
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark").imageScale(.small)
                            .foregroundStyle(Theme.positive)
                            .accessibilityHidden(true)
                        Text("Counts in your rankings").foregroundStyle(Theme.ink)
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let revision = visit.activeRevision {
                Text(revision.total.map(String.init) ?? "–")
                    .font(.display(.title))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        var parts = [visit.visitedOn.visitFormatted]
        if let revision = visit.activeRevision {
            parts.append("\(revision.total.map(String.init) ?? "No score") out of \(RankingRules.totalPoints), \(model.systemName(revision.systemID)) system")
        } else {
            parts.append("Draft, finish scoring")
        }
        if !visit.notes.isEmpty { parts.append(visit.notes) }
        if !visit.photos.isEmpty { parts.append(visit.photos.count == 1 ? "1 photo" : "\(visit.photos.count) photos") }
        if countsInRankings { parts.append("Counts in your rankings") }
        return parts.joined(separator: ". ")
    }
}
