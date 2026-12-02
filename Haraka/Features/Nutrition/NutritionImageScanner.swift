import ImageIO
import SwiftUI
import UIKit
import Vision

enum NutritionImageScanner {
    enum ScanError: Error { case unreadableImage }

    nonisolated static func scan(_ data: Data, barcode: Bool) throws -> [(label: String, confidence: Float)] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1200,
              ] as CFDictionary) else { throw ScanError.unreadableImage }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        if barcode {
            let request = VNDetectBarcodesRequest()
            try handler.perform([request])
            return (request.results ?? []).compactMap { observation in
                observation.payloadStringValue.map { ($0, observation.confidence) }
            }
        }

        let request = VNClassifyImageRequest()
        try handler.perform([request])
        return (request.results ?? []).prefix(10).map { ($0.identifier, $0.confidence) }
    }
}

struct NutritionCamera: UIViewControllerRepresentable {
    let onFinish: (Data?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onFinish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.85))
        }
    }
}
