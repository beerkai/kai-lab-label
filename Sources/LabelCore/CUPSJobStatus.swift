import Foundation

/// CUPS `lp` / `lpstat` metninden iş kimliği ve durum. Süreç çağırmaz; test edilebilir.
public enum CUPSJobState: String, Equatable, Sendable {
    case queued
    case completed
    case stopped
    case aborted
    case unknown

    public var title: String {
        switch self {
        case .queued: return "Kuyruğa alındı"
        case .completed: return "Tamamlandı"
        case .stopped: return "Durduruldu"
        case .aborted: return "İptal edildi"
        case .unknown: return "Durum belirsiz"
        }
    }
}

public enum CUPSJobStatus {
    /// `lp` çıktısı: "request id is Queue-123 (1 file(s))". stdout ve stderr birlikte verilebilir.
    public static func jobID(in output: String) -> String? {
        guard let range = output.range(of: "request id is ", options: .caseInsensitive) else { return nil }
        let rest = output[range.upperBound...]
        let token = rest.prefix { !$0.isWhitespace && $0 != "(" }
        let id = String(token).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:"))
        return id.isEmpty ? nil : id
    }

    /// Kısa durum. İş kimliği yoksa CUPS'ın başarı sayılmayacağını söyler.
    public static func message(state: CUPSJobState, jobID: String?, queue: String? = nil) -> String {
        let base: String
        if let jobID {
            switch state {
            case .queued: base = "Kuyruğa alındı (\(jobID))"
            case .completed: base = "Tamamlandı (\(jobID))"
            case .stopped: base = "Durduruldu (\(jobID))"
            case .aborted: base = "İptal edildi (\(jobID))"
            case .unknown: base = "Durum belirsiz (\(jobID))"
            }
        } else {
            base = "CUPS iş kimliği vermedi"
        }
        if let queue, !queue.isEmpty { return "\(base) — \(queue)" }
        return base
    }

    /// `active`: `lpstat -W not-completed -o`. `completed`: `lpstat -W completed -o`.
    /// `detail`: `lpstat -l` (durum satırları). Kelime sınırı kullanılır; `Q-1`, `Q-12` ile karışmaz.
    public static func interpret(jobID: String, active: String, completed: String, detail: String) -> CUPSJobState {
        let block = relevantBlock(jobID: jobID, in: [detail, active, completed].joined(separator: "\n"))
        guard !block.isEmpty else { return .unknown }
        if containsToken("aborted", in: block) { return .aborted }
        if containsToken("stopped", in: block) || containsToken("held", in: block) { return .stopped }
        if containsToken("completed", in: block) { return .completed }
        if containsToken(jobID, in: active) { return .queued }
        if containsToken(jobID, in: completed) { return .completed }
        if containsToken(jobID, in: detail) || containsToken(jobID, in: active) { return .queued }
        return .unknown
    }

    /// İş satırı ve onu izleyen girintili `lpstat -l` satırları.
    static func relevantBlock(jobID: String, in text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        var out: [String] = []
        var capturing = false
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let continuation = line.first == " " || line.first == "\t"
            if !continuation && containsToken(jobID, in: line) {
                capturing = true
                out.append(line)
            } else if capturing && continuation {
                out.append(line)
            } else if !continuation {
                capturing = false
            }
        }
        return out.joined(separator: "\n")
    }

    /// Kimlik veya durum kelimesi, harf/rakam komşusu olmadan geçiyor mu.
    static func containsToken(_ token: String, in text: String) -> Bool {
        guard !token.isEmpty else { return false }
        var search = text.startIndex
        while let range = text.range(of: token, options: .caseInsensitive, range: search..<text.endIndex) {
            let beforeOK = range.lowerBound == text.startIndex || !isTokenChar(text[text.index(before: range.lowerBound)])
            let afterOK = range.upperBound == text.endIndex || !isTokenChar(text[range.upperBound])
            if beforeOK && afterOK { return true }
            search = range.upperBound
        }
        return false
    }

    private static func isTokenChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber
    }
}
