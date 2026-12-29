@preconcurrency import AVFoundation
import AVKit
import SwiftUI
import UIKit

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let isHardwareShutterEnabled: Bool
    let onTapToFocus: (CGPoint, CGPoint) -> Void
    let onLongPressToLock: (CGPoint, CGPoint) -> Void
    let onPinchZoomChanged: (CGFloat, Bool) -> Void
    let onHardwareShutter: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onTapToFocus: onTapToFocus,
            onLongPressToLock: onLongPressToLock,
            onPinchZoomChanged: onPinchZoomChanged,
            onHardwareShutter: onHardwareShutter
        )
    }

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.45
        view.addGestureRecognizer(longPress)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        let captureInteraction = AVCaptureEventInteraction { event in
            if event.phase == .ended {
                context.coordinator.handleHardwareShutter()
            }
        }
        captureInteraction.isEnabled = isHardwareShutterEnabled
        view.addInteraction(captureInteraction)
        context.coordinator.captureInteraction = captureInteraction

        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        context.coordinator.onTapToFocus = onTapToFocus
        context.coordinator.onLongPressToLock = onLongPressToLock
        context.coordinator.onPinchZoomChanged = onPinchZoomChanged
        context.coordinator.onHardwareShutter = onHardwareShutter
        context.coordinator.captureInteraction?.isEnabled = isHardwareShutterEnabled
        if uiView.videoPreviewLayer.session !== session {
            uiView.videoPreviewLayer.session = session
        }
    }

    final class PreviewContainerView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTapToFocus: (CGPoint, CGPoint) -> Void
        var onLongPressToLock: (CGPoint, CGPoint) -> Void
        var onPinchZoomChanged: (CGFloat, Bool) -> Void
        var onHardwareShutter: () -> Void
        var captureInteraction: AVCaptureEventInteraction?

        init(
            onTapToFocus: @escaping (CGPoint, CGPoint) -> Void,
            onLongPressToLock: @escaping (CGPoint, CGPoint) -> Void,
            onPinchZoomChanged: @escaping (CGFloat, Bool) -> Void,
            onHardwareShutter: @escaping () -> Void
        ) {
            self.onTapToFocus = onTapToFocus
            self.onLongPressToLock = onLongPressToLock
            self.onPinchZoomChanged = onPinchZoomChanged
            self.onHardwareShutter = onHardwareShutter
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? PreviewContainerView else { return }
            let layerPoint = recognizer.location(in: view)
            let devicePoint = view.videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint)
            onTapToFocus(layerPoint, devicePoint)
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began,
                  let view = recognizer.view as? PreviewContainerView else { return }
            let layerPoint = recognizer.location(in: view)
            let devicePoint = view.videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint)
            onLongPressToLock(layerPoint, devicePoint)
        }

        @objc func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            switch recognizer.state {
            case .began:
                onPinchZoomChanged(1.0, true)
            case .changed:
                onPinchZoomChanged(recognizer.scale, false)
            default:
                break
            }
        }

        func handleHardwareShutter() {
            onHardwareShutter()
        }
    }
}
