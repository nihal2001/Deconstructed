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
                VStack(alignment: .leading, spacing: 12) {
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
                .padding(Theme.spacing)
            }
            .partialSheetBackground()
            .navigationTitle("How this list works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func rule(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.footnote).foregroundStyle(Theme.inkSoft)
        }
        .card()
    }
}
