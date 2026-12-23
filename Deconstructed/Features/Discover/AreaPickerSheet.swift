import SwiftUI
import UIKit

/// Choose where searches and the map are centred: an area typed by hand, the device's
/// location, or an area used before. Every choice applies and closes the sheet. The manual
/// route means nothing depends on granting location access.
struct AreaPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var text = ""
    @State private var lookUpTask: Task<Void, Never>?
    @State private var isLooking = false
    @State private var errorMessage: String?
    /// True once the person has asked to use their location and the system is asking them.
    @State private var isAskingForAccess = false

    private var location: LocationService { model.location }

    private var demoAreas: [NamedArea] {
        model.isDemo ? DemoCatalog.areas.map { NamedArea(name: $0.name, coordinate: $0.coordinate) } : []
    }

    /// Without the demo's own areas, which have a list of their own. The area in use is always
    /// here, even when the list was cleared after it was chosen.
    private var recentAreas: [NamedArea] {
        var areas = location.recentAreas
        if let manual = location.manualArea, !areas.contains(where: { $0.name == manual.name }) {
            areas.insert(manual, at: 0)
        }
        let listed = Set(demoAreas.map(\.name))
        return areas.filter { !listed.contains($0.name) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    entry
                    choices
                }
                .padding(Theme.spacing)
            }
            .partialSheetBackground()
            .navigationTitle("Search area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: text) { errorMessage = nil }
        .onChange(of: location.access) { _, access in
            if isAskingForAccess, access == .granted { dismiss() }
            isAskingForAccess = false
        }
        .onDisappear { lookUpTask?.cancel() }
    }

    // MARK: Typing an area

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            field
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(Theme.warning)
            }
            if !text.isBlank {
                Button(action: lookUp) {
                    AreaRow(symbol: "mappin.and.ellipse", title: "Use “\(text.trimmed)”") {
                        if isLooking { ProgressView().accessibilityLabel("Looking for this area") }
                    }
                }
                .buttonStyle(.plain)
                .disabled(isLooking)
                .card(padding: 0)
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
            TextField("Neighbourhood, city or postcode", text: $text)
                .submitLabel(.search)
                .onSubmit(lookUp)
                .disabled(isLooking)
                .accessibilityLabel("Area to search")
            if !text.isEmpty, !isLooking {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // A full-size target that doesn't make the field taller.
                .padding(.vertical, -11)
                .padding(.trailing, -14)
                .accessibilityLabel("Clear text")
            }
        }
        .inputField()
    }

    // MARK: Choosing an area

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            deviceRow
            group("Recent", areas: recentAreas)
            group("Demo neighbourhoods", detail: "Where the invented restaurants are", areas: demoAreas)
        }
        .card(padding: 0)
        // A choice made now would be overwritten when the typed area is found.
        .disabled(isLooking)
    }

    @ViewBuilder
    private var deviceRow: some View {
        switch location.access {
        case .granted:
            let isActive = location.manualArea == nil
            Button {
                location.useDeviceLocation()
                dismiss()
            } label: {
                AreaRow(symbol: "location.fill", title: "Current location") { checkmark(isActive) }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isActive ? [.isSelected] : [])
        case .notDetermined:
            Button {
                isAskingForAccess = true
                location.useDeviceLocation()
            } label: {
                AreaRow(symbol: "location", title: "Current location", detail: "Asks for permission") { EmptyView() }
            }
            .buttonStyle(.plain)
        case .denied:
            AreaRow(symbol: "location.slash", title: "Current location", detail: "Off in Settings") {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text("Open Settings")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.tint)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
            }
        }
    }

    @ViewBuilder
    private func group(_ title: String, detail: String? = nil, areas: [NamedArea]) -> some View {
        if !areas.isEmpty {
            RowDivider()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dataKey).foregroundStyle(Theme.inkSoft).accessibilityAddTraits(.isHeader)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft) }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 4)
            ForEach(areas, id: \.name) { area in
                if area.name != areas.first?.name { RowDivider(inset: 48) }
                areaRow(area)
            }
        }
    }

    private func areaRow(_ area: NamedArea) -> some View {
        let isActive = location.manualArea?.name == area.name
        return Button {
            location.manualArea = area
            dismiss()
        } label: {
            AreaRow(symbol: "mappin.and.ellipse", title: area.name) { checkmark(isActive) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    @ViewBuilder
    private func checkmark(_ isActive: Bool) -> some View {
        if isActive {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint)
                .accessibilityHidden(true)
        }
    }

    private func lookUp() {
        guard !text.isBlank, !isLooking else { return }
        isLooking = true
        errorMessage = nil
        lookUpTask = Task {
            defer { isLooking = false }
            do {
                try await location.setManualArea(matching: text)
                dismiss()
            } catch {
                errorMessage = "Couldn't find that area. Check the spelling or try a nearby city."
            }
        }
    }
}

/// One choice in the area sheet.
private struct AreaRow<Trailing: View>: View {
    var symbol: String
    var title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.inkSoft)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static func secondary(tint: Color) -> SecondaryButtonStyle { SecondaryButtonStyle(tint: tint) }
}
