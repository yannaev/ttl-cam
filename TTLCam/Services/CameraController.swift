@preconcurrency import AVFoundation
import Foundation
import Observation
import UIKit

enum CameraFlashMode: CaseIterable, Sendable {
    case auto
    case on
    case off

    var next: CameraFlashMode {
        switch self {
        case .auto: return .on
        case .on: return .off
        case .off: return .auto
        }
    }

    var avFlashMode: AVCaptureDevice.FlashMode {
        switch self {
        case .auto: return .auto
        case .on: return .on
        case .off: return .off
        }
    }

    var symbolName: String {
        switch self {
        case .auto: return "bolt.badge.automatic.fill"
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        }
    }

    var isActiveHighlight: Bool {
        self == .on
    }
}

struct LensPreset: Identifiable, Hashable, Sendable {
    let id: String
    let displayFactor: CGFloat
    let videoZoomFactor: CGFloat

    var label: String {
        if abs(displayFactor - 0.5) < 0.05 {
            return ".5"
        }
        let rounded = (displayFactor * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        }
        return String(format: "%.1f", rounded)
    }
}

enum CameraAuthorizationState: Sendable, Equatable {
    case undetermined
    case authorized
    case denied
}

@MainActor
@Observable
final class CameraController: NSObject {
    // MARK: - Published UI State

    private(set) var authorizationState: CameraAuthorizationState = .undetermined
    private(set) var isSessionRunning = false
    private(set) var isCapturing = false
    private(set) var position: AVCaptureDevice.Position = .back
    private(set) var flashMode: CameraFlashMode = .auto
    private(set) var isTorchOn = false
    private(set) var hasTorch = false
    private(set) var hasFlash = false

    private(set) var lensPresets: [LensPreset] = [
        LensPreset(id: "1", displayFactor: 1.0, videoZoomFactor: 1.0)
    ]
    private(set) var currentDisplayZoom: CGFloat = 1.0
    private(set) var minDisplayZoom: CGFloat = 1.0
    private(set) var maxDisplayZoom: CGFloat = 10.0
    private(set) var exposureBias: Float = 0.0
    private(set) var exposureBiasRange: ClosedRange<Float> = -2.0...2.0
    private(set) var isAEAFLocked = false

    #if targetEnvironment(simulator)
    let isSimulator = true
    #else
    let isSimulator = false
    #endif

    // MARK: - AVFoundation

