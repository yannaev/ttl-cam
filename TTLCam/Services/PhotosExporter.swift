import Foundation
import Photos

enum PhotosExportError: LocalizedError {
    case permissionDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return String(localized: "error.photos_denied")
        case .saveFailed(let message):
            return message
        }
    }
}

enum PhotosExporter {
    /// Requests write-only access to the iOS Photos library only when the user explicitly saves a photo.
    static func saveToPhotoLibrary(fileURL: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotosExportError.permissionDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: fileURL, options: nil)
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: PhotosExportError.saveFailed(error.localizedDescription))
                } else if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: PhotosExportError.saveFailed(String(localized: "error.save_failed")))
                }
            })
        }
    }
}
