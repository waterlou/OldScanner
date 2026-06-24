import Foundation
import AppKit
import Observation
import PDFKit

@MainActor
@Observable
final class ScannerViewModel {
    var devices: [ScannerDevice] = []
    var selectedDevice: ScannerDevice? {
        didSet { saveDeviceURI() }
    }
    var settings = ScanSettings() {
        didSet { saveSettings() }
    }
    var scannedPages: [ScannedPage] = []
    var isScanning = false
    var isDetecting = false
    var isPollingButton = false
    var pollingPreference: Bool {
        UserDefaults.standard.object(forKey: "pollingEnabled") as? Bool ?? true
    }
    var progressMessage = ""
    var currentPreview: NSImage?
    var errorMessage: String?
    var showError = false
    var showToast = false
    var toastMessage = ""

    private let service = ScanService.shared
    private var scanTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    init() {
        loadSettings()
    }

    var canStartScan: Bool {
        selectedDevice != nil && !isScanning && !isDetecting
    }

    var scanimageAvailable: Bool {
        service.isScanimageAvailable()
    }

    var pageCount: Int { scannedPages.count }

    func detectScanners() async {
        guard !isDetecting else { return }
        isDetecting = true
        errorMessage = nil
        do {
            let found = try await service.detectDevices()
            print("[ScannerApp] detectDevices returned \(found.count) device(s): \(found.map(\.name))")
            devices = found
            if devices.isEmpty {
                errorMessage = "No scanners found. Make sure the scanner is connected and powered on."
                showError = true
            } else {
                restoreDevice(from: devices)
            }
        } catch {
            print("[ScannerApp] detectDevices error: \(error)")
            errorMessage = error.localizedDescription
            showError = true
        }
        isDetecting = false
        if pollingPreference, selectedDevice != nil {
            startButtonPolling()
        }
    }

    func startButtonPolling() {
        guard let device = selectedDevice, !isPollingButton else { return }
        isPollingButton = true
        pollTask = Task { [weak self] in
            guard let self else { return }
            let deviceUri = device.uri
            print("[ScannerApp] Button polling started for \(device.name)")
            while !Task.isCancelled && self.isPollingButton {
                let pressed = await service.isStartButtonPressed(device: deviceUri)
                if pressed {
                    print("[ScannerApp] Start button pressed!")
                    await MainActor.run { [weak self] in
                        guard let self, !self.isScanning else { return }
                        self.startScan()
                    }
                }
                try? await Task.sleep(for: .seconds(1))
            }
            print("[ScannerApp] Button polling stopped")
        }
    }

    func stopButtonPolling() {
        isPollingButton = false
        pollTask?.cancel()
        pollTask = nil
    }

