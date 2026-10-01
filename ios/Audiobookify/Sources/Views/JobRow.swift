import AudiobookifyKit
import SwiftUI

struct JobRow: View {
    let job: ConversionQueue.Job
    let status: String
    let onStop: (() -> Void)?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(job.title).font(.headline).lineLimit(2)
                switch job.state {
                case .converting(let progress): ProgressView(value: progress?.fraction ?? 0)
                case .onMac(let fraction?): ProgressView(value: fraction)
                default: EmptyView()
                }
                Text(status).font(.subheadline).foregroundStyle(.secondary)
                if case .failed(_, let suggestion) = job.state {
                    Text(suggestion).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let onStop {
                Spacer()
                Button(Wording.stop, role: .destructive, action: onStop).buttonStyle(.bordered)
            }
        }
    }
}
