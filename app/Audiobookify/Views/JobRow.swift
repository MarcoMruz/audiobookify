import SwiftUI
import AudiobookifyKit

/// One book being converted, as it appears in the sidebar.
struct JobRow: View {
    let job: ConversionJob
    /// Position within the waiting list as drawn, for queued books.
    var placeInLine: Int? = nil
    var fromPhone = false
    let stop: () -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                icon
                Text(job.title)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if job.canBeStopped && hovering {
                    Button(action: stop) {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Stop converting this book")
                }
            }

            if fromPhone {
                Text(Wording.fromIPhone).font(.caption2).foregroundStyle(.secondary)
            }

            // Only where there is something real to measure. A spinner during
            // a five-second queue wait is noise.
            if job.showsProgressBar {
                ProgressView(value: min(max(job.fraction, 0), 1))
                    .progressViewStyle(.linear)
                    .controlSize(.small)
            }

            Text(JobPhrasing.status(job, placeInLine: placeInLine))
                .font(.caption)
                .foregroundStyle(job.state == .failed ? .orange : .secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 3)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var icon: some View {
        switch job.state {
        case .queued:
            // A clock, not a spinner. Nothing is happening to this book yet,
            // and an animation would say otherwise.
            Image(systemName: "clock").foregroundStyle(.secondary)
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
        case .cancelled:
            Image(systemName: "minus.circle").foregroundStyle(.secondary)
        default:
            ProgressView().controlSize(.small).scaleEffect(0.6).frame(width: 14)
        }
    }
}
