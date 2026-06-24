import Foundation
import AppKit

actor ScanService {
    static let shared = ScanService()

    private let scanimagePath: String
    private var currentProcess: Process?

    enum ScanError: Error, LocalizedError {
        case scanimageNotFound
        case deviceNotFound(String)
        case scanFailed(String)
        case noDocuments
        case cancelled

        var errorDescription: String? {
            switch self {
            case .scanimageNotFound:
                "scanimage not found. Install SANE backends: brew install sane-backends"
            case .deviceNotFound(let name):
                "Scanner not found: \(name)"
            case .scanFailed(let message):
                "Scan failed: \(message)"
            case .noDocuments:
                "No documents in feeder"
            case .cancelled:
                "Scan cancelled"
            }
        }
    }

    private init() {
        let homebrewPath = "/opt/homebrew/bin/scanimage"
        let usrLocalPath = "/usr/local/bin/scanimage"

        if FileManager.default.isExecutableFile(atPath: homebrewPath) {
            scanimagePath = homebrewPath
        } else if FileManager.default.isExecutableFile(atPath: usrLocalPath) {
            scanimagePath = usrLocalPath
        } else {
            scanimagePath = homebrewPath
        }
    }

    func detectDevices() async throws -> [ScannerDevice] {
        let output = try await runScanimage(arguments: ["-L"])
        return parseDeviceList(output)
    }

    func scanAllPages(
        device: String,
        settings: ScanSettings,
        onPage: @escaping (Data, Int, Bool) -> Void,
        onProgress: @escaping (String) -> Void
    ) async throws -> Int {
        let batchDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("scannerapp_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: batchDir) }

        let batchPattern = batchDir.appendingPathComponent("%d.png").path

        var args: [String] = [
            "--device", device,
            "--source", settings.sourceOption,
            "--mode", settings.mode.rawValue,
            "--resolution", "\(settings.resolution)",
            "--format", "png",
            "-l", "0",
            "-t", "0",
            "-x", String(format: "%.1f", settings.pageWidth),
            "-y", String(format: "%.1f", settings.pageHeight),
            "--batch=\(batchPattern)",
            "--batch-start=1",
        ]
        if !settings.autoBrightness {
            args += ["--brightness", "\(settings.brightness)"]
        }
        if !settings.autoContrast {
            args += ["--contrast", "\(settings.contrast)"]
        }

        onProgress("Scanning...")

        var stderr = ""
        try await runProcess(
            arguments: args,
            onStderrLine: { line in
                stderr += line + "\n"
                if line.contains("Scanning page") {
                    onProgress(line.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        )

        if stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !Task.isCancelled {
            throw ScanError.noDocuments
        }

        let files = ((try? FileManager.default.contentsOfDirectory(atPath: batchDir.path)) ?? [])
            .filter { $0.hasSuffix(".png") }
            .sorted { a, b in
                let an = Int(a.dropLast(4)) ?? 0
                let bn = Int(b.dropLast(4)) ?? 0
                return an < bn
            }

        guard !files.isEmpty else {
            if stderr.contains("Document feeder out of documents")
                || stderr.contains("No documents")
                || stderr.contains("SANE_STATUS_NO_DOCS") {
                throw ScanError.noDocuments
            }
            throw ScanError.scanFailed("No output file produced")
        }

        var pageCount = 0
        for file in files {
            guard !Task.isCancelled else { throw ScanError.cancelled }
            let url = batchDir.appendingPathComponent(file)
            guard let data = try? Data(contentsOf: url) else { continue }
            pageCount += 1
            let isBack = pageCount > 1 && settings.duplex && (pageCount % 2 == 0)
            onPage(data, pageCount, isBack)
        }

        onProgress(pageCount == 1 ? "Scanned 1 page" : "Scanned \(pageCount) pages")
        return pageCount
    }

    nonisolated func isScanimageAvailable() -> Bool {
        FileManager.default.isExecutableFile(atPath: scanimagePath)
    }

    func readButtonState(device: String, button: String) async throws -> Bool {
        let output = try await runScanimage(arguments: ["--device", device, "-A"])
        let escaped = NSRegularExpression.escapedPattern(for: button)
        let pattern = "\(escaped)\\S*\\] \\[(yes|no)\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(
                in: output,
                options: [],
                range: NSRange(output.startIndex..., in: output)
              ),
              let valueRange = Range(match.range(at: 1), in: output)
        else { return false }
        return String(output[valueRange]) == "yes"
    }

    func isStartButtonPressed(device: String) async -> Bool {
        (try? await readButtonState(device: device, button: "--start")) ?? false
    }

    func isADFLoaded(device: String) async -> Bool {
        (try? await readButtonState(device: device, button: "--adf-loaded")) ?? false
    }

    func cancelCurrentScan() {
        currentProcess?.terminate()
        currentProcess = nil
    }

    // MARK: - Private

    private func runProcess(
        arguments: [String],
        onStderrLine: @escaping (String) -> Void
    ) async throws {
        guard FileManager.default.isExecutableFile(atPath: scanimagePath) else {
            throw ScanError.scanimageNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: scanimagePath)
        process.arguments = arguments

        let errPipe = Pipe()
        process.standardError = errPipe
        process.standardOutput = FileHandle.nullDevice

        try process.run()
        currentProcess = process

        let stderrTask = Task {
            var collected = ""
            for try await line in errPipe.fileHandleForReading.bytes.lines {
                collected += line + "\n"
                onStderrLine(line)
            }
            return collected
        }

        process.waitUntilExit()

        let stderr = try await stderrTask.value

        if process.terminationStatus != 0
            && !stderr.contains("Document feeder out of documents")
            && !stderr.contains("No documents")
            && !stderr.contains("SANE_STATUS_NO_DOCS") {
            throw ScanError.scanFailed(stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func runScanimage(arguments: [String]) async throws -> String {
        let (stdout, stderr) = try await runScanimageWithError(arguments: arguments)
        if !stderr.isEmpty {
            print("[scanimage] \(stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return stdout
    }

    private func runScanimageWithError(arguments: [String]) async throws -> (stdout: String, stderr: String) {
        guard FileManager.default.isExecutableFile(atPath: scanimagePath) else {
            throw ScanError.scanimageNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: scanimagePath)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()
        process.waitUntilExit()

        let outData = try outPipe.fileHandleForReading.readToEnd() ?? Data()
        let errData = try errPipe.fileHandleForReading.readToEnd() ?? Data()
        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            throw ScanError.scanFailed(stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        if stderr.contains("Document feeder out of documents")
            || stderr.contains("No documents")
            || stderr.contains("SANE_STATUS_NO_DOCS") {
            throw ScanError.noDocuments
        }

        return (stdout, stderr)
    }

    private func parseDeviceList(_ output: String) -> [ScannerDevice] {
        var devices: [ScannerDevice] = []
        let lines = output.components(separatedBy: .newlines)
        let pattern = try? NSRegularExpression(
            pattern: #"device `([^']+)' is a (.+)"#,
            options: []
        )

        for line in lines {
            guard let match = pattern?.firstMatch(
                in: line,
                options: [],
                range: NSRange(line.startIndex..., in: line)
            ),
            match.numberOfRanges >= 3,
            let deviceRange = Range(match.range(at: 1), in: line),
            let nameRange = Range(match.range(at: 2), in: line)
            else { continue }

            let uri = String(line[deviceRange])
            let name = String(line[nameRange]).trimmingCharacters(in: .whitespaces)
            devices.append(ScannerDevice(uri: uri, name: name))
        }

        return devices
    }
}
