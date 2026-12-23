import SwiftUI

struct EditProfileSheet: View {
    private enum Field {
        case name, username
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: UserProfile
    @State private var displayName: String
    @State private var username: String
    @State private var usernameEdited = false
    /// What the backend said about the last save, such as a username that is taken.
    @State private var saveError: String?
    @State private var isSaving = false
    @FocusState private var focus: Field?

    init(profile: UserProfile) {
        original = profile
        _displayName = State(initialValue: profile.displayName)
        _username = State(initialValue: profile.username)
    }

    // MARK: Derived state

    private var cleanedUsername: String { username.trimmed.lowercased() }

    /// The pattern decides. The reasons only explain it.
    private var usernameProblem: String? {
        let name = cleanedUsername
        if name.range(of: "^[a-z0-9_.]{3,24}$", options: .regularExpression) != nil { return nil }
        if name.range(of: "[^a-z0-9_.]", options: .regularExpression) != nil {
            return "Only letters a to z, numbers, dots and underscores."
        }
        return name.count < 3 ? "Use at least 3 characters." : "Use 24 characters or fewer."
    }

    private var hasChanges: Bool {
        displayName.trimmed != original.displayName || cleanedUsername != original.username
    }

    private var canSave: Bool {
        hasChanges && !isSaving && !displayName.isBlank && usernameProblem == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    avatar
                    nameField
                    usernameField
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
                .disabled(isSaving)
            }
            .partialSheetBackground()
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().accessibilityLabel("Saving")
                    } else {
                        Button("Save") { save() }.disabled(!canSave)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(hasChanges || isSaving)
        // On the Profile's paper, never on glass.
        .environment(\.ground, .profile)
    }

    // MARK: Sections

    /// Follows the typed name, so the initials change as you type.
    private var avatar: some View {
        var preview = original
        preview.displayName = displayName
        return Avatar(profile: preview, size: 88).frame(maxWidth: .infinity)
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Display name")
            TextField("Display name", text: $displayName)
                .textContentType(.name)
                .submitLabel(.next)
                .focused($focus, equals: .name)
                .onSubmit { focus = .username }
                .inputField()
            if displayName.isBlank { problem("Enter a name.") }
        }
        .onChange(of: displayName) { saveError = nil }
    }

    private var usernameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Username")
            HStack(spacing: 2) {
                Text("@").foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                TextField("Username", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($focus, equals: .username)
                    .onSubmit { if canSave { save() } }
            }
            .inputField()
            usernameHelp
        }
        .onChange(of: username) { old, new in
            usernameEdited = true
            saveError = nil
            // Rewriting the text can move the cursor to the end, so only do it while typing there.
            if new.hasPrefix(old) { username = new.lowercased() }
        }
        .onChange(of: focus) { old, _ in
            if old == .username { username = username.lowercased() }
        }
    }

    @ViewBuilder
    private var usernameHelp: some View {
        if let saveError {
            problem(saveError)
        } else if usernameEdited, let usernameProblem {
            problem(usernameProblem)
        } else {
            Text("3–24 characters: lowercase letters, numbers, dots and underscores. This is how people find you.")
                .font(.footnote).foregroundStyle(Theme.inkSoft)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        // The field itself carries the same name for VoiceOver.
        Text(text).font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSoft).padding(.leading, 4).accessibilityHidden(true)
    }

    private func problem(_ text: String) -> some View {
        Label {
            Text(text).foregroundStyle(Theme.ink)
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.warning)
        }
        .font(.footnote)
    }

    // MARK: Actions

    private func save() {
        let (name, username) = (displayName.trimmed, cleanedUsername)
        saveError = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await model.updateProfile {
                    $0.displayName = name
                    $0.username = username
                }
                dismiss()
            } catch {
                saveError = error.localizedDescription
                AccessibilityNotification.Announcement(error.localizedDescription).post()
            }
        }
    }
}
