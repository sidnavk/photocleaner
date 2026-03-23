import SwiftUI

/// Full-screen overlay shown while a scan is running.
struct ScanProgressView: View {
    @EnvironmentObject var orchestrator: ScanOrchestrator

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 36) {
                Spacer()

                // Animated icon
                ZStack {
                    Circle()
                        .fill(.indigo.opacity(0.1))
                        .frame(width: 120, height: 120)
                    Image(systemName: phaseIcon)
                        .font(.system(size: 48))
                        .foregroundStyle(.indigo)
                        .contentTransition(.symbolEffect(.replace))
                }

                VStack(spacing: 10) {
                    Text(orchestrator.phase.rawValue)
                        .font(.title3.bold())
                        .contentTransition(.numericText())
                        .animation(.default, value: orchestrator.phase.rawValue)

                    Text("\(Int(orchestrator.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                // Progress bar — caps width on iPad so it doesn't stretch edge-to-edge
                VStack(spacing: 8) {
                    ProgressView(value: orchestrator.progress)
                        .tint(.indigo)
                        .scaleEffect(y: 1.5)
                        .frame(maxWidth: 400)

                    if orchestrator.totalAssets > 0 {
                        Text("\(orchestrator.totalAssets) items")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                Text("Processing on-device. No internet needed.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 40)
            }
            .padding(.horizontal, 40)
        }
    }

    private var phaseIcon: String {
        switch orchestrator.phase {
        case .idle:        return "sparkles"
        case .fetching:    return "photo.stack"
        case .duplicates:  return "doc.on.doc"
        case .blurry:      return "drop.triangle"
        case .screenshots: return "camera.viewfinder"
        case .large:       return "internaldrive"
        case .done:        return "checkmark.circle"
        }
    }
}
