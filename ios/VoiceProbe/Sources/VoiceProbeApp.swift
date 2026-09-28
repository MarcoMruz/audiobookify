import SwiftUI

@main
struct VoiceProbeApp: App {
    @State private var probe = ProbeModel()

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation {
                ProbeScreen(probe: probe)
            }
        }
    }
}

private struct ProbeScreen: View {
    let probe: ProbeModel

    var body: some View {
        VStack(spacing: 20) {
            Text("Voice probe").font(.title2.weight(.semibold))
            Button("Speak a Slovak paragraph") { Task { await probe.measure() } }
                .buttonStyle(.borderedProminent)
            Text(probe.status).foregroundStyle(.secondary)
            if let r = probe.result {
                Grid(alignment: .leading) {
                    GridRow { Text("Realtime factor"); Text(String(format: "%.1f×", r.realtimeFactor)).bold() }
                    GridRow { Text("Audio"); Text(String(format: "%.1f s", r.audioSeconds)) }
                    GridRow { Text("Synthesis"); Text(String(format: "%.1f s", r.synthSeconds)) }
                    GridRow { Text("Voice load"); Text(String(format: "%.1f s", r.loadSeconds)) }
                    GridRow { Text("Peak memory"); Text(String(format: "%.0f MB", r.peakMemoryMB)) }
                }
                .font(.body.monospacedDigit())
            }
        }
        .padding()
        // `-autorun` lets a script run the measurement and read the numbers.
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-autorun") else { return }
            // Twice, as a person pressing the button twice would.
            for run in 1...2 {
                await probe.measure()
                if let r = probe.result {
                    print(String(format: "PROBE run=%d rtf=%.2f audio=%.2fs synth=%.2fs load=%.2fs peak=%.0fMB",
                                 run, r.realtimeFactor, r.audioSeconds, r.synthSeconds, r.loadSeconds, r.peakMemoryMB))
                } else {
                    print("PROBE run=\(run) status=\(probe.status)")
                }
            }
        }
    }
}
