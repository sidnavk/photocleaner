import SwiftUI
import Photos

/// Loads and displays a PHAsset thumbnail asynchronously.
/// Shows a grey placeholder while loading.
struct AssetThumbnailView: View {
    let asset: MediaAsset
    var size: CGSize = CGSize(width: 150, height: 150)

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .frame(width: size.width, height: size.height)
                    .overlay {
                        ProgressView()
                            .tint(.secondary)
                    }
            }
        }
        .task(id: asset.id) {
            startLoading()
        }
        .onDisappear {
            if let id = requestID {
                PHImageManager.default().cancelImageRequest(id)
                requestID = nil
            }
        }
    }

    private func startLoading() {
        image = nil

        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic   // degraded first → then full quality
        options.resizeMode = .fast
        options.isSynchronous = false
        options.isNetworkAccessAllowed = false

        let scale = UIScreen.main.scale
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        // Use the callback directly — no continuation so there's no risk of hanging.
        // Each callback (degraded + final) updates the image; the last one wins.
        requestID = PHImageManager.default().requestImage(
            for: asset.phAsset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { img, _ in
            guard let img else { return }
            DispatchQueue.main.async { self.image = img }
        }
    }
}
