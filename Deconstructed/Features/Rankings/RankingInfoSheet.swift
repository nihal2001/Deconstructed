import SwiftUI

/// The rules behind the list, in full. Whatever changes how a number reads is also said in
/// short on the Rankings screen itself.
struct RankingInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    var isAllSystems: Bool
    /// True when the chosen system has more than one version to rank by.
    var hasVersions: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    rule("Which visit counts",
                         "Each restaurant is ranked by your most recent completed visit\(isAllSystems ? "" : " scored with this system and version"). Earlier visits stay in its history.")
                    rule("Ties",
                         "Equal totals share a rank, so ranks can run 1, 2, 2, 4. Tied places are listed A–Z. No hidden tiebreaker decides between them.")
                    if hasVersions {
                        rule("Versions",
                             "Versions are ranked separately because their criteria differ. Re-rate a visit to move it to another version.")
                    }
                    if isAllSystems {
                        rule("All systems",
                             "Different systems emphasise different qualities, so an 8 in one isn't the same as an 8 in another. Every score is labelled with the system that produced it.")
                    }
                    rule("Drafts", "Unfinished ratings aren't ranked until you submit them.")
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 8)
            }
            .partialSheetBackground()
            .navigationTitle("How this list works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        // On the Rankings blue, never on glass.
        .ground(.rank)
    }

    /// One rule, flat on the ground, with a thin rule under it.
    private func rule(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { RowDivider(inset: 0) }
    }
}
