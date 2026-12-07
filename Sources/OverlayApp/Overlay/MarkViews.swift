import SwiftUI

/// A short "★ Marked" on the bar after ⌃⌥M, since the shortcut is pressed while looking at another app.
struct MarkConfirmation: View {
    @ObservedObject var model: AppModel
    let palette: Theme.Palette
    @State private var visible = false
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        Group {
            if visible {
                Text("★ " + (model.markPending ? tr("Marking this sentence", "이 문장을 표시합니다") : tr("Marked", "표시했습니다")))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.live))
                    .transition(.opacity)
            }
        }
        .onChange(of: model.lastMarkAt) { _, _ in
            withAnimation(.easeOut(duration: 0.15)) { visible = true }
            hideTask?.cancel()
            hideTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) { visible = false }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The star beside a line in the panel: filled when marked, faint when not (so it can be found, also by VoiceOver), clear on hover.
struct MarkButton: View {
    let marked: Bool
    let showsEmpty: Bool
    let palette: Theme.Palette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: marked ? "star.fill" : "star")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(marked ? Theme.live : palette.interim)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(marked || showsEmpty ? 1 : 0.3)
        .help(marked ? tr("Remove the mark", "표시 지우기") : tr("Mark this sentence to come back to it (⌃⌥M marks the latest)", "나중에 다시 볼 문장으로 표시 (⌃⌥M은 방금 문장을 표시)"))
        .accessibilityLabel(marked ? tr("Marked. Remove the mark", "표시됨. 표시 지우기") : tr("Mark this sentence", "이 문장 표시"))
    }
}
