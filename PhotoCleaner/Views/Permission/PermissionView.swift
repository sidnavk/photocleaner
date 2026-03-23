import SwiftUI
import Photos

/// Shown when the app hasn't been granted photo library access yet,
/// or when access was previously denied.
struct PermissionView: View {
    let status: PHAuthorizationStatus
    let onRequest: () async -> Void

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "photo.stack")
                .resizable()
                .scaledToFit()
                .frame(width: 90, height: 90)
                .foregroundStyle(.indigo)

            VStack(spacing: 12) {
                Text(title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            if status == .denied || status == .restricted {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                Button("Allow Access") {
                    Task { await onRequest() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.indigo)
            }

            Spacer()
        }
        .padding()
    }

    private var title: String {
        status == .notDetermined
            ? "Allow Photo Access"
            : "Access Required"
    }

    private var subtitle: String {
        status == .notDetermined
            ? "PhotoCleaner needs access to your photo library to find duplicates, blurry shots, and large files — all on-device, no internet required."
            : "Go to Settings and allow photo access so PhotoCleaner can help you clean up your library."
    }
}