    func startScan() {
        guard let device = selectedDevice, !isScanning else { return }
        errorMessage = nil
        isScanning = true
        isPollingButton = false

        let settings = self.settings

        scanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let count = try await service.scanAllPages(
                    device: device.uri,
                    settings: settings,
                    onPage: { [weak self] data, pageNum, isBack in
                        let checkBlank = settings.autoRemoveBlankBack && isBack
                        let image = NSImage(data: data)
                        if checkBlank, let img = image, ScannedPage.isBlank(img) {
                            print("[ScannerApp] Skipped blank back page \(pageNum)")
                            return
                        }
                        Task { @MainActor [weak self] in
                            guard let self, let image else { return }
                            let page = ScannedPage(
                                image: image,
                                pageNumber: self.scannedPages.count + 1,
                                isBackSide: isBack
                            )
                            self.scannedPages.append(page)
                            self.currentPreview = image
                        }
                    },
                    onProgress: { [weak self] msg in
                        Task { @MainActor [weak self] in
                            self?.progressMessage = msg
                        }
                    }
                )
                await MainActor.run { [weak self] in
                    self?.progressMessage = "Scan complete — \(count) page\(count == 1 ? "" : "s")"
                }
            } catch ScanService.ScanError.cancelled {
                await MainActor.run { [weak self] in
                    self?.progressMessage = "Scan cancelled"
                }
            } catch ScanService.ScanError.noDocuments {
                await MainActor.run { [weak self] in
                    self?.errorMessage = "No documents in the scanner feeder. Load paper and try again."
                    self?.showError = true
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.errorMessage = error.localizedDescription
                    self?.showError = true
                }
            }
            await MainActor.run { [weak self] in
                self?.isScanning = false
                if self?.pollingPreference == true {
                    self?.startButtonPolling()
                }
            }
        }
    }

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        Task { await service.cancelCurrentScan() }
        isScanning = false
        progressMessage = "Scan cancelled"
        if pollingPreference {
            startButtonPolling()
        }
    }

    func setPollingPreference(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: "pollingEnabled")
        if enabled {
            startButtonPolling()
        } else {
            stopButtonPolling()
        }
    }

    func removePage(at index: Int) {
        guard index < scannedPages.count else { return }
        scannedPages.remove(at: index)
        renumberPages()
    }

    func movePage(from source: Int, to destination: Int) {
        guard source < scannedPages.count, destination <= scannedPages.count else { return }
        let page = scannedPages.remove(at: source)
        scannedPages.insert(page, at: min(destination, scannedPages.count))
        renumberPages()
    }

    func clearPages() {
        scannedPages.removeAll()
        currentPreview = nil
        progressMessage = ""
    }

    var compositeFilename: String {
        let date = DateFormatter()
        date.dateFormat = "yyyyMMdd_HHmmss"
        let ts = date.string(from: Date())
        let prefix = settings.output.filenamePrefix.trimmingCharacters(in: .whitespaces)
        let base = prefix.isEmpty ? "Scan" : prefix
        let ext = settings.output.format.fileExtension
        return "\(base)_\(ts).\(ext)"
    }

    func compositeFileURLs() -> [URL] {
        guard !scannedPages.isEmpty,
              let folder = settings.output.outputFolderPath.map({ URL(fileURLWithPath: $0) })
        else { return [] }

        let date = DateFormatter()
        date.dateFormat = "yyyyMMdd_HHmmss"
        let ts = date.string(from: Date())
        let prefix = settings.output.filenamePrefix.trimmingCharacters(in: .whitespaces)
        let base = prefix.isEmpty ? "Scan" : prefix
        let ext = settings.output.format.fileExtension

        if settings.output.format == .pdf {
            return [folder.appendingPathComponent("\(base)_\(ts).\(ext)")]
        }

        return scannedPages.indices.map { i in
            let pageSuffix = scannedPages.count == 1 ? "" : "_page_\(i + 1)"
            return folder.appendingPathComponent("\(base)_\(ts)\(pageSuffix).\(ext)")
        }
    }

    func selectOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Choose output folder for scanned files"
        panel.directoryURL = settings.output.outputFolderPath.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first

        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.output.outputFolderPath = url.path
        saveSettings()
    }

    func save() -> Bool {
        guard !scannedPages.isEmpty else { return false }

        var output = settings.output
        output.ensureDefaultFolder()
        guard let folderPath = output.outputFolderPath else { return false }
        let folder = URL(fileURLWithPath: folderPath)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let urls = compositeFileURLs()
        guard !urls.isEmpty else { return false }

        var ok = false
        switch output.format {
        case .pdf:
            ok = exportPDF(to: urls[0])
            if ok {
                showToastMessage("Saved \(urls[0].lastPathComponent)")
                clearPages()
            }
        case .png, .jpeg:
            ok = exportBitmaps(urls: urls, format: output.format, quality: output.jpegQuality)
            if ok {
                let count = urls.count
                showToastMessage("Saved \(count) file\(count == 1 ? "" : "s") to \(folder.lastPathComponent)")
                clearPages()
            }
        }
        return ok
    }

    private func showToastMessage(_ msg: String) {
        toastMessage = msg
        showToast = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.showToast = false
        }
    }

    private func exportBitmaps(urls: [URL], format: OutputFormat, quality: Double) -> Bool {
        var success = true
        for (i, url) in urls.enumerated() {
            guard i < scannedPages.count else { break }
            let page = scannedPages[i]
            guard let tiffData = page.image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiffData)
            else { success = false; continue }

            var data: Data?
            switch format {
            case .png:
                data = bitmap.representation(using: .png, properties: [:])
            case .jpeg:
                data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality])
            case .pdf:
                break
            }

            guard let data else { success = false; continue }
            do {
                try data.write(to: url)
            } catch {
                errorMessage = "Failed to save \(url.lastPathComponent): \(error.localizedDescription)"
                showError = true
                success = false
            }
        }
        return success
    }

    func exportPDF(to url: URL) -> Bool {
        guard !scannedPages.isEmpty else { return false }

        let pdfDocument = PDFDocument()

        for page in scannedPages {
            guard let pdfPage = PDFPage(image: page.image) else { continue }
            pdfDocument.insert(pdfPage, at: pdfDocument.pageCount)
        }

        return pdfDocument.write(to: url)
    }

    func exportTIFF(to url: URL) -> Bool {
        guard !scannedPages.isEmpty else { return false }

        let images = scannedPages.map { $0.image }
        guard let tiffData = NSBitmapImageRep.tiffRepresentation(from: images) else {
            return false
        }

        do {
            try tiffData.write(to: url)
            return true
        } catch {
            errorMessage = "Failed to save TIFF: \(error.localizedDescription)"
            showError = true
            return false
        }
    }

    // MARK: - Private

    private func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: "scanSettings")
    }

    private func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: "scanSettings"),
              let loaded = try? JSONDecoder().decode(ScanSettings.self, from: data)
        else { return }
        settings = loaded
    }

    private func saveDeviceURI() {
        UserDefaults.standard.set(selectedDevice?.uri, forKey: "lastDeviceURI")
    }

    func restoreDevice(from devices: [ScannerDevice]) {
        guard let savedURI = UserDefaults.standard.string(forKey: "lastDeviceURI") else {
            selectedDevice = devices.first
            return
        }
        selectedDevice = devices.first { $0.uri == savedURI } ?? devices.first
    }

    private func renumberPages() {
        for i in scannedPages.indices {
            scannedPages[i] = ScannedPage(
                image: scannedPages[i].image,
                pageNumber: i + 1,
                isBackSide: scannedPages[i].isBackSide
            )
        }
    }
}

private extension NSBitmapImageRep {
    static func tiffRepresentation(from images: [NSImage]) -> Data? {
        guard !images.isEmpty else { return nil }
        var allData = Data()
        for image in images {
            guard let tiffData = image.tiffRepresentation else { continue }
            allData.append(tiffData)
        }
        return allData
    }
}
