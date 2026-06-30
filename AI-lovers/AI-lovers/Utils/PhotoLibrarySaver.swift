import Photos
import UIKit

enum PhotoLibrarySaver {
    static func saveImage(_ image: UIImage) async -> Result<Void, SaveError> {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return .failure(.permissionDenied)
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            return .success(())
        } catch {
            return .failure(.saveFailed(error.localizedDescription))
        }
    }

    enum SaveError: LocalizedError {
        case permissionDenied
        case saveFailed(String)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return L10n.raw("未获得相册写入权限", "Photo library access denied", lang: L10n.lang)
            case .saveFailed(let message):
                return L10n.raw("保存失败：\(message)", "Save failed: \(message)", lang: L10n.lang)
            }
        }
    }
}
