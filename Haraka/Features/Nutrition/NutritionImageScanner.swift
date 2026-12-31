import CoreML
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Vision

enum NutritionImageScanner {
    enum ScanError: Error { case unreadableImage }

    /// The phone's own photo recognition. Works without internet, but only knows single foods.
    nonisolated static func scan(_ data: Data) throws -> [(label: String, confidence: Float)] {
        let image = try thumbnail(of: data, maximumSize: 1200)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let request = VNClassifyImageRequest()
        #if targetEnvironment(simulator)
        // The Simulator has no Neural Engine, so Vision must be told to use the processor.
        if let processor = try request.supportedComputeStageDevices[.main]?.first(where: { device in
            if case .cpu = device { true } else { false }
        }) {
            request.setComputeDevice(processor, for: .main)
        }
        #endif
        try handler.perform([request])
        return (request.results ?? []).prefix(10).map { ($0.identifier, $0.confidence) }
    }

    /// A smaller JPEG to send to Gemini. Drawing it again leaves out the photo's location and date.
    nonisolated static func smallCopy(of data: Data) throws -> Data {
        let image = try thumbnail(of: data, maximumSize: 1024)
        let copy = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(copy, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ScanError.unreadableImage
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ScanError.unreadableImage }
        return copy as Data
    }

    nonisolated private static func thumbnail(of data: Data, maximumSize: Int) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumSize,
              ] as CFDictionary) else { throw ScanError.unreadableImage }
        return image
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
