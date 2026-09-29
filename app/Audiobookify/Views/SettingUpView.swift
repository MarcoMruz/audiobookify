import SwiftUI
import AudiobookifyKit

/// The one-time first-run wait while the voice is fetched.
///
/// A determinate bar as soon as the size is known. The download is tens of
/// megabytes and only happens once, but that once is the first thing a new user
/// ever sees — and a spinner that might mean "downloading" or might mean
/// "hung" is the worst thing to show them.
struct SettingUpView: View {
    let state: SetupState

    var body: some View {
        VStack(spacing: 18) {
            Spacer()

            Text(state.headline)
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)

            progress
                .frame(maxWidth: 320)

            if !state.detail.isEmpty {
                Text(state.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var progress: some View {
        if let fraction = state.fraction {
            ProgressView(value: min(max(fraction, 0), 1))
                .progressViewStyle(.linear)
        } else {
            ProgressView()
                .progressViewStyle(.linear)
        }
    }
}
