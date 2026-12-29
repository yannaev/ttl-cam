import Foundation
import UIKit
import UniformTypeIdentifiers

enum ClipboardService {
    /// Copies JPEG image data to the system pasteboard.
    /// Universal Clipboard remains enabled (`localOnly` is not set) so photos can be pasted on nearby Macs.
    @MainActor
    static func copyJPEG(
        _ jpegData: Data,
        expiresAt: Date? = nil
    ) {
        copyJPEGs([jpegData], expiresAt: expiresAt)
    }

    @MainActor
    static func copyJPEGs(
        _ jpegItems: [Data],
        expiresAt: Date? = nil
    ) {
        guard !jpegItems.isEmpty else { return }

        let pasteboardItems: [[String: Any]] = jpegItems.map { data in
            [UTType.jpeg.identifier: data]
        }

        var options: [UIPasteboard.OptionsKey: Any] = [:]
        if let expiresAt, expiresAt > Date() {
            options[.expirationDate] = expiresAt
        }

        UIPasteboard.general.setItems(pasteboardItems, options: options)
    }
}
