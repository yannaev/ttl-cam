import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(PhotoStorageManager.self) private var storage
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteAllConfirmation = false

    var body: some View {
        @Bindable var bindableSettings = settings

        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "settings.ttl.picker"), selection: $bindableSettings.ttlPreset) {
                        ForEach(TTLPreset.allCases) { preset in
                            Text(preset.localizedTitle).tag(preset)
                        }
                    }
                } header: {
                    Text(String(localized: "settings.ttl.header"))
                } footer: {
                    Text(String(localized: "settings.ttl.footer"))
                }

                Section {
                    Toggle(
                        String(localized: "settings.clipboard.auto_copy"),
                        isOn: $bindableSettings.autoCopyOnCapture
                    )

                    Toggle(
                        String(localized: "settings.clipboard.expire"),
                        isOn: $bindableSettings.expireClipboardWithTTL
                    )
                } header: {
                    Text(String(localized: "settings.clipboard.header"))
                } footer: {
                    Text(String(localized: "settings.clipboard.footer"))
                }

                Section {
                    Picker(String(localized: "settings.quality.picker"), selection: $bindableSettings.imageQuality) {
                        ForEach(ImageQuality.allCases) { quality in
                            Text(quality.localizedTitle).tag(quality)
                        }
                    }
                } header: {
                    Text(String(localized: "settings.quality.header"))
                } footer: {
                    Text(settings.imageQuality.localizedSubtitle)
                }

                Section {
                    HStack {
                        Text(String(localized: "settings.storage.count"))
                        Spacer()
                        Text("\(storage.photos.count) · \(storage.formattedTotalStorage)")
                            .foregroundStyle(.secondary)
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.iphone")
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "settings.privacy.title"))
                                .font(.subheadline.weight(.medium))
                            Text(String(localized: "settings.privacy.subtitle"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button(role: .destructive) {
                        showDeleteAllConfirmation = true
                    } label: {
                        Text(String(localized: "gallery.delete_all"))
                    }
                    .disabled(storage.photos.isEmpty)
                } header: {
                    Text(String(localized: "settings.storage.header"))
                }
            }
            .navigationTitle(String(localized: "settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "common.done")) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                String(localized: "gallery.delete_all.title"),
                isPresented: $showDeleteAllConfirmation,
                titleVisibility: .visible
            ) {
                Button(String(localized: "gallery.delete_all.confirm"), role: .destructive) {
                    storage.deleteAll()
                }
                Button(String(localized: "common.cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "gallery.delete_all.message"))
            }
        }
    }
}
