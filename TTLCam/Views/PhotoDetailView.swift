import SwiftUI
import UIKit

struct PhotoDetailView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoStorageManager.self) private var storage
    @Environment(\.dismiss) private var dismiss

    @State private var currentPhotoID: UUID
    @State private var copiedFeedback = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var isSavingToPhotos = false
    @State private var savedToPhotosFeedback = false
    @State private var sharePayload: SharePayload?
    @State private var alertMessage: String?

    init(initialPhotoID: UUID) {
        _currentPhotoID = State(initialValue: initialPhotoID)
    }

    private var currentPhoto: TempPhoto? {
        storage.photos.first { $0.id == currentPhotoID } ?? storage.photos.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if !storage.photos.isEmpty {
                TabView(selection: $currentPhotoID) {
                    ForEach(storage.photos) { photo in
                        ZoomablePhotoPage(image: storage.loadImage(for: photo))
                            .tag(photo.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }

            bottomActionBar
        }
        .background(Color.black.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(Color.black.opacity(0.92), for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if let photo = currentPhoto {
                    VStack(spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: "timer")
                                .font(.system(size: 11, weight: .semibold))
                            Text(photo.formattedRemainingTime())
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(photo.isExpiringSoon ? Color.orange : Color.white)

                        Text("\(photo.formattedDimensions) · \(photo.formattedFileSize)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .alert(
            String(localized: "common.error"),
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )
        ) {
            Button(String(localized: "common.ok"), role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onChange(of: currentPhotoID) { _, _ in
            copiedFeedback = false
            savedToPhotosFeedback = false
        }
        .onChange(of: storage.photos.count) { _, newCount in
            if newCount == 0 {
                dismiss()
            } else if !storage.photos.contains(where: { $0.id == currentPhotoID }),
                      let first = storage.photos.first {
                currentPhotoID = first.id
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Unified Bottom Action Bar (matching Gallery Select bar)

    private var bottomActionBar: some View {
        HStack(spacing: 10) {
            Button {
                copyCurrentPhoto()
            } label: {
                Label(
                    copiedFeedback ? String(localized: "toast.copied") : String(localized: "action.copy"),
                    systemImage: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc.fill"
                )
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(copiedFeedback ? Color.white : Color.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(copiedFeedback ? Color.green : Color.white)
                )
                .animation(.snappy(duration: 0.2), value: copiedFeedback)
            }
            .buttonStyle(.plain)

            Button {
                saveCurrentToPhotos()
            } label: {
                Group {
                    if isSavingToPhotos {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: savedToPhotosFeedback ? "checkmark" : "square.and.arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(savedToPhotosFeedback ? .green : .white)
                    }
                }
                .frame(width: 46, height: 46)
                .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .disabled(isSavingToPhotos)
            .accessibilityLabel(String(localized: "action.save_to_photos"))

            Button {
                if let photo = currentPhoto {
                    sharePayload = SharePayload(items: [storage.imageURL(for: photo)])
                }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .accessibilityLabel(String(localized: "action.share"))

            Button(role: .destructive) {
                deleteCurrentPhoto()
            } label: {
                Image(systemName: "trash.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .accessibilityLabel(String(localized: "action.delete"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
    }

    // MARK: - Actions

    private func copyCurrentPhoto() {
        guard let photo = currentPhoto,
              let data = storage.loadImageData(for: photo) else { return }

        ClipboardService.copyJPEG(
            data,
            expiresAt: settings.expireClipboardWithTTL ? photo.expiresAt : nil
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        copyFeedbackTask?.cancel()
        withAnimation(.snappy(duration: 0.2)) {
            copiedFeedback = true
        }
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                copiedFeedback = false
            }
        }
    }

    private func saveCurrentToPhotos() {
        guard let photo = currentPhoto else { return }
        let fileURL = storage.imageURL(for: photo)

        isSavingToPhotos = true
        Task {
            defer { isSavingToPhotos = false }
            do {
                try await PhotosExporter.saveToPhotoLibrary(fileURL: fileURL)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation {
                    savedToPhotosFeedback = true
                }
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

    private func deleteCurrentPhoto() {
        guard let photo = currentPhoto else { return }
        let currentIndex = storage.photos.firstIndex(where: { $0.id == photo.id })
        storage.delete(photo)

        if storage.photos.isEmpty {
            dismiss()
        } else if let idx = currentIndex {
            let nextIdx = min(idx, storage.photos.count - 1)
            currentPhotoID = storage.photos[nextIdx].id
        }
    }
}

private struct ZoomablePhotoPage: View {
    let image: UIImage?

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let updated = lastScale * value
                                scale = min(max(updated, 1.0), 5.0)
                                if scale <= 1.01 {
                                    offset = .zero
                                    lastOffset = .zero
                                }
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1.01 {
                                    withAnimation(.snappy) {
                                        scale = 1.0
                                        lastScale = 1.0
                                        offset = .zero
                                        lastOffset = .zero
                                    }
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                guard scale > 1.01 else { return }
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            },
                        including: scale > 1.01 ? .all : .subviews
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.snappy(duration: 0.25)) {
                            if scale > 1.01 {
                                scale = 1.0
                                lastScale = 1.0
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                            }
                        }
                    }
            } else {
                ProgressView()
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .clipped()
    }
}
