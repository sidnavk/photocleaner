import SwiftUI
import Photos

/// Thumbnail with selection overlay used in category grid views.
struct SelectableAssetView: View {
    let asset: MediaAsset
    let isSelected: Bool
    let isSelecting: Bool
    var showFileSize: Bool = false
    var accentColor: Color = .indigo

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topTrailing) {
                // Thumbnail
                AssetThumbnailView(asset: asset, size: geo.size)
                    .clipped()
                    .overlay {
                        if isSelected {
                            Color.black.opacity(0.35)
                        }
                    }

                // File size badge
                if showFileSize && asset.fileSize > 0 {
                    Text(asset.formattedFileSize)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.6), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(6)
                }

                // Selection checkmark
                if isSelecting {
                    ZStack {
                        Circle()
                            .fill(isSelected ? accentColor : Color(.systemBackground).opacity(0.7))
                            .frame(width: 24, height: 24)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                        } else {
                            Circle()
                                .strokeBorder(.white, lineWidth: 1.5)
                                .frame(width: 22, height: 22)
                        }
                    }
                    .padding(8)
                }

                // Video indicator
                if asset.phAsset.mediaType == .video {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.5), in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(6)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
