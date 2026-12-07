import Foundation

/// What the screen says about the transcript file, so "is this being saved?" is answered where people look, not only in
/// Settings. The file is created with the first finished sentence, so a session that has heard nothing has no file yet.
public enum TranscriptSaveState: Equatable, Sendable {
    /// Captions are off and nothing from this run is on screen: saving starts when they are turned on.
    case off
    /// Captions run, but no sentence is finished yet.
    case waiting
    /// Captions run and every finished sentence goes straight into this file.
    case saving(URL)
    /// Captions stopped; what is on screen is in this file.
    case saved(URL)
    /// The file can no longer be written; the captions keep running.
    case failed(String)

    public static func resolve(running: Bool, file: URL?, fileExists: Bool, hasLines: Bool, failure: String?) -> TranscriptSaveState {
        if let failure, running || hasLines { return .failed(failure) }
        if running { return file.flatMap { fileExists ? .saving($0) : nil } ?? .waiting }
        if hasLines, let file, fileExists { return .saved(file) }
        return .off
    }

    /// The file to show in Finder, when there is one.
    public var file: URL? {
        switch self {
        case .saving(let url), .saved(let url): url
        case .off, .waiting, .failed: nil
        }
    }
}
