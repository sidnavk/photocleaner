import SwiftUI
import Photos
import AVKit
import AVFoundation

/// Full-screen preview for a photo or video.
/// Present via fullScreenCover to inspect before deciding to delete.
struct AssetPreviewView: View {
    let asset: MediaAsset
    @Environment(\.dismiss) private var dismiss

    @State private var fullImage: UIImage?
    @State private var player: AVPlayer?
    @State private var isLoading = true
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if asset.phAsset.mediaType == .video {
                videoContent
            } else {
                photoContent
            }

            // Close button + metadata overlay
            VStack {
                HStack(alignment: .top) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.5))
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        if let date = asset.creationDate {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        Text("\(asset.pixelWidth) × \(asset.pixelHeight)")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .padding()

                Spacer()
            }
        }
        .statusBarHidden()
        .onAppear { loadAsset() }
        .onDisappear { player?.pause() }
    }

    // MARK: - Photo (pinch to zoom via SwiftUI gesture)

    private var photoContent: some View {
        Group {
            if let fullImage {
                Image(uiImage: fullImage)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                scale = lastScale * value.magnification
                            }
                            .onEnded { value in
                                lastScale = max(1, scale)
                                scale = max(1, scale)  // don't allow smaller than 1×
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            if scale > 1 {
                                scale = 1
                                lastScale = 1
                            } else {
                                scale = 3
                                lastScale = 3
                            }
                        }
                    }
            } else if isLoading {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.5)
            }
        }
    }

    // MARK: - Video

    private var videoContent: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
                    .onAppear { player.play() }
            } else if isLoading {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.5)
            }
        }
    }

    // MARK: - Loading

    private func loadAsset() {
        if asset.phAsset.mediaType == .video {
            loadVideo()
        } else {
            loadFullImage()
        }
    }

    private func loadFullImage() {
        let opts = PHImageRequestOptions()
        opts.deliveryMode = .highQualityFormat
        opts.resizeMode = .fast
        opts.isSynchronous = false
        opts.isNetworkAccessAllowed = true

        // Use a capped target size — full PHImageManagerMaximumSize can be
        // extremely slow for 48MP ProRAW. Screen-resolution is plenty for preview.
        let screenScale = UIScreen.main.scale
        let screenSize = UIScreen.main.bounds.size
        let targetSize = CGSize(
            width: screenSize.width * screenScale,
            height: screenSize.height * screenScale
        )

        PHImageManager.default().requestImage(
            for: asset.phAsset,
            targetSize: targetSize,
            contentMode: .aspectFit,
            options: opts
        ) { image, info in
            guard let image else { return }
            DispatchQueue.main.async {
                self.fullImage = image
                self.isLoading = false
            }
        }
    }

    private func loadVideo() {
        // Override silent mode so video audio plays
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)

        let opts = PHVideoRequestOptions()
        opts.isNetworkAccessAllowed = true
        opts.deliveryMode = .automatic

        PHImageManager.default().requestPlayerItem(
            forVideo: asset.phAsset,
            options: opts
        ) { playerItem, _ in
            guard let playerItem else { return }
            DispatchQueue.main.async {
                player = AVPlayer(playerItem: playerItem)
                isLoading = false
            }
        }
    }
}
