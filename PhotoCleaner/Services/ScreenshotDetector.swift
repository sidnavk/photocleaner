import Photos
import UIKit

/// Identifies screenshots using PhotoKit's built-in metadata with validation.
///
/// iOS tags every screenshot with the `.photoScreenshot` media subtype at
/// capture time — this is the primary signal. However, some third-party apps
/// (WhatsApp, Instagram save-to-camera-roll, etc.) incorrectly set this flag
/// on saved images. To reduce false positives we also verify:
///   1. The asset is a still image (not a video/screen recording).
///   2. The pixel dimensions match a known iOS device screen resolution.
///      Images with non-screen dimensions that carry the screenshot flag
///      are likely saved-from-app artifacts, not actual screenshots.
final class ScreenshotDetector {

    // Known iOS screen resolutions (points × scale) in portrait orientation
    // (width < height). We store as (w, h) pairs.
    private static let knownScreenSizes: Set<String> = {
        let sizes: [(Int, Int)] = [
            // iPhone
            (640, 960),    // 4/4S
            (640, 1136),   // 5/5S/SE1
            (750, 1334),   // 6/7/8/SE2/SE3
            (1080, 1920),  // 6+/7+/8+
            (1125, 2436),  // X/XS/11 Pro
            (828, 1792),   // XR/11
            (1242, 2688),  // XS Max/11 Pro Max
            (1170, 2532),  // 12/12 Pro/13/13 Pro/14
            (1080, 2340),  // 12 mini/13 mini
            (1284, 2778),  // 12 Pro Max/13 Pro Max/14 Plus
            (1179, 2556),  // 14 Pro/15/15 Pro/16
            (1290, 2796),  // 14 Pro Max/15 Plus/15 Pro Max/16 Plus
            (1206, 2622),  // 16 Pro
            (1320, 2868),  // 16 Pro Max
            // iPad
            (1536, 2048),  // Air 2, Mini 4, iPad 5-6
            (1620, 2160),  // iPad 7/8/9/10
            (1640, 2360),  // Air 4/5, Mini 6
            (2048, 2732),  // Pro 12.9"
            (1668, 2224),  // Pro 10.5"
            (1668, 2388),  // Pro 11" (1st-4th)
            (2064, 2752),  // Pro 13" M4
        ]
        // Store both orientations
        var set = Set<String>()
        for (w, h) in sizes {
            set.insert("\(w)x\(h)")
            set.insert("\(h)x\(w)")
        }
        return set
    }()

    func isScreenshot(_ asset: PHAsset) -> Bool {
        // Must be a still image — screen recordings are videos
        guard asset.mediaType == .image else { return false }

        // Must have the iOS screenshot subtype
        guard asset.mediaSubtypes.contains(.photoScreenshot) else { return false }

        // Validate dimensions match a known screen size to filter out
        // false positives from third-party apps saving images with the
        // screenshot flag set incorrectly.
        let key = "\(asset.pixelWidth)x\(asset.pixelHeight)"
        return Self.knownScreenSizes.contains(key)
    }
}
