import Foundation
import ImageIO
import Observation
import UIKit

@MainActor
@Observable
final class PhotoStorageManager {
    private(set) var photos: [TempPhoto] = []

    private let fileManager = FileManager.default
    private let storageDirectory: URL
    private let metadataURL: URL

    var totalStorageBytes: Int64 {
        photos.reduce(0) { $0 + $1.byteSize }
    }

    var formattedTotalStorage: String {
        ByteCountFormatter.string(fromByteCount: totalStorageBytes, countStyle: .file)
    }

    var latestPhoto: TempPhoto? {
        photos.first
    }

    init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.storageDirectory = appSupport.appendingPathComponent("TTLCamPhotos", isDirectory: true)
        self.metadataURL = storageDirectory.appendingPathComponent("metadata.json")

        prepareStorageDirectory()
        loadMetadata()
        purgeExpired()
    }

    func imageURL(for photo: TempPhoto) -> URL {
        storageDirectory.appendingPathComponent(photo.filename)
    }

    func thumbnailURL(for photo: TempPhoto) -> URL {
        storageDirectory.appendingPathComponent(photo.thumbFilename)
    }

    func loadImage(for photo: TempPhoto) -> UIImage? {
        UIImage(contentsOfFile: imageURL(for: photo).path)
    }

    func loadImageData(for photo: TempPhoto) -> Data? {
        try? Data(contentsOf: imageURL(for: photo))
    }

    func loadThumbnail(for photo: TempPhoto) -> UIImage? {
        if let thumb = UIImage(contentsOfFile: thumbnailURL(for: photo).path) {
            return thumb
        }
        return loadImage(for: photo)
    }

    func saveCapturedPhoto(
        rawData: Data,
        quality: ImageQuality,
        ttl: TimeInterval
    ) async throws -> (photo: TempPhoto, jpegData: Data) {
        let storageDir = storageDirectory
        let now = Date()
        let expiresAt = now.addingTimeInterval(ttl)
        let id = UUID()

        let result = try await Task.detached(priority: .userInitiated) { () throws -> (TempPhoto, Data) in
            let processed = try Self.encodeJPEG(from: rawData, quality: quality)
            let thumbData = Self.makeThumbnailData(from: processed.data, maxPixelSize: 420)

            let filename = "\(id.uuidString).jpg"
            let thumbFilename = "\(id.uuidString)_thumb.jpg"

            let fileURL = storageDir.appendingPathComponent(filename)
            let thumbURL = storageDir.appendingPathComponent(thumbFilename)

            try processed.data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            Self.excludeFromBackup(fileURL)

            if let thumbData {
                try? thumbData.write(to: thumbURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                Self.excludeFromBackup(thumbURL)
            }

            let record = TempPhoto(
                id: id,
                filename: filename,
                thumbFilename: thumbFilename,
                createdAt: now,
                expiresAt: expiresAt,
                byteSize: Int64(processed.data.count),
                pixelWidth: processed.width,
                pixelHeight: processed.height
            )
            return (record, processed.data)
        }.value

        photos.insert(result.0, at: 0)
        persistMetadata()
        return result
    }

    func delete(_ photo: TempPhoto) {
        delete(ids: [photo.id])
    }

    func delete(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let toRemove = photos.filter { ids.contains($0.id) }
        for item in toRemove {
            removeFiles(for: item)
        }
        photos.removeAll { ids.contains($0.id) }
        persistMetadata()
    }

    func deleteAll() {
        for item in photos {
            removeFiles(for: item)
        }
        photos.removeAll()
        persistMetadata()
    }

    @discardableResult
    func purgeExpired(now: Date = Date()) -> Int {
        let expired = photos.filter { $0.isExpired(at: now) }
        guard !expired.isEmpty else { return 0 }

        for item in expired {
            removeFiles(for: item)
        }
        photos.removeAll { $0.isExpired(at: now) }
        persistMetadata()
        return expired.count
    }

    // MARK: - Private

    private func prepareStorageDirectory() {
        if !fileManager.fileExists(atPath: storageDirectory.path) {
            try? fileManager.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        }
        Self.excludeFromBackup(storageDirectory)
    }

    private func loadMetadata() {
        guard let data = try? Data(contentsOf: metadataURL) else {
            photos = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([TempPhoto].self, from: data) {
            photos = decoded.filter { fileManager.fileExists(atPath: imageURL(for: $0).path) }
                .sorted { $0.createdAt > $1.createdAt }
        } else {
            photos = []
        }
    }

    private func persistMetadata() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(photos) else { return }
        try? data.write(to: metadataURL, options: [.atomic])
        Self.excludeFromBackup(metadataURL)
    }

    private func removeFiles(for photo: TempPhoto) {
        try? fileManager.removeItem(at: imageURL(for: photo))
        try? fileManager.removeItem(at: thumbnailURL(for: photo))
    }

    nonisolated private static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    nonisolated private static func encodeJPEG(
        from rawData: Data,
        quality: ImageQuality
    ) throws -> (data: Data, width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithData(rawData as CFData, nil) else {
            throw StorageError.invalidImageData
        }

        let cgImage: CGImage
        if let maxDimension = quality.maxPixelDimension {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(maxDimension),
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let downsampled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                throw StorageError.encodingFailed
            }
            cgImage = downsampled
        } else {
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            let width = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
            let height = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
            let maxSide = max(width, height, 1)
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxSide,
                kCGImageSourceShouldCacheImmediately: true
            ]
            if let oriented = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                cgImage = oriented
            } else if let direct = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                cgImage = direct
            } else {
                throw StorageError.encodingFailed
            }
        }

        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        guard let jpegData = uiImage.jpegData(compressionQuality: quality.jpegCompressionQuality) else {
            throw StorageError.encodingFailed
        }

        return (jpegData, cgImage.width, cgImage.height)
    }

    nonisolated private static func makeThumbnailData(from jpegData: Data, maxPixelSize: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(jpegData as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgThumb).jpegData(compressionQuality: 0.78)
    }
}

enum StorageError: LocalizedError {
    case invalidImageData
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return String(localized: "error.invalid_image")
        case .encodingFailed:
            return String(localized: "error.encoding_failed")
        }
    }
}
