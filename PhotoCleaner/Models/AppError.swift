import Foundation

enum AppError: LocalizedError {
    case photoLibraryAccessDenied
    case scanFailed(String)
    case deleteFailed(String)
    case featurePrintFailed
    case unknown

    var errorDescription: String? {
        switch self {
        case .photoLibraryAccessDenied:
            return "Photo library access was denied. Please allow access in Settings."
        case .scanFailed(let reason):
            return "Scan failed: \(reason)"
        case .deleteFailed(let reason):
            return "Could not delete photos: \(reason)"
        case .featurePrintFailed:
            return "Unable to generate image feature print."
        case .unknown:
            return "An unknown error occurred."
        }
    }
}
