import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Detects blurry photos using the Laplacian variance metric via Core Image.
///
/// Algorithm:
///   1. Convert image to grayscale.
///   2. Apply a 3×3 Laplacian convolution to highlight edges.
///   3. Square the result to make negative values positive (variance = E[X²]).
///   4. Compute area average of squared values — sharper images → higher variance.
///   5. Images below `threshold` are considered blurry.
///
/// Using variance (squared Laplacian) instead of mean-of-abs avoids the
/// problem where positive and negative edge responses cancel in averaging.
final class BlurDetector {

    /// Laplacian-variance threshold.
    /// Images whose squared-Laplacian average falls below this are flagged blurry.
    /// Tuned for 512×512 opportunistic-quality images rendered as Float.
    let threshold: Float = 0.003

    private let context = CIContext(options: [
        .useSoftwareRenderer: false,
        .workingColorSpace: NSNull()   // disable colour management — preserve raw values
    ])

    // Laplacian kernel weights (centre = −4, cardinal neighbours = 1)
    private let laplacianWeights: CIVector = {
        let w: [CGFloat] = [0, 1, 0,
                            1, -4, 1,
                            0, 1, 0]
        return CIVector(values: w, count: 9)
    }()

    // MARK: - Public API

    /// Returns a normalised sharpness score (Laplacian variance).
    /// Values below `threshold` indicate a blurry image.
    func sharpnessScore(for image: UIImage) -> Float {
        guard let cgImage = image.cgImage else { return 1.0 }
        var ciImage = CIImage(cgImage: cgImage)

        // 1. Grayscale
        ciImage = ciImage.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 0.0,
            kCIInputBrightnessKey: 0.0,
            kCIInputContrastKey:   1.0
        ])

        // 2. Laplacian convolution — output has negative values for bright→dark edges
        var filtered = ciImage.applyingFilter("CIConvolution3X3", parameters: [
            "inputWeights": laplacianWeights,
            "inputBias":    NSNumber(value: 0)
        ])

        // 3. Square the Laplacian response: x² makes negatives positive.
        //    This gives us the Laplacian VARIANCE metric (since E[Laplacian] ≈ 0,
        //    Var = E[X²] - E[X]² ≈ E[X²]).
        //    CIColorPolynomial: output = a0 + a1·x + a2·x² + a3·x³
        //    Using coefficients (0, 0, 1, 0) → output = x²
        filtered = filtered.applyingFilter("CIColorPolynomial", parameters: [
            "inputRedCoefficients":   CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputGreenCoefficients": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputBlueCoefficients":  CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputAlphaCoefficients": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])

        // 4. Area average → single pixel with mean of squared Laplacian
        let avg = filtered.applyingFilter("CIAreaAverage", parameters: [
            kCIInputExtentKey: CIVector(cgRect: filtered.extent)
        ])

        // 5. Read as Float for full precision
        var pixel: [Float] = [0, 0, 0, 0]
        context.render(
            avg,
            toBitmap: &pixel,
            rowBytes: 16,       // 4 × Float (4 bytes each)
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf,
            colorSpace: nil
        )

        // Use the red channel (image is grayscale, so R≈G≈B)
        return pixel[0]
    }

    func isBlurry(_ image: UIImage) -> Bool {
        sharpnessScore(for: image) < threshold
    }
}
