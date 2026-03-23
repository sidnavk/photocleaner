import SwiftUI
import Photos

/// Decides which top-level view to show based on photo library authorization.
struct RootView: View {
    @EnvironmentObject var orchestrator: ScanOrchestrator
    @State private var authStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var body: some View {
        Group {
            switch authStatus {
            case .authorized, .limited:
                HomeView()
            case .denied, .restricted:
                PermissionView(status: authStatus) {
                    await requestAccess()
                }
            case .notDetermined:
                PermissionView(status: authStatus) {
                    await requestAccess()
                }
            @unknown default:
                PermissionView(status: authStatus) {
                    await requestAccess()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            authStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        }
    }

    private func requestAccess() async {
        authStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }
}
