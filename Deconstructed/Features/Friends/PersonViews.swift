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

/// A person as a plain row on the ground: the avatar and name open their profile, and the
/// controls beside them are separate targets. Lists put a rule between rows.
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
        .padding(.vertical, 8)
    }
}

struct FollowButton: View {
    enum Prominence {
        /// A little larger, for the one main action on a profile.
        case primary
        /// Row size, beside a person in a list.
        case row
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var user: UserProfile
    var isFollowing: Bool
    var prominence: Prominence = .row
    var onChange: (Bool) -> Void

    var body: some View {
        styledButton
            .accessibilityLabel(isFollowing ? "Following \(user.displayName). Tap to unfollow." : "Follow \(user.displayName)")
    }

    /// Not following: a dark pill that asks. Following: the word circled by the pen ring, like
    /// anything else that is on.
    private var styledButton: some View {
        AsyncButton(action: toggle) { label }.buttonStyle(.squish)
    }

    private var label: some View {
        let isLarge = prominence == .primary
        return ZStack {
            // Both states take the wider one's room, so nothing shifts when tapped.
            Text("Following").hidden()
            Text(isFollowing ? "Following" : "Follow")
                .foregroundStyle(isFollowing ? Theme.ink : Theme.onTint)
        }
        .font(isLarge ? .headline : .subheadline.weight(.semibold))
        .lineLimit(1)
        // At accessibility sizes the word may be wider than the screen, so it shrinks to fit
        // what it is given rather than running off the edge.
        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.6 : 1)
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        .padding(.horizontal, isLarge ? 20 : 16)
        .frame(minHeight: isLarge ? 42 : 36)
        .background { Capsule().fill(isFollowing ? Color.clear : Theme.ink) }
        .penRing(isFollowing, inset: EdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 10), stretch: true)
        .animation(Motion.pop, value: isFollowing)
        // A capsule in a 44pt target.
        .padding(.vertical, isLarge ? 1 : 4)
        .contentShape(Rectangle())
    }

    private func toggle() async throws {
        let follows = !isFollowing
        try await model.setFollowing(user, following: follows)
        onChange(follows)
    }
}
