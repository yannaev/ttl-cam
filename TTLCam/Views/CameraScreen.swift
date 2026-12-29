import SwiftUI
import UIKit

struct CameraScreen: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoStorageManager.self) private var storage
    @Environment(\.openURL) private var openURL

    @Bindable var camera: CameraController
    @Binding var isShowingGallery: Bool
    @Binding var isShowingSettings: Bool

    @State private var shutterPressed = false
    @State private var showShutterFlash = false
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?

    @State private var focusPoint: CGPoint?
    @State private var showFocusReticle = false
    @State private var isReticleDimmed = false
    @State private var reticlePulseScale: CGFloat = 1.0
    @State private var focusFadeTask: Task<Void, Never>?
    @State private var exposureSliderStartBias: Float = 0

    @State private var pinchStartZoom: CGFloat = 1.0
    @State private var latestThumbnail: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.authorizationState {
            case .denied:
                permissionDeniedView
            case .undetermined, .authorized:
                cameraBody
            }
        }
        .statusBarHidden(false)
        .preferredColorScheme(.dark)
        .task {
            await camera.checkPermissionsAndStart()
            refreshLatestThumbnail()
        }
        .onChange(of: storage.latestPhoto?.id) { _, _ in
            refreshLatestThumbnail()
        }
        .fullScreenCover(isPresented: $isShowingGallery) {
            GalleryView()
                .environment(settings)
                .environment(storage)
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
                .environment(settings)
                .environment(storage)
                .presentationDetents([.large])
        }
    }

    // MARK: - Main Camera Layout

    private var cameraBody: some View {
        VStack(spacing: 0) {
            topControlsBar
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 12)

            viewfinderSection
                .frame(maxWidth: .infinity)

            Spacer(minLength: 14)

            bottomControlsBar
                .padding(.horizontal, 28)
                .padding(.bottom, 22)
        }
    }

    // MARK: - Top Bar

    private var topControlsBar: some View {
        HStack(spacing: 14) {
            if camera.hasFlash {
                Button {
                    triggerSelectionHaptic()
                    camera.cycleFlashMode()
                } label: {
                    Image(systemName: camera.flashMode.symbolName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(camera.flashMode.isActiveHighlight ? Color.yellow : Color.white)
                        .frame(width: 38, height: 38)
                        .background(
                            Circle()
                                .fill(camera.flashMode.isActiveHighlight ? Color.yellow.opacity(0.22) : Color.white.opacity(0.12))
                        )
                }
                .accessibilityLabel(String(localized: "camera.flash"))
            }

            if camera.hasTorch {
                Button {
                    triggerSelectionHaptic()
                    camera.toggleTorch()
                } label: {
                    Image(systemName: camera.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(camera.isTorchOn ? Color.black : Color.white)
                        .frame(width: 38, height: 38)
                        .background(
                            Circle()
                                .fill(camera.isTorchOn ? Color.yellow : Color.white.opacity(0.12))
                        )
                }
                .accessibilityLabel(String(localized: "camera.torch"))
            }

            Spacer()

            Button {
                isShowingSettings = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .semibold))
                    Text(settings.ttlPreset.localizedTitle)
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            .accessibilityLabel(String(localized: "settings.ttl.title"))

            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .accessibilityLabel(String(localized: "settings.title"))
        }
    }

    // MARK: - Viewfinder

    private var viewfinderSection: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = min(geo.size.height, width * 4.0 / 3.0)

            ZStack {
                if camera.isSimulator {
                    simulatorViewfinder(size: CGSize(width: width, height: height))
                } else {
                    CameraPreviewView(
                        session: camera.session,
                        isHardwareShutterEnabled: !isShowingGallery && !isShowingSettings,
                        onTapToFocus: { layerPoint, devicePoint in
                            handleFocusTap(at: layerPoint, devicePoint: devicePoint)
                        },
                        onLongPressToLock: { layerPoint, devicePoint in
                            handleAEAFLock(at: layerPoint, devicePoint: devicePoint)
                        },
                        onPinchZoomChanged: { scale, isStart in
                            handlePinch(scale: scale, isStart: isStart)
                        },
                        onHardwareShutter: {
                            captureAndProcess()
                        }
                    )
                }

                // Focus & exposure reticle
                if showFocusReticle, let point = focusPoint {
                    focusReticleView(at: point, bounds: CGSize(width: width, height: height))
                        .allowsHitTesting(false)
                }

                // Shutter blink feedback
                if showShutterFlash {
                    Color.black
                        .opacity(0.75)
                        .allowsHitTesting(false)
                }

                // Top banners (AE/AF Lock + Copied toast) and bottom lens selector
                VStack(spacing: 8) {
                    if camera.isAEAFLocked {
                        Text(String(localized: "camera.aeaf_lock"))
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.yellow))
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                            .padding(.top, 12)
                    }

                    if let message = toastMessage {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.green)
                            Text(message)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                                )
                        )
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, camera.isAEAFLocked ? 2 : 14)
                    }

                    Spacer()

                    if camera.lensPresets.count > 1 {
                        lensSelectorBar
                            .padding(.bottom, 14)
                    }
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        guard showFocusReticle || camera.isAEAFLocked else { return }
                        // Only treat vertical drags as exposure adjustment
                        guard abs(value.translation.height) > abs(value.translation.width) else { return }
                        isReticleDimmed = false
                        let delta = Float(-value.translation.height / 180.0) * 2.0
                        camera.setExposureBias(exposureSliderStartBias + delta, relockAfterAdjust: false)
                        scheduleFocusReticleFade()
                    }
                    .onEnded { value in
                        guard showFocusReticle || camera.isAEAFLocked else { return }
                        guard abs(value.translation.height) > abs(value.translation.width) else { return }
                        exposureSliderStartBias = camera.exposureBias
                        if camera.isAEAFLocked {
                            camera.setExposureBias(camera.exposureBias, relockAfterAdjust: true)
                        }
                        scheduleFocusReticleFade()
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    // MARK: - Lens Switcher

    private var lensSelectorBar: some View {
        let activePresetID = nearestPresetID(for: camera.currentDisplayZoom)

        return HStack(spacing: 8) {
            ForEach(camera.lensPresets) { preset in
                let isSelected = (preset.id == activePresetID)
                Button {
                    triggerSelectionHaptic()
                    withAnimation(.snappy(duration: 0.2)) {
                        camera.selectLens(preset)
                    }
                } label: {
                    Text(isSelected ? formattedCurrentZoomLabel(fallback: preset.label) : preset.label)
                        .font(.system(size: isSelected ? 13 : 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Color.yellow : Color.white)
                        .frame(width: isSelected ? 38 : 30, height: isSelected ? 38 : 30)
                        .background(
                            Circle()
                                .fill(Color.black.opacity(isSelected ? 0.65 : 0.35))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.45))
        )
    }

    private func nearestPresetID(for zoom: CGFloat) -> String? {
        camera.lensPresets.min { abs($0.displayFactor - zoom) < abs($1.displayFactor - zoom) }?.id
    }

    private func formattedCurrentZoomLabel(fallback: String) -> String {
        let zoom = camera.currentDisplayZoom
        if abs(zoom - 0.5) < 0.05 { return "0.5×" }
        let rounded = (zoom * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))×"
        }
        return String(format: "%.1f×", rounded)
    }

    // MARK: - Focus & Exposure Reticle

    private func focusReticleView(at point: CGPoint, bounds: CGSize) -> some View {
        let showSunOnLeft = point.x > bounds.width - 75
        let normalizedBias = CGFloat((camera.exposureBias - camera.exposureBiasRange.lowerBound)
            / max(0.01, camera.exposureBiasRange.upperBound - camera.exposureBiasRange.lowerBound))
        let sunOffsetY = (0.5 - normalizedBias) * 70

        return HStack(spacing: 10) {
            if showSunOnLeft {
                exposureIndicator(offsetY: sunOffsetY)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.yellow, lineWidth: camera.isAEAFLocked ? 2.0 : 1.5)
                    .frame(width: 74, height: 74)

                if camera.isAEAFLocked {
                    RoundedRectangle(cornerRadius: 1)
                        .stroke(Color.yellow.opacity(0.75), lineWidth: 1)
                        .frame(width: 58, height: 58)
                }
            }
            .scaleEffect(reticlePulseScale)

            if !showSunOnLeft {
                exposureIndicator(offsetY: sunOffsetY)
            }
        }
        .opacity(isReticleDimmed ? (camera.isAEAFLocked ? 0.55 : 0.0) : 1.0)
        .position(
            x: min(max(point.x, 48), bounds.width - 48),
            y: min(max(point.y, 48), bounds.height - 48)
        )
        .transition(.opacity.combined(with: .scale(scale: 1.15)))
    }

    private func exposureIndicator(offsetY: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(Color.yellow.opacity(0.45))
                .frame(width: 1.5, height: 82)
            Image(systemName: "sun.max.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.yellow)
                .offset(y: offsetY)
        }
        .frame(width: 22, height: 86)
    }

    // MARK: - Bottom Controls Bar

    private var bottomControlsBar: some View {
        HStack {
            Button {
                isShowingGallery = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if let thumb = latestThumbnail {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ZStack {
                                Color.white.opacity(0.12)
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                    }
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    )

                    if !storage.photos.isEmpty {
                        Text("\(storage.photos.count)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.yellow))
                            .offset(x: 6, y: -6)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "gallery.title"))

            Spacer()

            Button {
                captureAndProcess()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white, lineWidth: 4)
                        .frame(width: 76, height: 76)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 64, height: 64)
                        .scaleEffect(shutterPressed || camera.isCapturing ? 0.86 : 1.0)
                        .animation(.snappy(duration: 0.14), value: shutterPressed || camera.isCapturing)
                }
            }
            .buttonStyle(.plain)
            .disabled(camera.isCapturing)
            .accessibilityLabel(String(localized: "camera.shutter"))

            Spacer()

            Button {
                triggerSelectionHaptic()
                showFocusReticle = false
                camera.flipCamera()
            } label: {
                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .accessibilityLabel(String(localized: "camera.flip"))
        }
    }

    // MARK: - Simulator Viewfinder

    private func simulatorViewfinder(size: CGSize) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.11, blue: 0.14),
                    Color(red: 0.05, green: 0.06, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if camera.isTorchOn {
                RadialGradient(
                    colors: [Color.yellow.opacity(0.22), Color.clear],
                    center: .center,
                    startRadius: 20,
                    endRadius: size.width * 0.7
                )
            }

            VStack(spacing: 10) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 46, weight: .thin))
                    .foregroundStyle(.white.opacity(0.4))
                Text(String(localized: "camera.simulator.label"))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                Text("\(String(format: "%.1f×", camera.currentDisplayZoom)) · \(camera.position == .back ? "BACK" : "FRONT")")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.yellow.opacity(0.8))
            }
            .scaleEffect(min(max(camera.currentDisplayZoom, 0.7), 2.2))
            .animation(.easeOut(duration: 0.15), value: camera.currentDisplayZoom)
        }
        .contentShape(Rectangle())
        .onTapGesture { location in
            let normalized = CGPoint(
                x: location.x / max(size.width, 1),
                y: location.y / max(size.height, 1)
            )
            handleFocusTap(at: location, devicePoint: normalized)
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            handleAEAFLock(at: center, devicePoint: CGPoint(x: 0.5, y: 0.5))
        }
        .gesture(
            MagnificationGesture()
                .onChanged { value in
                    camera.setDisplayZoom(pinchStartZoom * value)
                }
                .onEnded { _ in
                    pinchStartZoom = camera.currentDisplayZoom
                }
        )
    }

    // MARK: - Permission Denied

    private var permissionDeniedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "camera.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.7))

            Text(String(localized: "camera.permission.title"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            Text(String(localized: "camera.permission.message"))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text(String(localized: "camera.permission.button"))
                    .font(.headline)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.white))
            }
            .padding(.top, 6)
        }
    }

    // MARK: - Actions

    private func captureAndProcess() {
        guard !camera.isCapturing else { return }

        shutterPressed = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        withAnimation(.easeInOut(duration: 0.09)) {
            showShutterFlash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            withAnimation(.easeOut(duration: 0.12)) {
                showShutterFlash = false
                shutterPressed = false
            }
        }

        let quality = settings.imageQuality
        let ttlDuration = settings.ttlPreset.duration
        let shouldAutoCopy = settings.autoCopyOnCapture
        let shouldExpireClipboard = settings.expireClipboardWithTTL

        Task {
            do {
                let rawData = try await camera.capturePhoto()
                let saved = try await storage.saveCapturedPhoto(
                    rawData: rawData,
                    quality: quality,
                    ttl: ttlDuration
                )

                if shouldAutoCopy {
                    ClipboardService.copyJPEG(
                        saved.jpegData,
                        expiresAt: shouldExpireClipboard ? saved.photo.expiresAt : nil
                    )
                    showToast(String(localized: "toast.copied"))
                } else {
                    showToast(String(localized: "toast.saved_temp"))
                }
                refreshLatestThumbnail()
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func handleFocusTap(at layerPoint: CGPoint, devicePoint: CGPoint) {
        focusPoint = layerPoint
        exposureSliderStartBias = 0
        isReticleDimmed = false
        reticlePulseScale = 1.18
        camera.focusAndExpose(at: devicePoint)
        withAnimation(.easeOut(duration: 0.18)) {
            showFocusReticle = true
            reticlePulseScale = 1.0
        }
        scheduleFocusReticleFade()
    }

    private func handleAEAFLock(at layerPoint: CGPoint, devicePoint: CGPoint) {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        focusPoint = layerPoint
        exposureSliderStartBias = 0
        isReticleDimmed = false
        camera.lockFocusAndExpose(at: devicePoint)

        // Native iPhone Camera double-pulse animation on AE/AF Lock
        reticlePulseScale = 1.32
        withAnimation(.easeOut(duration: 0.14)) {
            showFocusReticle = true
            reticlePulseScale = 0.92
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeInOut(duration: 0.12)) {
                reticlePulseScale = 1.12
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.easeOut(duration: 0.14)) {
                reticlePulseScale = 1.0
            }
        }
        scheduleFocusReticleFade()
    }

    private func scheduleFocusReticleFade() {
        focusFadeTask?.cancel()
        focusFadeTask = Task {
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) {
                if camera.isAEAFLocked {
                    isReticleDimmed = true
                } else {
                    showFocusReticle = false
                }
            }
        }
    }

    private func handlePinch(scale: CGFloat, isStart: Bool) {
        if isStart {
            pinchStartZoom = camera.currentDisplayZoom
        } else {
            camera.setDisplayZoom(pinchStartZoom * scale)
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring(duration: 0.28)) {
            toastMessage = text
        }
        toastTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                toastMessage = nil
            }
        }
    }

    private func refreshLatestThumbnail() {
        guard let latest = storage.latestPhoto else {
            latestThumbnail = nil
            return
        }
        latestThumbnail = storage.loadThumbnail(for: latest)
    }

    private func triggerSelectionHaptic() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
