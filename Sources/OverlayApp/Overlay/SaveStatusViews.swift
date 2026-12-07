import CaptionCore
import SwiftUI

/// The answer to "is this being saved?", shown above the conversation: saving / saved, where, and a way to the file.
struct SaveStatusLine: View {
    @ObservedObject var model: AppModel
    let palette: Theme.Palette

    var body: some View {
        let state = model.saveState
        if state != .off {
            Button(action: { model.showTranscriptInFinder() }) {
                HStack(spacing: 6) {
                    Image(systemName: Self.symbol(state))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Self.isFailure(state) ? Theme.alert : palette.interim)
                    Text(Self.text(state))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Self.isFailure(state) ? Theme.alert : palette.interim)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Self.help(state))
            .accessibilityHint(tr("Shows the transcript in Finder", "Finder에서 기록 파일을 보여 줍니다"))
        }
    }

    static func symbol(_ state: TranscriptSaveState) -> String {
        switch state {
        case .saving, .waiting: "square.and.arrow.down"
        case .saved: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        case .off: "doc.text"
        }
    }

    static func isFailure(_ state: TranscriptSaveState) -> Bool {
        if case .failed = state { return true }
        return false
    }

    static func text(_ state: TranscriptSaveState) -> String {
        switch state {
        case .waiting: tr("Saving to this Mac from the first sentence", "첫 문장부터 이 Mac에 자동 저장")
        case .saving(let file): tr("Saving automatically · \(name(file))", "자동 저장 중 · \(name(file))")
        case .saved(let file): tr("Saved · \(name(file))", "저장됨 · \(name(file))")
        case .failed: tr("Not being saved", "저장되지 않고 있음")
        case .off: ""
        }
    }

    static func help(_ state: TranscriptSaveState) -> String {
        switch state {
        case .failed(let reason): reason
        default: tr("The words (never the audio) are saved as text on this Mac, sentence by sentence. Click to show the file in Finder. All transcripts are in Settings > Transcripts.",
                    "말한 내용이 문장마다 이 Mac에 글자로 저장됩니다(음성은 저장하지 않음). 누르면 Finder에서 파일을 보여 줍니다. 모든 기록은 설정 > 기록에 있습니다.")
        }
    }

    /// The meeting's name when it has one, else the folder: a timestamped file name says little.
    private static func name(_ file: URL) -> String {
        let base = file.deletingPathExtension().lastPathComponent
        return base.hasPrefix("transcript-") ? file.deletingLastPathComponent().lastPathComponent : base
    }
}

/// On the idle bar after captions stop: the transcript was saved, one click to it.
struct SavedChip: View {
    @ObservedObject var model: AppModel
    let palette: Theme.Palette
    let fontSize: CGFloat

    var body: some View {
        Button(action: { model.showTranscriptInFinder() }) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle").font(.system(size: max(11, fontSize - 3), weight: .semibold))
                Text(tr("Transcript saved", "기록이 저장되었습니다")).font(.system(size: fontSize, weight: .medium))
            }
            .foregroundStyle(palette.interim)
            .lineLimit(1)
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(SaveStatusLine.help(model.saveState))
        .accessibilityHint(tr("Shows the transcript in Finder", "Finder에서 기록 파일을 보여 줍니다"))
    }
}

/// On the running bar, only when something is wrong: the captions keep going but the file does not.
struct SaveFailureBadge: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if case .failed(let reason) = model.saveState {
            Text("⚠︎ " + tr("Transcript not being saved", "기록이 저장되지 않고 있습니다"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.alert))
                .help(reason)
        }
    }
}