    @ObservationIgnored nonisolated let session = AVCaptureSession()

    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "com.ttlcam.camera.session", qos: .userInitiated)
    @ObservationIgnored nonisolated(unsafe) private var videoDeviceInput: AVCaptureDeviceInput?
    @ObservationIgnored nonisolated(unsafe) private let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored nonisolated(unsafe) private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored nonisolated(unsafe) private var isConfigured = false
    @ObservationIgnored nonisolated(unsafe) private var wideBaseZoomFactor: CGFloat = 1.0
    @ObservationIgnored nonisolated(unsafe) private var subjectAreaObserver: NSObjectProtocol?
    @ObservationIgnored nonisolated(unsafe) private var aeAFLockWorkItem: DispatchWorkItem?
    @ObservationIgnored nonisolated(unsafe) private var isDeviceLockedFlag = false

    @ObservationIgnored private var activePhotoCaptureContinuation: CheckedContinuation<Data, Error>?

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        authorizationState = .authorized
        hasTorch = true
        hasFlash = true
        lensPresets = [
            LensPreset(id: "0.5", displayFactor: 0.5, videoZoomFactor: 1.0),
            LensPreset(id: "1", displayFactor: 1.0, videoZoomFactor: 2.0),
            LensPreset(id: "2", displayFactor: 2.0, videoZoomFactor: 4.0),
            LensPreset(id: "3", displayFactor: 3.0, videoZoomFactor: 6.0)
        ]
        minDisplayZoom = 0.5
        maxDisplayZoom = 10.0
        currentDisplayZoom = 1.0
        isSessionRunning = true
        #endif
    }

    // MARK: - Lifecycle

    func checkPermissionsAndStart() async {
        #if targetEnvironment(simulator)
        authorizationState = .authorized
        isSessionRunning = true
        return
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorizationState = .authorized
            startSession()
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            authorizationState = granted ? .authorized : .denied
            if granted {
                startSession()
            }
        case .denied, .restricted:
            authorizationState = .denied
        @unknown default:
            authorizationState = .denied
        }
        #endif
    }

    func startSession() {
        #if targetEnvironment(simulator)
        isSessionRunning = true
        return
        #else
        guard authorizationState == .authorized else { return }
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession(for: .back)
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            Task { @MainActor in
                self.isSessionRunning = self.session.isRunning
            }
        }
        #endif
    }

    func stopSession() {
        #if targetEnvironment(simulator)
        isTorchOn = false
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.aeAFLockWorkItem?.cancel()
            self.setTorchLocked(false)
            if self.session.isRunning {
                self.session.stopRunning()
            }
            Task { @MainActor in
                self.isTorchOn = false
                self.isSessionRunning = false
            }
        }
        #endif
    }

    // MARK: - Controls

    func cycleFlashMode() {
        flashMode = flashMode.next
    }

    func toggleTorch() {
        guard hasTorch else { return }
        let targetState = !isTorchOn
        #if targetEnvironment(simulator)
        isTorchOn = targetState
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let actual = self.setTorchLocked(targetState)
            Task { @MainActor in
                self.isTorchOn = actual
            }
        }
        #endif
    }

    func flipCamera() {
        let nextPosition: AVCaptureDevice.Position = (position == .back) ? .front : .back
        isAEAFLocked = false
        #if targetEnvironment(simulator)
        position = nextPosition
        isTorchOn = false
        hasTorch = (nextPosition == .back)
        hasFlash = (nextPosition == .back)
        if nextPosition == .front {
            lensPresets = [LensPreset(id: "1", displayFactor: 1.0, videoZoomFactor: 1.0)]
            minDisplayZoom = 1.0
            maxDisplayZoom = 3.0
            currentDisplayZoom = 1.0
        } else {
            lensPresets = [
                LensPreset(id: "0.5", displayFactor: 0.5, videoZoomFactor: 1.0),
                LensPreset(id: "1", displayFactor: 1.0, videoZoomFactor: 2.0),
                LensPreset(id: "2", displayFactor: 2.0, videoZoomFactor: 4.0),
                LensPreset(id: "3", displayFactor: 3.0, videoZoomFactor: 6.0)
            ]
            minDisplayZoom = 0.5
            maxDisplayZoom = 10.0
            currentDisplayZoom = 1.0
        }
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.aeAFLockWorkItem?.cancel()
            self.isDeviceLockedFlag = false
            self.setTorchLocked(false)
            self.configureSession(for: nextPosition)
        }
        #endif
    }

    func selectLens(_ preset: LensPreset) {
        currentDisplayZoom = preset.displayFactor
        #if !targetEnvironment(simulator)
        let targetFactor = preset.videoZoomFactor
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            let clamped = max(device.minAvailableVideoZoomFactor, min(targetFactor, device.maxAvailableVideoZoomFactor))
            do {
                try device.lockForConfiguration()
                device.cancelVideoZoomRamp()
                device.ramp(toVideoZoomFactor: clamped, withRate: 10.0)
                device.unlockForConfiguration()
            } catch {
                // Ignore transient errors
            }
        }
        #endif
    }

    func setDisplayZoom(_ displayFactor: CGFloat) {
        let clampedDisplay = max(minDisplayZoom, min(displayFactor, maxDisplayZoom))
        currentDisplayZoom = clampedDisplay
        #if !targetEnvironment(simulator)
        let base = wideBaseZoomFactor
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            let targetVideoZoom = clampedDisplay * base
            let clamped = max(device.minAvailableVideoZoomFactor, min(targetVideoZoom, device.maxAvailableVideoZoomFactor))
            do {
                try device.lockForConfiguration()
                device.cancelVideoZoomRamp()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch {
                // Ignore
            }
        }
        #endif
    }

    /// Single tap: focuses & exposes at point, unlocks any previous AE/AF lock, and resumes continuous auto when scene moves.
    func focusAndExpose(at devicePoint: CGPoint) {
        isAEAFLocked = false
        exposureBias = 0
        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            self.aeAFLockWorkItem?.cancel()
            self.isDeviceLockedFlag = false
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.setExposureTargetBias(0, completionHandler: nil)
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {
                // Ignore
            }
        }
        #endif
    }

    /// Long press: focuses & exposes at point and locks both focus & exposure (AE/AF Lock) until user taps again.
    func lockFocusAndExpose(at devicePoint: CGPoint) {
        isAEAFLocked = true
        exposureBias = 0
        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            self.aeAFLockWorkItem?.cancel()
            self.isDeviceLockedFlag = true
            do {
                try device.lockForConfiguration()
                device.isSubjectAreaChangeMonitoringEnabled = false
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.setExposureTargetBias(0, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {
                return
            }

            // Give the lens & exposure ~0.45s to settle on the pressed subject, then lock both
            let lockWork = DispatchWorkItem { [weak self] in
                guard let self, self.isDeviceLockedFlag, let currentDevice = self.videoDeviceInput?.device else { return }
                do {
                    try currentDevice.lockForConfiguration()
                    if currentDevice.isFocusModeSupported(.locked) {
                        currentDevice.focusMode = .locked
                    }
                    if currentDevice.isExposureModeSupported(.locked) {
                        currentDevice.exposureMode = .locked
                    }
                    currentDevice.unlockForConfiguration()
                } catch {
                    // Ignore
                }
            }
            self.aeAFLockWorkItem = lockWork
            self.sessionQueue.asyncAfter(deadline: .now() + 0.45, execute: lockWork)
        }
        #endif
    }

    func setExposureBias(_ bias: Float, relockAfterAdjust: Bool = false) {
        let clamped = max(exposureBiasRange.lowerBound, min(bias, exposureBiasRange.upperBound))
        exposureBias = clamped
        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            let deviceClamped = max(device.minExposureTargetBias, min(clamped, device.maxExposureTargetBias))
            do {
                try device.lockForConfiguration()
                // Exposure bias only takes effect while exposure is in an auto mode; re-lock after drag ends if AE/AF locked.
                if self.isDeviceLockedFlag, device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(deviceClamped, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {
                return
            }

            if relockAfterAdjust, self.isDeviceLockedFlag {
                self.aeAFLockWorkItem?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.isDeviceLockedFlag, let currentDevice = self.videoDeviceInput?.device else { return }
                    do {
                        try currentDevice.lockForConfiguration()
                        if currentDevice.isExposureModeSupported(.locked) {
                            currentDevice.exposureMode = .locked
                        }
                        currentDevice.unlockForConfiguration()
                    } catch {
                        // Ignore
                    }
                }
                self.aeAFLockWorkItem = work
                self.sessionQueue.asyncAfter(deadline: .now() + 0.25, execute: work)
            }
        }
        #endif
    }

    func capturePhoto() async throws -> Data {
        guard !isCapturing else { throw CameraError.captureInProgress }
        isCapturing = true
        defer { isCapturing = false }

        #if targetEnvironment(simulator)
        try await Task.sleep(for: .milliseconds(120))
        return makeSimulatorTestPhoto(zoom: currentDisplayZoom, position: position, torch: isTorchOn)
        #else
        let activeFlashMode = flashMode
        let torchActive = isTorchOn

        return try await withCheckedThrowingContinuation { continuation in
            self.activePhotoCaptureContinuation = continuation
            self.sessionQueue.async { [weak self] in
                guard let self else {
                    Task { @MainActor in
                        continuation.resume(throwing: CameraError.sessionUnavailable)
                    }
                    return
                }

                if let connection = self.photoOutput.connection(with: .video) {
                    if let coordinator = self.rotationCoordinator {
                        let angle = coordinator.videoRotationAngleForHorizonLevelCapture
                        if connection.isVideoRotationAngleSupported(angle) {
                            connection.videoRotationAngle = angle
                        }
                    }
                    if connection.isVideoMirroringSupported {
                        connection.isVideoMirrored = (self.videoDeviceInput?.device.position == .front)
                    }
                }

                let settings = AVCapturePhotoSettings()
                if torchActive {
                    settings.flashMode = .off
                } else if self.photoOutput.supportedFlashModes.contains(activeFlashMode.avFlashMode) {
                    settings.flashMode = activeFlashMode.avFlashMode
                }

                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
        #endif
    }

    // MARK: - Private Session Configuration

    nonisolated private func configureSession(for targetPosition: AVCaptureDevice.Position) {
        session.beginConfiguration()
        session.sessionPreset = .photo

        if let observer = subjectAreaObserver {
            NotificationCenter.default.removeObserver(observer)
            subjectAreaObserver = nil
        }

        if let existingInput = videoDeviceInput {
            session.removeInput(existingInput)
            videoDeviceInput = nil
        }

        guard let device = Self.bestCamera(for: targetPosition),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        videoDeviceInput = input

        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .balanced
        }

        let (presets, baseZoom, minDisplay, maxDisplay) = Self.buildLensConfiguration(for: device)
        wideBaseZoomFactor = baseZoom
        isDeviceLockedFlag = false

        do {
            try device.lockForConfiguration()
            let initialZoom = max(device.minAvailableVideoZoomFactor, min(baseZoom, device.maxAvailableVideoZoomFactor))
            device.videoZoomFactor = initialZoom
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.isSubjectAreaChangeMonitoringEnabled = false
            device.unlockForConfiguration()
        } catch {
            // Ignore
        }

        subjectAreaObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification,
            object: device,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.sessionQueue.async {
                self.resetToContinuousAutoIfUnlocked()
            }
        }

        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        isConfigured = true
        session.commitConfiguration()

        let supportsTorch = device.hasTorch && device.isTorchAvailable
        let supportsFlash = device.hasFlash
        let minExp = max(-2.0, device.minExposureTargetBias)
        let maxExp = min(2.0, device.maxExposureTargetBias)

        Task { @MainActor in
            self.position = targetPosition
            self.lensPresets = presets
            self.minDisplayZoom = minDisplay
            self.maxDisplayZoom = maxDisplay
            self.currentDisplayZoom = 1.0
            self.hasTorch = supportsTorch
            self.hasFlash = supportsFlash
            self.isTorchOn = false
            self.exposureBias = 0
            self.exposureBiasRange = minExp...maxExp
            self.isAEAFLocked = false
        }
    }

    nonisolated private func resetToContinuousAutoIfUnlocked() {
        guard !isDeviceLockedFlag, let device = videoDeviceInput?.device else { return }
        do {
            try device.lockForConfiguration()
            let center = CGPoint(x: 0.5, y: 0.5)
            if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusPointOfInterest = center
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposurePointOfInterest = center
                device.exposureMode = .continuousAutoExposure
            }
            device.setExposureTargetBias(0, completionHandler: nil)
            device.isSubjectAreaChangeMonitoringEnabled = false
            device.unlockForConfiguration()
            Task { @MainActor in
                self.exposureBias = 0
            }
        } catch {
            // Ignore
        }
    }

    @discardableResult
    nonisolated private func setTorchLocked(_ enabled: Bool) -> Bool {
        guard let device = videoDeviceInput?.device, device.hasTorch else { return false }
        do {
            try device.lockForConfiguration()
            if enabled, device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            let current = (device.torchMode == .on)
            device.unlockForConfiguration()
            return current
        } catch {
            return false
        }
    }

    nonisolated private static func bestCamera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .front {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }

        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]

        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: preferredTypes,
            mediaType: .video,
            position: .back
        )

        for type in preferredTypes {
            if let match = discovery.devices.first(where: { $0.deviceType == type }) {
                return match
            }
        }
        return discovery.devices.first
    }

    nonisolated private static func buildLensConfiguration(
        for device: AVCaptureDevice
    ) -> (presets: [LensPreset], wideBaseZoom: CGFloat, minDisplay: CGFloat, maxDisplay: CGFloat) {
        let constituents = device.constituentDevices
        let switchOvers = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
        let hasUltraWideFirst = constituents.first?.deviceType == .builtInUltraWideCamera

        let wideBaseZoom: CGFloat = (hasUltraWideFirst && !switchOvers.isEmpty) ? switchOvers[0] : 1.0
        let maxDeviceZoom = device.maxAvailableVideoZoomFactor

        var presets: [LensPreset] = []

        if hasUltraWideFirst {
            presets.append(LensPreset(id: "0.5", displayFactor: 0.5, videoZoomFactor: 1.0))
        }

        presets.append(LensPreset(id: "1", displayFactor: 1.0, videoZoomFactor: wideBaseZoom))

        var teleDisplayFactor: CGFloat?
        if hasUltraWideFirst, switchOvers.count >= 2 {
            teleDisplayFactor = switchOvers[1] / wideBaseZoom
        } else if !hasUltraWideFirst, !switchOvers.isEmpty {
            teleDisplayFactor = switchOvers[0] / wideBaseZoom
        }

        let twoXVideoZoom = wideBaseZoom * 2.0
        if twoXVideoZoom <= maxDeviceZoom {
            let matchesTele = teleDisplayFactor.map { abs($0 - 2.0) < 0.25 } ?? false
            if matchesTele || device.position == .back {
                presets.append(LensPreset(id: "2", displayFactor: 2.0, videoZoomFactor: twoXVideoZoom))
            }
        }

        if let teleDisplay = teleDisplayFactor, teleDisplay >= 2.4 {
            let roundedTele = (teleDisplay * 2).rounded() / 2
            let teleVideoZoom = teleDisplay * wideBaseZoom
            if teleVideoZoom <= maxDeviceZoom {
                presets.append(
                    LensPreset(
                        id: "\(roundedTele)",
                        displayFactor: roundedTele,
                        videoZoomFactor: teleVideoZoom
                    )
                )
            }
        }

        let minDisplay = device.minAvailableVideoZoomFactor / wideBaseZoom
        let maxDisplay = min(maxDeviceZoom / wideBaseZoom, 15.0)
        return (presets, wideBaseZoom, minDisplay, maxDisplay)
    }

    // MARK: - Simulator Test Photo Generator

    #if targetEnvironment(simulator)
    private func makeSimulatorTestPhoto(zoom: CGFloat, position: AVCaptureDevice.Position, torch: Bool) -> Data {
        let size = CGSize(width: 1500, height: 2000)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0).setFill()
            ctx.fill(rect)

            UIColor.white.withAlphaComponent(0.06).setStroke()
            let gridPath = UIBezierPath()
            for x in stride(from: 0, through: size.width, by: 75) {
                gridPath.move(to: CGPoint(x: x, y: 0))
                gridPath.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0, through: size.height, by: 75) {
                gridPath.move(to: CGPoint(x: 0, y: y))
                gridPath.addLine(to: CGPoint(x: size.width, y: y))
            }
            gridPath.lineWidth = 1.5
            gridPath.stroke()

            let cardRect = CGRect(x: 130, y: 560, width: size.width - 260, height: 840)
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 36)
            UIColor(white: 0.96, alpha: 1.0).setFill()
            cardPath.fill()

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            let timestamp = formatter.string(from: Date())
            let serial = String(UUID().uuidString.prefix(12)).uppercased()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 44, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 34, weight: .medium),
                .foregroundColor: UIColor.darkGray
            ]
            let accentAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 38, weight: .semibold),
                .foregroundColor: UIColor.systemBlue
            ]

            "TTL CAM · TEST SNAPSHOT".draw(at: CGPoint(x: 200, y: 650), withAttributes: titleAttrs)
            "S/N: \(serial)".draw(at: CGPoint(x: 200, y: 760), withAttributes: accentAttrs)
            "IP:  192.168.1.\(Int.random(in: 2...254))".draw(at: CGPoint(x: 200, y: 840), withAttributes: bodyAttrs)
            "LENS: \(String(format: "%.1fx", zoom)) (\(position == .back ? "BACK" : "FRONT"))".draw(
                at: CGPoint(x: 200, y: 920),
                withAttributes: bodyAttrs
            )
            "TORCH: \(torch ? "ON" : "OFF")".draw(at: CGPoint(x: 200, y: 1000), withAttributes: bodyAttrs)
            "TIME: \(timestamp)".draw(at: CGPoint(x: 200, y: 1120), withAttributes: bodyAttrs)

            UIColor.black.setFill()
            var barX: CGFloat = 200
            let barY: CGFloat = 1230
            for idx in 0..<42 {
                let width: CGFloat = (idx % 3 == 0) ? 14 : ((idx % 2 == 0) ? 8 : 5)
                ctx.fill(CGRect(x: barX, y: barY, width: width, height: 110))
                barX += width + ((idx % 4 == 0) ? 12 : 7)
            }
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }
    #endif
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor [weak self] in
            guard let self, let continuation = self.activePhotoCaptureContinuation else { return }
            self.activePhotoCaptureContinuation = nil

            if let error {
                continuation.resume(throwing: error)
            } else if let data {
                continuation.resume(returning: data)
            } else {
                continuation.resume(throwing: CameraError.emptyPhotoData)
            }
        }
    }
}

enum CameraError: LocalizedError {
    case captureInProgress
    case sessionUnavailable
    case emptyPhotoData

    var errorDescription: String? {
        switch self {
        case .captureInProgress:
            return String(localized: "error.capture_in_progress")
        case .sessionUnavailable:
            return String(localized: "error.camera_unavailable")
        case .emptyPhotoData:
            return String(localized: "error.empty_photo")
        }
    }
}
