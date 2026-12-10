import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct EMBSApp: App {
    var body: some Scene {
        Window("eMBS File Generator", id: "generator") {
            GeneratorView()
        }
        .windowResizability(.contentMinSize)
    }
}

struct GeneratorView: View {
    @State private var settings = BillingSettings.load()
    @State private var file: FlatFile?
    @State private var message = ""
    @State private var errorMessage: String?
    @State private var showingSettings = false
    @StateObject private var mail = MailDraft()

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let current = file.flatMap {
                BillingDates.calendar.isDate($0.generationDate, inSameDayAs: timeline.date) ? $0 : nil
            }
            VStack(alignment: .leading, spacing: 20) {
                heading(at: timeline.date)
                preview(current)
                actions(hasFile: current != nil)
                Text(message.isEmpty ? "Service dates use Eastern time." : message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(26)
            .frame(minWidth: 720)
        }
        .sheet(isPresented: $showingSettings) {
            BillingSettingsView(draft: settings) { updated in
                guard updated != settings else { return }
                settings = updated
                file = nil
                message = "Settings saved. Generate to use the updated values."
            }
        }
        .alert("eMBS File Generator", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func heading(at date: Date) -> some View {
        let period = BillingDates.period(BillingDates.serviceDays(before: date))
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Weekly eMBS File").font(.largeTitle.weight(.semibold))
                Text(period)
                    .font(.title3).foregroundStyle(.secondary)
                    .accessibilityLabel("Service period, " + period)
            }
            Spacer()
            Button { showingSettings = true } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }

    private func preview(_ current: FlatFile?) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                if let current {
                    Label("Validated · 7 records · 75 bytes each · CRLF", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color(nsColor: .systemGreen))
                    ScrollView(.horizontal) {
                        Text(current.records.joined(separator: "\n"))
                            .font(.system(size: 13, design: .monospaced))
                            .lineSpacing(5)
                            .fixedSize()
                            .textSelection(.enabled)
                            .padding(.vertical, 6)
                    }
                    Text(current.filename)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 9) {
                        Image(systemName: "doc.text").font(.system(size: 28))
                        Text(file == nil ? (settings.medicaid.isEmpty
                            ? "Enter your billing information in Settings to get started."
                            : "Generate the file to preview its seven records.")
                             : "The Eastern date changed. Generate a fresh file.")
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 182)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        } label: {
            Text("File Preview")
        }
    }

    private func actions(hasFile: Bool) -> some View {
        HStack(spacing: 10) {
            Button("Generate", action: generate)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            Button("Save…", action: save)
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!hasFile)
            Button("Email…", action: email)
                .disabled(!hasFile)
            Spacer()
        }
    }

    private func generate() {
        do {
            file = try FlatFile(settings: settings, now: Date())
            message = ""
        } catch {
            file = nil
            errorMessage = error.localizedDescription
        }
    }

    private func freshFile() throws -> FlatFile {
        guard let file, BillingDates.calendar.isDateInToday(file.generationDate) else {
            throw FileIssue("Generate a fresh file for today's Eastern date.")
        }
        return file
    }

    private func export(_ file: FlatFile) throws -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = file.filename
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        _ = try freshFile()
        guard url.lastPathComponent == file.filename else {
            throw FileIssue("Use the eMBS filename \(file.filename). You can choose any folder.")
        }
        try file.data.write(to: url, options: .atomic)
        return url
    }

    private func save() {
        do {
            let file = try freshFile()
            if let url = try export(file) {
                message = "Saved \(url.lastPathComponent) in \(url.deletingLastPathComponent().lastPathComponent)."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func email() {
        do {
            let file = try freshFile()
            let subject = "eMBS file · " + BillingDates.period(file.serviceDays)
            if let service = NSSharingService(named: .composeEmail) {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])
                let attachment = folder.appendingPathComponent(file.filename)
                do {
                    try file.data.write(to: attachment, options: .atomic)
                    if service.canPerform(withItems: [attachment]) {
                        service.recipients = settings.email.isEmpty ? [] : [settings.email]
                        service.subject = subject
                        message = "Opening email with the file attached…"
                        mail.compose(service, attachment: attachment) { result in
                            switch result {
                            case .success: message = "Email handed to your mail app. Review the draft before sending."
                            case .failure(let error):
                                try? FileManager.default.removeItem(at: folder)
                                message = ""
                                errorMessage = "Email handoff failed: \(error.localizedDescription) Save the file and attach it in your mail app."
                            }
                        }
                        return
                    }
                } catch {
                    try? FileManager.default.removeItem(at: folder)
                    throw error
                }
                try? FileManager.default.removeItem(at: folder)
            }

            message = "Save the file first, then attach it to the draft."
            guard let url = try export(file) else { return }
            var draft = URLComponents()
            draft.scheme = "mailto"
            draft.path = settings.email
            draft.queryItems = [URLQueryItem(name: "subject", value: subject)]
            guard let draftURL = draft.url, NSWorkspace.shared.open(draftURL) else {
                throw FileIssue("The file was saved. Open your mail app and attach \(file.filename).")
            }
            NSWorkspace.shared.activateFileViewerSelecting([url])
            message = "Attach the selected file from Finder to your email draft."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

final class MailDraft: NSObject, ObservableObject, NSSharingServiceDelegate {
    private var pending: [NSSharingService: (Result<Void, Error>) -> Void] = [:]

    func compose(_ service: NSSharingService, attachment: URL,
                 completion: @escaping (Result<Void, Error>) -> Void) {
        pending[service] = completion
        service.delegate = self
        service.perform(withItems: [attachment])
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        pending.removeValue(forKey: sharingService)?(.success(()))
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        pending.removeValue(forKey: sharingService)?(.failure(error))
    }
}

struct BillingSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: BillingSettings
    @State private var errorMessage = ""
    let onSave: (BillingSettings) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings").font(.title2.weight(.semibold))
            Form {
                Section("Billing") {
                    TextField("Medicaid number", text: $draft.medicaid)
                    TextField("Last name prefix", text: $draft.lastName)
                    TextField("First initial", text: $draft.firstInitial)
                    TextField("Contract number", text: $draft.contract)
                    TextField("Service code", text: $draft.serviceCode)
                    TextField("Units", text: $draft.units)
                    TextField("Group size", text: $draft.groupSize)
                    TextField("County", text: $draft.county)
                    TextField("UCR", text: $draft.rate)
                    TextField("Staff size", text: $draft.staffSize)
                }
                Section("Email") {
                    TextField("Recipient", text: $draft.email, prompt: Text("Optional"))
                }
            }
            if !errorMessage.isEmpty {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save Settings") {
                    do {
                        try draft.validate()
                        try draft.save()
                        onSave(draft)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 460)
    }
}
