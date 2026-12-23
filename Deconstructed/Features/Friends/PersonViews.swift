import SwiftUI

struct PersonLabel: View {
    @Environment(AppModel.self) private var model
    var profile: UserProfile

    var body: some View {
        HStack(spacing: 10) {
            Avatar(profile: profile)
            // The badge moves down beside the username before it squeezes the name.
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        name
                        badge
                    }
                    username
                }
                VStack(alignment: .leading, spacing: 1) {
                    name
                    HStack(spacing: 6) {
                        username
                        badge
                    }
                }
            }
            .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(profile.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2)
    }

    private var username: some View {
        Text("@\(profile.username)").font(.caption).foregroundStyle(Theme.inkSoft).lineLimit(1)
    }

    @ViewBuilder
    private var badge: some View {
        if model.isDemo { DemoBadge(label: "Demo profile, not a real person") }
    }
}

/// A person in a `RowPanel`: the avatar and name open their profile, and the controls beside
/// them are separate targets.
struct PersonRow<Controls: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var person: UserProfile
    @ViewBuilder var controls: Controls

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            NavigationLink(value: Route.user(person)) {
                PersonLabel(profile: person)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens profile")
            HStack(spacing: 4) { controls }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

struct FollowButton: View {
    enum Prominence {
        /// A full-width button, for the one main action on a profile.
        case primary
        /// A quiet capsule, so a list of people isn't a column of cobalt.
        case row
    }

    @Environment(AppModel.self) private var model
    var user: UserProfile
    var isFollowing: Bool
    var prominence: Prominence = .row
    var onChange: (Bool) -> Void

    var body: some View {
        styledButton
            .accessibilityLabel(isFollowing ? "Following \(user.displayName). Tap to unfollow." : "Follow \(user.displayName)")
    }

    @ViewBuilder
    private var styledButton: some View {
        switch prominence {
        case .primary:
            Group {
                if isFollowing {
                    AsyncButton("Following", action: toggle).buttonStyle(.secondary)
                } else {
                    AsyncButton("Follow", action: toggle).buttonStyle(.primary)
                }
            }
            .frame(minHeight: 54) // the two styles differ in height, and the page shouldn't jump
        case .row:
            AsyncButton(action: toggle) { rowLabel }.buttonStyle(.squish)
        }
    }

    private var rowLabel: some View {
        ZStack {
            // Both states take the wider one's room, so rows don't shift when tapped.
            Text("Following").hidden()
            Text(isFollowing ? "Following" : "Follow")
                .foregroundStyle(isFollowing ? Theme.inkSoft : Theme.tint)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 14)
        .frame(minWidth: 96, minHeight: 36)
        .background { Gloss(shape: Capsule(), strength: 0.4) }
        .background { Capsule().fill(Theme.plate) }
        .overlay { Capsule().strokeBorder(isFollowing ? Theme.rule : Theme.tint.opacity(0.4), lineWidth: 1) }
        // A 36pt capsule in a 44pt target.
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func toggle() async throws {
        let follows = !isFollowing
        try await model.setFollowing(user, following: follows)
        onChange(follows)
    }
}
