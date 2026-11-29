import Foundation
import LabelCore

public struct PrinterQueue: Identifiable, Hashable {
    public var id: String { name }
    public let name: String
    public let isDefault: Bool

    public init(name: String, isDefault: Bool) {
        self.name = name
        self.isDefault = isDefault
    }
}

public enum PrinterError: LocalizedError {
    case commandFailed(command: String, status: Int32, stderr: String)
    case noPrinterSelected

    public var errorDescription: String? {
        switch self {
        case .commandFailed(let cmd, let status, let err):
            return "\(cmd) hata verdi (\(status)): \(err.trimmingCharacters(in: .whitespacesAndNewlines))"
        case .noPrinterSelected:
            return "Yazıcı seçilmedi. Sistem Ayarları → Yazıcılar ve Tarayıcılar'dan Argox'u ekle, sonra listeyi yenile."
        }
    }
}

/// macOS'un yerleşik CUPS'ı üzerinden yazıcıya ham veri gönderir.
///
/// `lp -o raw` CUPS filtrelerini atlar: verdiğimiz PPLB baytları olduğu gibi yazıcıya gider.
/// Bu sayede Argox macOS sürücüsü kurulu olsa da olmasa da (genel sürücü) çalışır.
/// Uygulama sandbox'sız çalıştığı için /usr/bin/lp çağrısı sorunsuzdur.
public enum CUPSPrinter {
    public static func queues() throws -> [PrinterQueue] {
        let out = try run("/usr/bin/lpstat", ["-e"])
        let names = out.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // "system default destination: Argox_OS_214_plus" (yoksa hata/başka metin)
        let def = (try? run("/usr/bin/lpstat", ["-d"])) ?? ""
        let defaultName = def.components(separatedBy: ": ").last?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return names.map { PrinterQueue(name: $0, isDefault: $0 == defaultName) }
    }

    /// Ham baytları yazıcıya gönderir. Çıkış kodu 0 tek başına başarı değildir:
    /// stdout ve stderr birlikte okunur, "request id is …" ayrıştırılır.
    /// Durum için `pollJob` (`lpstat`) çağrılır; bu fonksiyon yoklamaz.
    @discardableResult
    public static func sendRaw(_ data: Data, to queue: String, jobName: String = "KaiLabel") throws -> CUPSSubmission {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kailabel-\(UUID().uuidString).prn")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let output = try run("/usr/bin/lp", ["-d", queue, "-o", "raw", "-t", jobName, url.path])
        let id = CUPSJobStatus.jobID(in: output)
        return CUPSSubmission(
            jobID: id,
            state: id == nil ? .unknown : .queued,
            output: output,
            queue: queue
        )
    }

    /// İşin kuyrukta mı, bitti mi, durmuş mu olduğunu kısa süre yoklar.
    /// `lpstat` boş kuyrukta sıfırdan farklı çıkabilir; bu bir liste hatası sayılmaz.
    public static func pollJob(_ jobID: String, queue: String, attempts: Int = 4, pause: TimeInterval = 0.35) -> CUPSPollResult {
        var state: CUPSJobState = .unknown
        var note: String?
        let rounds = max(1, attempts)
        for index in 0..<rounds {
            let active: CommandResult
            let completed: CommandResult
            let detail: CommandResult
            do {
                active = try capture("/usr/bin/lpstat", ["-W", "not-completed", "-o", queue])
                completed = try capture("/usr/bin/lpstat", ["-W", "completed", "-o", queue])
                detail = try capture("/usr/bin/lpstat", ["-l", "-W", "all", "-o", jobID])
            } catch {
                return CUPSPollResult(state: .unknown, note: error.localizedDescription)
            }
            note = listingNote(active) ?? listingNote(completed) ?? listingNote(detail)
            state = CUPSJobStatus.interpret(
                jobID: jobID,
                active: active.output,
                completed: completed.output,
                detail: detail.output
            )
            if state == .completed || state == .stopped || state == .aborted { break }
            if index + 1 < rounds { Thread.sleep(forTimeInterval: pause) }
        }
        if state == .unknown { return CUPSPollResult(state: .unknown, note: note) }
        return CUPSPollResult(state: state, note: nil)
    }

    /// Boş kuyruk / "no entries" bir hata metni değildir.
    private static func listingNote(_ result: CommandResult) -> String? {
        let text = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.status == 0 || text.isEmpty { return nil }
        let folded = text.lowercased()
        if folded.contains("no entries") || folded.contains("no destinations") || folded.contains("no active") {
            return nil
        }
        return text
    }

    private static func run(_ path: String, _ args: [String]) throws -> String {
        let result = try capture(path, args)
        guard result.status == 0 else {
            throw PrinterError.commandFailed(
                command: (path as NSString).lastPathComponent,
                status: result.status,
                stderr: result.output
            )
        }
        return result.output
    }

    /// stdout ve stderr her çıkış kodunda birleştirilir.
    private static func capture(_ path: String, _ args: [String]) throws -> CommandResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        let combined = [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        return CommandResult(status: p.terminationStatus, output: combined)
    }
}

public struct CUPSSubmission: Equatable, Sendable {
    public var jobID: String?
    public var state: CUPSJobState
    public var output: String
    public var queue: String

    public init(jobID: String?, state: CUPSJobState, output: String, queue: String) {
        self.jobID = jobID
        self.state = state
        self.output = output
        self.queue = queue
    }
}

public struct CUPSPollResult: Equatable, Sendable {
    public var state: CUPSJobState
    public var note: String?

    public init(state: CUPSJobState, note: String?) {
        self.state = state
        self.note = note
    }
}

private struct CommandResult {
    var status: Int32
    var output: String
}
