import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ServerDashboard: View {
    /// A single "Preview in App" target — the primary endpoint or one
    /// additional mount's own address — for the in-app browser sheet.
    /// `Identifiable` by its own URL so `.sheet(item:)` can present it.
    private struct PreviewTarget: Identifiable {
        let url: URL
        var id: URL { url }
    }

    @State private var isChoosingFolder = false
    @State private var isChoosingAdditionalFolder = false
    @State private var didRestore = false
    @State private var didCopyEndpoint = false
    @State private var previewTarget: PreviewTarget?
    @State private var requestCount = 0
    @State private var bytesTransferred = 0
    @State private var rejectedConnectionCount = 0
    @State private var recentEntries: [RequestLogEntry] = []
    @State private var phpDiagnosticEntries: [PHPDiagnosticEntry] = []
    // @Bindable, not `let`: the profile picker and password field need a
    // Binding into coordinator's properties. Plain @Observable property
    // access (as every other property here already uses) still tracks
    // changes for re-rendering either way - this only adds the $-projection.
    @Bindable var coordinator: ServerCoordinator

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private var canStart: Bool {
        switch coordinator.state {
        case .ready, .error, .unavailable: true
        default: false
        }
    }

    private var isBusy: Bool {
        if case .starting = coordinator.state { return true }
        return false
    }

    private var isRunning: Bool {
        if case .running = coordinator.state { return true }
        return false
    }

    private var endpoint: String? {
        if case .running(let endpoint) = coordinator.state { return endpoint }
        return nil
    }

    private var endpointURL: URL? {
        endpoint.flatMap(URL.init(string:))
    }

    private var serverStatusText: String {
        switch coordinator.state {
        case .noFolder: "No folder selected"
        case .ready: "Stopped"
        case .starting: "Starting…"
        case .running: "Running"
        case .error(let message): message
        case .unavailable: "Stopped"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                overviewSection
                serverSection
                if isRunning {
                    connectionMetrics
                }
                folderSection
                connectionsSection
                additionalMountsSection
                if isRunning {
                    alternateAddressesSection
                    recentRequestsSection
                    if coordinator.phpExecutionEnabled {
                        phpDiagnosticsSection
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(iServePalette.canvas.ignoresSafeArea())
            .environment(\.defaultMinListRowHeight, 54)
            .navigationTitle("iServe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isRunning ? iServePalette.mint : Color.secondary)
                            .frame(width: 7, height: 7)
                        Text(isRunning ? "LIVE" : "OFFLINE")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(1.2)
                    }
                    .foregroundStyle(isRunning ? iServePalette.mint : iServePalette.muted)
                    .accessibilityElement(children: .combine)
                }
            }
            .tint(iServePalette.mint)
            .preferredColorScheme(.dark)
            .onChange(of: endpoint) { _, _ in didCopyEndpoint = false }
            .task {
                guard !didRestore else { return }
                didRestore = true
                coordinator.restoreFolder()
                coordinator.folders.restoreMounts()
            }
            .task(id: isRunning) {
                await pollRequestLog()
            }
            .fileImporter(isPresented: $isChoosingFolder,
                          allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { coordinator.selectFolder(url) }
                case .failure(let error):
                    coordinator.folders.reportPickerFailure(error)
                }
            }
            .fileImporter(isPresented: $isChoosingAdditionalFolder,
                          allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { coordinator.folders.addMount(url) }
                case .failure(let error):
                    coordinator.folders.reportPickerFailure(error)
                }
            }
            .sheet(item: $previewTarget) { target in
                InAppBrowserSheet(url: target.url, password: coordinator.requiresPassword ? coordinator.password : nil)
            }
        }
    }

    private func pollRequestLog() async {
        guard isRunning, let log = coordinator.requestLog else {
            requestCount = 0
            bytesTransferred = 0
            rejectedConnectionCount = 0
            recentEntries = []
            phpDiagnosticEntries = []
            return
        }
        let diagnosticsLog = coordinator.phpDiagnosticsLog
        while !Task.isCancelled {
            let snapshot = await log.snapshot()
            requestCount = snapshot.totalRequests
            bytesTransferred = snapshot.totalBytes
            rejectedConnectionCount = snapshot.rejectedConnections
            recentEntries = snapshot.entries
            phpDiagnosticEntries = await diagnosticsLog?.snapshot() ?? []
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    @ViewBuilder
    private var overviewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("YOUR PRIVATE SERVER")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(iServePalette.mint)
                        Text(isRunning ? "You're on air." : "Ready when you are.")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .tracking(-0.8)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(isRunning ? "Your files are available on your network." : "Your files. Your device. Your control.")
                            .font(.subheadline)
                            .foregroundStyle(iServePalette.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: isRunning ? "network.badge.shield.half.filled" : "externaldrive.badge.wifi")
                        .font(.system(size: 31, weight: .light))
                        .foregroundStyle(iServePalette.mint)
                        .frame(width: 64, height: 64)
                        .background(iServePalette.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 21))
                        .accessibilityHidden(true)
                }
                HStack(spacing: 9) {
                    Circle()
                        .fill(isRunning ? iServePalette.mint : (isBusy ? .orange : .gray))
                        .frame(width: 8, height: 8)
                    Text(isRunning ? "SERVER ONLINE" : isBusy ? "STARTING SERVER" : "SERVER OFFLINE")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .tracking(1.4)
                    Spacer()
                    Image(systemName: "lock.shield")
                    Text("On-device")
                        .font(.caption)
                }
                .foregroundStyle(iServePalette.muted)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.vertical, 18)
            .listRowBackground(
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        LinearGradient(
                            colors: [iServePalette.heroTop, iServePalette.heroBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
        }
        .listSectionSpacing(18)
    }

    @ViewBuilder
    private var connectionMetrics: some View {
        Section {
            HStack(spacing: 12) {
                metricCard(
                    title: "REQUESTS",
                    value: requestCount.formatted(),
                    symbol: "arrow.up.right.arrow.down.left",
                    hint: "This session"
                )
                metricCard(
                    title: "TRANSFERRED",
                    value: Self.byteFormatter.string(fromByteCount: Int64(bytesTransferred)),
                    symbol: "arrow.up.right",
                    hint: "This session"
                )
            }
            .listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
            .listRowBackground(Color.clear)
        } header: {
            sectionHeading("LIVE ACTIVITY", symbol: "waveform.path")
        }
    }

    private func metricCard(title: String, value: String, symbol: String, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.3)
                Spacer()
                Image(systemName: symbol)
            }
            .foregroundStyle(iServePalette.muted)
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .monospacedDigit()
            Text(hint)
                .font(.caption2)
                .foregroundStyle(iServePalette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .background(iServePalette.surface, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    private func sectionHeading(_ name: String, symbol: String) -> some View {
        Label(name, systemImage: symbol)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(1.3)
            .foregroundStyle(iServePalette.muted)
    }

    @ViewBuilder
    private var folderSection: some View {
        Section {
            Label(coordinator.folders.folderName ?? "No folder selected", systemImage: "folder")
            Button("Choose Folder", systemImage: "folder.badge.plus") {
                isChoosingFolder = true
            }
            .disabled(isBusy || isRunning)
            if coordinator.folders.hasSavedFolder {
                Button("Retry Saved Folder", systemImage: "arrow.clockwise") {
                    coordinator.restoreFolder()
                }
                .disabled(isBusy || isRunning)
                Button("Forget Folder", role: .destructive) {
                    coordinator.forgetFolder()
                }
                .disabled(isBusy || isRunning)
            }
            if let message = coordinator.folders.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Folder error: \(message)")
            }
        } header: {
            sectionHeading("SHARED FOLDER", symbol: "folder")
        } footer: {
            Text("The selected folder is remembered on this device. You can change or forget it at any time.")
        }
    }

    /// Additional mounts (v0.3, `docs/adr/0007-multiple-mounted-folders.md`)
    /// are always read/download only, regardless of the chosen profile —
    /// the footer says so plainly, since the "Full Access" warning above
    /// only ever applies to the shared folder.
    @ViewBuilder
    private var additionalMountsSection: some View {
        Section {
            ForEach(coordinator.folders.additionalMounts) { mount in
                Label(mount.name, systemImage: "folder.badge.plus")
                    .swipeActions {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            coordinator.folders.removeMount(named: mount.name)
                        }
                        .disabled(isBusy || isRunning)
                    }
            }
            Button("Add Another Folder", systemImage: "plus") {
                isChoosingAdditionalFolder = true
            }
            .disabled(isBusy || isRunning)
        } header: {
            sectionHeading("ADDITIONAL FOLDERS", symbol: "square.stack")
        } footer: {
            Text("Each additional folder is served at its own address, browse/download only — never writable, regardless of the server profile above. Adding or removing one only takes effect the next time the server starts.")
        }
    }

    @ViewBuilder
    private var serverSection: some View {
        Section {
            Picker("Profile", selection: $coordinator.profile) {
                ForEach(ServerProfile.selectable) { profile in
                    Text(profile.displayName).tag(profile)
                }
            }
            .disabled(isBusy || isRunning)
            Text(coordinator.profile.summary)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Toggle("Require Password", isOn: $coordinator.requiresPassword)
                .disabled(isBusy || isRunning)
            if coordinator.requiresPassword {
                SecureField("Password", text: $coordinator.password)
                    .disabled(isBusy || isRunning)
                    .textContentType(.password)
            }
            Toggle("Run PHP Scripts", isOn: $coordinator.phpExecutionEnabled)
                .disabled(isBusy || isRunning)
            LabeledContent("Status", value: serverStatusText)
            if isRunning {
                Button(action: { coordinator.stop() }) {
                    Label("Stop Server", systemImage: "stop.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(iServePalette.danger)
                .listRowBackground(iServePalette.surface)
            } else {
                Button(action: { coordinator.start() }) {
                    Label(isBusy ? "Starting…" : "Start Server", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(iServePalette.mint)
                .foregroundStyle(iServePalette.canvas)
                .disabled(!canStart)
                .accessibilityHint(canStart
                    ? "Starts serving the selected folder to your local network."
                    : "Choose a folder before starting the server.")
            }
        } header: {
            sectionHeading("SERVER CONTROLS", symbol: "server.rack")
        } footer: {
            Text(serverSectionFooterText)
        }
    }

    private var serverSectionFooterText: String {
        var lines = [
            coordinator.profile.allowsUploads
            ? "Keep iServe open while sharing. Anyone who can reach this address can add files to the selected folder."
            : "Keep iServe open while sharing. Serving stops when the app is no longer active."
        ]
        if coordinator.profile.allowsWebDAVWrites {
            lines.append(
                "Full Access also lets a connected WebDAV client overwrite, move, or delete files and folders in the selected folder — including replacing existing files without a prompt."
            )
        }
        if coordinator.requiresPassword {
            lines.append(
                "A password prompt will appear before anyone can connect. iServe has no encryption, so only rely on this on networks you trust — not open/public Wi-Fi."
            )
        }
        if coordinator.phpExecutionEnabled {
            lines.append(
                "PHP files (including index.php) will run instead of downloading as plain text. Scripts can only read and write inside the selected folder, can't reach the network or run other programs, and are stopped if they run too long."
            )
        }
        return lines.joined(separator: " ")
    }

    @ViewBuilder
    private var connectionsSection: some View {
        Section {

            if let endpoint {
                Label(endpoint, systemImage: "network")
                    .textSelection(.enabled)
                Button(didCopyEndpoint ? "Copied" : "Copy Address", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = endpoint
                    didCopyEndpoint = true
                }
                Button("Preview in App", systemImage: "safari") {
                    guard let endpointURL else { return }
                    previewTarget = PreviewTarget(url: endpointURL)
                }
                if case .published(let name) = coordinator.bonjourState {
                    Label(name, systemImage: "dot.radiowaves.left.and.right")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Also discoverable on the local network as \(name)")
                }
                DisclosureGroup("Show QR Code") {
                    QRCodeView(string: endpoint)
                        .frame(maxWidth: 220)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                }
                Text("Open this address from another device on the same network.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                LabeledContent("Requests", value: "\(requestCount)")
                LabeledContent("Transferred", value: Self.byteFormatter.string(fromByteCount: Int64(bytesTransferred)))
                if rejectedConnectionCount > 0 {
                    Label("\(rejectedConnectionCount) connection(s) turned away by server limits", systemImage: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                        .font(.footnote)
                        .accessibilityLabel("\(rejectedConnectionCount) connections turned away by server limits this session")
                }
                ForEach(coordinator.folders.additionalMounts) { mount in
                    let mountEndpoint = endpoint + "\(mount.name)/"
                    VStack(alignment: .leading, spacing: 4) {
                        Label(mountEndpoint, systemImage: "folder.badge.plus")
                            .textSelection(.enabled)
                            .accessibilityLabel("\(mount.name): \(mountEndpoint)")
                        if let mountURL = URL(string: mountEndpoint) {
                            Button("Preview in App", systemImage: "safari") {
                                previewTarget = PreviewTarget(url: mountURL)
                            }
                            .font(.footnote)
                        }
                    }
                }
            } else {
                Text("No listening endpoint")
                    .foregroundStyle(.secondary)
                Text("Local addresses will appear here when the server is ready. Public connectivity depends on your network.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            sectionHeading("CONNECT & SHARE", symbol: "network")
        }
    }

    @ViewBuilder
    private var alternateAddressesSection: some View {
        let entries = coordinator.alternateEndpoints
        if !entries.isEmpty {
            Section {
                ForEach(entries) { entry in
                    Label(entry.copyValue, systemImage: entry.address.family == .ipv4 ? "wifi" : "wifi.circle")
                        .textSelection(.enabled)
                        .accessibilityLabel("\(entry.address.interfaceName): \(entry.copyValue)")
                }
            } header: {
                sectionHeading("OTHER ADDRESSES", symbol: "wifi")
            } footer: {
                Text("Other network interfaces this device has. Use one of these if the main address above isn't reachable.")
            }
        }
    }

    @ViewBuilder
    private var recentRequestsSection: some View {
        Section {

            if recentEntries.isEmpty {
                Text("No requests yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recentEntries.prefix(10)) { entry in
                    RequestLogEntryRow(entry: entry)
                }
            }
        } header: {
            sectionHeading("RECENT REQUESTS", symbol: "clock.arrow.circlepath")
        }
    }

    /// Only shown while `phpExecutionEnabled` is on -- the ROADMAP's "PHP
    /// diagnostics console" deliverable: `display_errors` is always off
    /// (ADR-0009), so a script's warnings/notices/uncaught-exception
    /// messages are otherwise invisible to whoever is running the server.
    /// Unlike `recentRequestsSection`, entries are unsanitized (may include
    /// a local file path) -- fine here since this never leaves the device.
    @ViewBuilder
    private var phpDiagnosticsSection: some View {
        Section {
            if phpDiagnosticEntries.isEmpty {
                Text("No PHP diagnostics yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(phpDiagnosticEntries.prefix(10)) { entry in
                    PHPDiagnosticEntryRow(entry: entry)
                }
            }
        } header: {
            sectionHeading("PHP DIAGNOSTICS", symbol: "terminal")
        } footer: {
            Text("Warnings and errors from your PHP scripts, kept on this device only. Never shown to anyone connecting to the server.")
        }
    }
}

private struct RequestLogEntryRow: View {
    let entry: RequestLogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("\(entry.method) \(entry.path)")
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("\(entry.status)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(entry.status < 400 ? Color.secondary : Color.orange)
            }
            Text(entry.date, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private struct PHPDiagnosticEntryRow: View {
    let entry: PHPDiagnosticEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text((entry.scriptPath as NSString).lastPathComponent)
                .font(.callout)
                .lineLimit(1)
            Text(entry.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(4)
                .textSelection(.enabled)
            Text(entry.date, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ServerDashboard(coordinator: ServerCoordinator())
}

private enum iServePalette {
    static let canvas = Color(red: 0.045, green: 0.067, blue: 0.098)
    static let surface = Color(red: 0.087, green: 0.122, blue: 0.165)
    static let heroTop = Color(red: 0.10, green: 0.24, blue: 0.29)
    static let heroBottom = Color(red: 0.065, green: 0.105, blue: 0.16)
    static let mint = Color(red: 0.39, green: 0.89, blue: 0.78)
    static let muted = Color(red: 0.67, green: 0.76, blue: 0.80)
    static let danger = Color(red: 0.78, green: 0.29, blue: 0.31)
}
