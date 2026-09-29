import AudiobookifyKit
import SwiftUI

struct SetupView: View {
    let state: SetupState
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "waveform").font(.system(size: 56)).foregroundStyle(.tint)
            switch state {
            case .checking, .ready:
                ProgressView()
            case .downloading(let done, let total):
                Text(Wording.gettingSlovakVoice).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                if let total, total > 0 {
                    ProgressView(value: Double(done), total: Double(total)).padding(.horizontal, 40)
                } else {
                    ProgressView()
                }
                Text(Wording.downloadDetail(done: done, total: total)).foregroundStyle(.secondary)
            case .failed(let message, let suggestion):
                Text(message).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                Text(suggestion).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(Wording.tryAgain, action: onRetry).buttonStyle(.borderedProminent).controlSize(.large)
            }
            Spacer()
        }
        .padding(24)
    }
}
