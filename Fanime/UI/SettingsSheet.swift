import SwiftUI

/// The server's address, and the settings the server keeps for everyone.
struct SettingsSheet: View {
    let api: Api
    let onDone: (Api) -> Void
    @State private var address: String
    @State private var before: Settings?
    @State private var settings: Settings?
    @State private var problem: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss

    init(api: Api, onDone: @escaping (Api) -> Void) {
        self.api = api
        self.onDone = onDone
        _address = State(initialValue: api.base.hasPrefix("http://") ? String(api.base.dropFirst(7)) : api.base)
    }

    /// the settings below belong to the old server
    private var moved: Bool { serverAddress(address) != api.base }

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section {
                    TextField("Server address", text: $address).keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done)
                } header: { Text(verbatim: "Server address") } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let problem { Text(verbatim: problem).foregroundStyle(Color.bad) }
                        Text(verbatim: "The computer that runs fanime, on your own network. If its name does not work on this phone, use its IP address.")
                    }
                }
                if let shown = Binding($settings), !moved {
                    SwiftUI.Section {
                        LabeledContent("AniList user") { TextField("Name", text: shown.aniListUser).multilineTextAlignment(.trailing).autocorrectionDisabled().textInputAutocapitalization(.never) }
                        Picker("Speed limit", selection: shown.rateLimitKBps) {
                            ForEach(Settings.speeds + (Settings.speeds.contains(shown.wrappedValue.rateLimitKBps) ? [] : [shown.wrappedValue.rateLimitKBps]), id: \.self) { Text(verbatim: Settings.speed($0)).tag($0) }
                        }
                        Toggle("Auto-download every \(shown.wrappedValue.autoDlIntervalMin ?? 30) min", isOn: shown.autoDlEnabled)
                    } header: { Text(verbatim: "Downloads on the server") } footer: { Text(verbatim: "These count for everyone who uses this server.") }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(saving) }
            }
        }
        .tint(.brand)
        .preferredColorScheme(.dark)
        .task {
            before = try? await api.settings()
            settings = before
        }
        .onChange(of: address) { problem = nil }
    }

    private func save() {
        guard let new = serverAddress(address) else { return problem = "This is not an address. Example: mf-asus.local:3002" }
        if moved {
            Server.address = new
            onDone(Api(base: new))
            return dismiss()
        }
        guard var settings, settings != before else { return dismiss() }
        settings.autoDlIntervalMin = nil // shown only
        saving = true
        Task {
            do {
                try await api.save(settings)
                onDone(api)
                dismiss()
            } catch {
                problem = "Not saved: \(error.localizedDescription)"
            }
            saving = false
        }
    }
}
