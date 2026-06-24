import SwiftUI

struct ContentView: View {
    @State private var viewModel = ScannerViewModel()
    @State private var selectedPage: ScannedPage?

    var body: some View {
        NavigationSplitView {
            sidebarView
                .navigationSplitViewColumnWidth(min: 240, ideal: 280)
        } detail: {
            detailView
        }
        .task { await viewModel.detectScanners() }
        .alert("Scanner Error", isPresented: $viewModel.showError) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "Unknown error")
        }
        .sheet(item: $selectedPage) { page in
            PagePreviewView(page: page)
        }
        .overlay(alignment: .bottom) {
            if viewModel.showToast {
                Text(viewModel.toastMessage)
                    .font(.callout)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .cornerRadius(8)
                    .shadow(radius: 4)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: viewModel.showToast)
        .background(GlobalTapCatcher {
            NSApp.keyWindow?.makeFirstResponder(nil)
        })
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            scannerSelectorSection
            Divider().padding(.vertical, 8)
            settingsSection
            Divider().padding(.vertical, 8)
            scanButtonSection
            Divider().padding(.vertical, 8)
            outputSection
            Spacer()
        }
        .padding()
    }

    private var scannerSelectorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Scanner").font(.headline)
                Spacer()
                Button("Refresh") {
                    Task { await viewModel.detectScanners() }
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .disabled(viewModel.isScanning)
            }

            if !viewModel.scanimageAvailable {
                Label("scanimage not found. Install: brew install sane-backends",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            } else if viewModel.isDetecting {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.6)
                    Text("Detecting scanners...").font(.caption).foregroundColor(.secondary)
                }
            } else if viewModel.devices.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text("No scanners found").font(.caption).foregroundColor(.secondary)
                }
            } else {
                Picker("Scanner", selection: $viewModel.selectedDevice) {
                    ForEach(viewModel.devices) { device in
                        Text(device.name).tag(device as ScannerDevice?)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            if viewModel.selectedDevice != nil {
                Toggle(isOn: Binding(
                    get: { viewModel.isPollingButton },
                    set: { enabled in
                        viewModel.setPollingPreference(enabled)
                    }
                )) {
                    HStack(spacing: 4) {
                        if viewModel.isPollingButton {
                            Image(systemName: "button.programmable")
                                .symbolEffect(.pulse, options: .repeating)
                        } else {
                            Image(systemName: "button.programmable")
                        }
                        Text("Listen for scanner button")
                            .font(.caption)
                    }
                }
                .onChange(of: viewModel.selectedDevice) { _, newDevice in
                    if newDevice == nil {
                        viewModel.stopButtonPolling()
                    }
                }
            }
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Settings").font(.headline)

            HStack {
                Text("Mode:")
                Picker("Mode", selection: $viewModel.settings.mode) {
                    ForEach(ScanMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            HStack {
                Text("Resolution:")
                Picker("Resolution", selection: $viewModel.settings.resolution) {
                    ForEach(ScanSettings.availableResolutions, id: \.self) { res in
                        Text("\(res) dpi").tag(res)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            Toggle("Duplex (both sides)", isOn: $viewModel.settings.duplex)
                .disabled(viewModel.isScanning)
                .font(.callout)

            if viewModel.settings.duplex {
                Toggle("Auto remove blank back pages", isOn: $viewModel.settings.autoRemoveBlankBack)
                    .font(.caption)
                    .disabled(viewModel.isScanning)
                    .padding(.leading, 20)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Toggle("Auto", isOn: $viewModel.settings.autoBrightness)
                        .font(.caption)
                        .controlSize(.small)
                    Text("Brightness: \(viewModel.settings.brightness)")
                        .font(.callout)
                    Spacer()
                }
                Slider(value: Binding(
                    get: { Double(viewModel.settings.brightness) },
                    set: { viewModel.settings.brightness = Int($0) }
                ), in: -127...127, step: 1)
                .disabled(viewModel.settings.autoBrightness)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Toggle("Auto", isOn: $viewModel.settings.autoContrast)
                        .font(.caption)
                        .controlSize(.small)
                    Text("Contrast: \(viewModel.settings.contrast)")
                        .font(.callout)
                    Spacer()
                }
                Slider(value: Binding(
                    get: { Double(viewModel.settings.contrast) },
                    set: { viewModel.settings.contrast = Int($0) }
                ), in: -127...127, step: 1)
                .disabled(viewModel.settings.autoContrast)
            }
        }
    }

    private var scanButtonSection: some View {
        VStack(spacing: 8) {
            if viewModel.isScanning {
                Button(action: { viewModel.stopScan() }) {
                    Label("Stop Scanning", systemImage: "stop.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)

                if !viewModel.progressMessage.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.7)
                        Text(viewModel.progressMessage).font(.caption)
                    }
                    .foregroundColor(.secondary)
                }
            } else {
                Button(action: { viewModel.startScan() }) {
                    Label("Scan", systemImage: "doc.text.fill.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.large)
                .disabled(!viewModel.canStartScan)
                .keyboardShortcut(.return, modifiers: [.command])
            }
        }
    }

    // MARK: - Detail

    private var detailView: some View {
        VStack(spacing: 0) {
            if let preview = viewModel.currentPreview, viewModel.isScanning {
                scanningPreviewView(preview)
            }

            if viewModel.scannedPages.isEmpty && !viewModel.isScanning {
                emptyStateView
            } else if !viewModel.scannedPages.isEmpty {
                pageGridView
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.clearPages()
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(viewModel.scannedPages.isEmpty)
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("Select a scanner and press Scan")
                .font(.title3)
                .foregroundColor(.secondary)
            Text("Load paper into the document feeder.\nThe scanner will automatically feed and scan all pages.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Output").font(.headline)

            Picker("Format", selection: $viewModel.settings.output.format) {
                ForEach(OutputFormat.allCases, id: \.self) { fmt in
                    Text(fmt.displayName).tag(fmt)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if viewModel.settings.output.format == .jpeg {
                HStack {
                    Text("Quality: \(Int(viewModel.settings.output.jpegQuality * 100))%")
                        .font(.caption)
                    Slider(value: $viewModel.settings.output.jpegQuality, in: 0.05...1.0, step: 0.05)
                }
            }

            HStack {
                Text("Prefix:")
                    .font(.callout)
                TextField("Prefix", text: $viewModel.settings.output.filenamePrefix)
                    .textFieldStyle(.roundedBorder)
                    .onExitCommand { NSApp.keyWindow?.makeFirstResponder(nil) }
            }

            HStack(spacing: 4) {
                let path = viewModel.settings.output.outputFolderPath
                    .flatMap { $0.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
                    ?? "~/Pictures/Scans"
                Text(path)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Browse") {
                    viewModel.selectOutputFolder()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }

            if viewModel.scannedPages.isEmpty {
                Text(viewModel.compositeFilename)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(4)
            } else {
                let urls = viewModel.compositeFileURLs()
                if urls.count == 1 {
                    Text(urls[0].lastPathComponent)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(4)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
                            Text(url.lastPathComponent)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(4)
                }
            }

            Button(action: { _ = viewModel.save() }) {
                Label("Save", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.scannedPages.isEmpty)
        }
    }

    private func scanningPreviewView(_ image: NSImage) -> some View {
        VStack(spacing: 0) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxHeight: 240)
                .padding(4)
                .background(Color(nsColor: .controlBackgroundColor))
            Divider()
        }
    }

    private var pageGridView: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)],
                spacing: 12
            ) {
                ForEach(Array(viewModel.scannedPages.enumerated()), id: \.element.id) { index, page in
                    PageThumbnailView(
                        page: page,
                        onTap: { selectedPage = page },
                        onDelete: {
                            if let idx = viewModel.scannedPages.firstIndex(where: { $0.id == page.id }) {
                                viewModel.removePage(at: idx)
                            }
                        }
                    )
                    .draggable(page.id.uuidString)
                    .dropDestination(for: String.self) { items, _ in
                        guard let uuidString = items.first,
                              let sourceId = UUID(uuidString: uuidString),
                              let source = viewModel.scannedPages.firstIndex(where: { $0.id == sourceId }),
                              let dest = viewModel.scannedPages.firstIndex(where: { $0.id == page.id }),
                              source != dest
                        else { return false }
                        viewModel.movePage(from: source, to: dest)
                        return true
                    }
                }
            }
            .padding(16)
        }
    }
}

struct GlobalTapCatcher: NSViewRepresentable {
    let onTap: () -> Void
    func makeNSView(context: Context) -> NSView {
        let v = TapCatcherView()
        v.onTap = onTap
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

final class TapCatcherView: NSView {
    var onTap: (() -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let event = NSApp.currentEvent, event.type == .leftMouseDown {
            DispatchQueue.main.async { self.onTap?() }
        }
        return nil
    }
}

