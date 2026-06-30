import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum CameraCaptureMode {
    case photo
    case video
}

struct CameraPicker: UIViewControllerRepresentable {
    let mode: CameraCaptureMode
    let onPhoto: (UIImage) -> Void
    let onVideo: (URL) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.videoQuality = .typeHigh

        switch mode {
        case .photo:
            picker.mediaTypes = [UTType.image.identifier]
            picker.cameraCaptureMode = .photo
        case .video:
            picker.mediaTypes = [UTType.movie.identifier]
            picker.cameraCaptureMode = .video
        }

        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker

        init(parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            defer { parent.dismiss() }

            if let mediaType = info[.mediaType] as? String, mediaType == UTType.movie.identifier {
                if let url = info[.mediaURL] as? URL {
                    // 复制到临时目录，避免系统回收
                    let tempURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent(UUID().uuidString)
                        .appendingPathExtension(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)
                    try? FileManager.default.copyItem(at: url, to: tempURL)
                    parent.onVideo(tempURL)
                }
                return
            }

            if let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage) {
                parent.onPhoto(image)
            }
        }
    }
}

