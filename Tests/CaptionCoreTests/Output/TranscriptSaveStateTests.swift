import Foundation
import Testing

@testable import CaptionCore

@Suite("Transcript save state")
struct TranscriptSaveStateTests {
    private let file = URL(fileURLWithPath: "/tmp/transcript-2026-12-07_101010-en-US.txt")

    @Test func beforeTheFirstSentenceTheFileIsNotThereYet() {
        #expect(TranscriptSaveState.resolve(running: true, file: file, fileExists: false, hasLines: false, failure: nil) == .waiting)
        #expect(TranscriptSaveState.resolve(running: true, file: nil, fileExists: false, hasLines: false, failure: nil) == .waiting)
    }

    @Test func runningWithAFileIsSavingAndStoppingKeepsItSaved() {
        #expect(TranscriptSaveState.resolve(running: true, file: file, fileExists: true, hasLines: true, failure: nil) == .saving(file))
        #expect(TranscriptSaveState.resolve(running: false, file: file, fileExists: true, hasLines: true, failure: nil) == .saved(file))
        #expect(TranscriptSaveState.saved(file).file == file)
    }

    @Test func aClearedScreenOrAMissingFileSaysNothingWasSaved() {
        #expect(TranscriptSaveState.resolve(running: false, file: file, fileExists: true, hasLines: false, failure: nil) == .off)
        #expect(TranscriptSaveState.resolve(running: false, file: file, fileExists: false, hasLines: true, failure: nil) == .off)
    }

    @Test func aWriteFailureIsShownWhileItMatters() {
        #expect(TranscriptSaveState.resolve(running: true, file: file, fileExists: true, hasLines: true, failure: "disk full") == .failed("disk full"))
        #expect(TranscriptSaveState.resolve(running: false, file: nil, fileExists: false, hasLines: false, failure: "disk full") == .off)
        #expect(TranscriptSaveState.failed("x").file == nil)
    }
}
