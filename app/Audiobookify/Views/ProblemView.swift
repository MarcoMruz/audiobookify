import SwiftUI
import AudiobookifyKit

/// Something went wrong, said plainly, with something to do about it.
struct ProblemView: View {
    let problem: PlainError
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.orange)

            VStack(spacing: 9) {
                Text(problem.message)
                    .font(.title3.weight(.medium))
                    .multilineTextAlignment(.center)
                if !problem.suggestion.isEmpty {
                    Text(problem.suggestion)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 420)

            Button("Try again") { onRetry() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
