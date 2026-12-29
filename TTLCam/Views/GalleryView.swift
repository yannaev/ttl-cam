import Combine
import SwiftUI
import UIKit

struct GalleryView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoStorageManager.self) private var storage
    @Environment(\.dismiss) private var dismiss

    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var viewerPhotoID: UUID?
    @State private var showDeleteAllConfirmation = false
    @State private var sharePayload: SharePayload?
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var now = Date()

    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    private let refreshTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.black.ignoresSafeArea()

                if storage.photos.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(storage.photos) { photo in
                                GalleryGridTile(
                                    photo: photo,
                                    thumbnail: storage.loadThumbnail(for: photo),
                                    now: now,
                                    isSelecting: isSelecting,
                                    isSelected: selectedIDs.contains(photo.id)
                                )
                                .onTapGesture {
                                    handleTileTap(photo)
                                }
                            }
                        }
                        .padding(.bottom, isSelecting ? 88 : 16)
                    }
                }

                if isSelecting {
                    selectionActionBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let toastMessage {
                    toastBanner(toastMessage)
                        .padding(.bottom, isSelecting ? 84 : 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(
                isSelecting
                    ? String(format: String(localized: "gallery.selected_count"), selectedIDs.count)
                    : String(localized: "gallery.title")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.92), for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isSelecting {
                        Button(String(localized: "common.cancel")) {
                            withAnimation(.snappy(duration: 0.2)) {
                                isSelecting = false
                                selectedIDs.removeAll()
                            }
                        }
                    } else {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .accessibilityLabel(String(localized: "common.close"))
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !storage.photos.isEmpty {
                        if isSelecting {
                            Button(
                                selectedIDs.count == storage.photos.count
                                    ? String(localized: "gallery.deselect_all")
                                    : String(localized: "gallery.select_all")
                            ) {
                                if selectedIDs.count == storage.photos.count {
                                    selectedIDs.removeAll()
                                } else {
                                    selectedIDs = Set(storage.photos.map(\.id))
                                }
                            }
                        } else {
                            Button(String(localized: "gallery.select")) {
                                withAnimation(.snappy(duration: 0.2)) {
                                    isSelecting = true
                                    selectedIDs.removeAll()
                                }
                            }

                            Button(role: .destructive) {
                                showDeleteAllConfirmation = true
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel(String(localized: "gallery.delete_all"))
                        }
                    }
                }
            }
            .confirmationDialog(
                String(localized: "gallery.delete_all.title"),
                isPresented: $showDeleteAllConfirmation,
                titleVisibility: .visible
            ) {
                Button(String(localized: "gallery.delete_all.confirm"), role: .destructive) {
                    storage.deleteAll()
                    selectedIDs.removeAll()
                    isSelecting = false
                }
                Button(String(localized: "common.cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "gallery.delete_all.message"))
            }
            .navigationDestination(item: $viewerPhotoID) { photoID in
                PhotoDetailView(initialPhotoID: photoID)
                    .environment(settings)
                    .environment(storage)
            }
            .sheet(item: $sharePayload) { payload in
                ActivityShareSheet(items: payload.items)
            }
            .onReceive(refreshTimer) { currentDate in
                now = currentDate
                storage.purgeExpired(now: currentDate)
                selectedIDs = selectedIDs.intersection(Set(storage.photos.map(\.id)))
            }
            .onAppear {
                now = Date()
                storage.purgeExpired(now: now)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Subviews

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label(String(localized: "gallery.empty.title"), systemImage: "camera.metering.none")
        } description: {
            Text(String(localized: "gallery.empty.subtitle"))
        } actions: {
            Button(String(localized: "gallery.empty.action")) {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(.black)
        }
    }

    private var selectionActionBar: some View {
        let hasSelection = !selectedIDs.isEmpty

        return HStack(spacing: 12) {
            Button {
                copySelectedPhotos()
            } label: {
                Label(String(localized: "action.copy"), systemImage: "doc.on.doc.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(hasSelection ? .black : .white.opacity(0.4))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .fill(hasSelection ? Color.white : Color.white.opacity(0.14))
                    )
            }
            .disabled(!hasSelection)

            Button {
                shareSelectedPhotos()
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(hasSelection ? .white : .white.opacity(0.35))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .disabled(!hasSelection)
            .accessibilityLabel(String(localized: "action.share"))

            Button(role: .destructive) {
                deleteSelectedPhotos()
            } label: {
                Image(systemName: "trash.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(hasSelection ? .red : .red.opacity(0.35))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .disabled(!hasSelection)
            .accessibilityLabel(String(localized: "action.delete"))
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
    }

    private func toastBanner(_ message: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(message)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Capsule().fill(.ultraThinMaterial))
        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }

    // MARK: - Actions

    private func handleTileTap(_ photo: TempPhoto) {
        if isSelecting {
            UISelectionFeedbackGenerator().selectionChanged()
            if selectedIDs.contains(photo.id) {
                selectedIDs.remove(photo.id)
            } else {
                selectedIDs.insert(photo.id)
            }
        } else {
            viewerPhotoID = photo.id
        }
    }

    private func copySelectedPhotos() {
        let selectedPhotos = storage.photos.filter { selectedIDs.contains($0.id) }
        let jpegItems = selectedPhotos.compactMap { storage.loadImageData(for: $0) }
        guard !jpegItems.isEmpty else { return }

        let earliestExpiry = selectedPhotos.map(\.expiresAt).min()
        ClipboardService.copyJPEGs(
            jpegItems,
            expiresAt: settings.expireClipboardWithTTL ? earliestExpiry : nil
        )

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let message = jpegItems.count == 1
            ? String(localized: "toast.copied")
            : String(format: String(localized: "toast.copied_multiple"), jpegItems.count)
        showToast(message)

        withAnimation(.snappy(duration: 0.2)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
    }

    private func shareSelectedPhotos() {
        let urls = storage.photos
            .filter { selectedIDs.contains($0.id) }
            .map { storage.imageURL(for: $0) }
        guard !urls.isEmpty else { return }
        sharePayload = SharePayload(items: urls)
    }

    private func deleteSelectedPhotos() {
        storage.delete(ids: selectedIDs)
        selectedIDs.removeAll()
        if storage.photos.isEmpty {
            isSelecting = false
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring(duration: 0.25)) {
            toastMessage = text
        }
        toastTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                toastMessage = nil
            }
        }
    }
}

private struct GalleryGridTile: View {
    let photo: TempPhoto
    let thumbnail: UIImage?
    let now: Date
    let isSelecting: Bool
    let isSelected: Bool

    var body: some View {
        Color.white.opacity(0.08)
            .aspectRatio(1, contentMode: .fill)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .overlay {
                if isSelected {
                    Color.blue.opacity(0.24)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Text(photo.formattedRemainingTime(from: now))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(photo.isExpiringSoon ? Color.orange : Color.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.68))
                    )
                    .padding(5)
            }
            .overlay(alignment: .topTrailing) {
                if isSelecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.85), isSelected ? Color.blue : Color.black.opacity(0.45))
                        .padding(6)
                }
            }
    }
}
