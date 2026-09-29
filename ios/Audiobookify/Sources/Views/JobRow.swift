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
                if case .converting(let progress) = job.state {
                    ProgressView(value: progress?.fraction ?? 0)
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
