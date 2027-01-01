//
//  VehicleCutout.swift
//  KWh Gas Companion
//
//  Lifts your car out of its photo, on the device, so it can drive on the road.
//

import UIKit
import Vision
import CoreImage

@MainActor
enum VehicleCutout {
    enum CutoutError: LocalizedError {
        case nothingFound
        var errorDescription: String? {
            "Couldn't find a car in this photo. Try one taken from the side, with the whole car in view."
        }
    }

    private static let cache = NSCache<NSString, UIImage>()

    private static func url(_ id: UUID) -> URL {
        let folder = URL.documentsDirectory.appending(path: "VehiclePhotos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "cutout-\(id.uuidString).png")
    }

    static func image(for id: UUID) -> UIImage? {
        let key = id.uuidString as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(contentsOfFile: url(id).path(percentEncoded: false)) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    static func delete(for id: UUID) {
        cache.removeObject(forKey: id.uuidString as NSString)
        try? FileManager.default.removeItem(at: url(id))
    }

    private static func save(_ image: UIImage, for id: UUID) throws {
        guard let data = image.pngData() else { throw CutoutError.nothingFound }
        try data.write(to: url(id), options: .atomic)
        cache.setObject(image, forKey: id.uuidString as NSString)
    }

    /// Finds the main subject, drops everything else and saves the result.
    static func make(from photo: UIImage, for id: UUID) async throws -> UIImage {
        let cutout = try await Task.detached(priority: .userInitiated) { () throws -> UIImage in
            let small = resized(photo, longest: 1_400)
            guard let source = small.cgImage else { throw CutoutError.nothingFound }
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: source)
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { throw CutoutError.nothingFound }
            let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
            let picture = CIImage(cvPixelBuffer: buffer)
            guard let output = CIContext().createCGImage(picture, from: picture.extent) else { throw CutoutError.nothingFound }
            return UIImage(cgImage: output)
        }.value
        try save(cutout, for: id)
        return cutout
    }

    /// Turns the car to face the other way.
    static func flip(for id: UUID) throws {
        guard let image = image(for: id) else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let flipped = UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            context.cgContext.translateBy(x: image.size.width, y: 0)
            context.cgContext.scaleBy(x: -1, y: 1)
            image.draw(at: .zero)
        }
        try save(flipped, for: id)
    }

    /// Redraws upright at a sensible size. Camera photos carry their rotation separately.
    private nonisolated static func resized(_ image: UIImage, longest: CGFloat) -> UIImage {
        let scale = min(1, longest / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
