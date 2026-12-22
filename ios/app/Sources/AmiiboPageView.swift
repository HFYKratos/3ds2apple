//
//  AmiiboPageView.swift
//  3ds2apple
//
//  The in-game menu's Amiibo page. It lists the dumps in Documents/Amiibo and
//  offers the app-side file actions: Load (Files picker, copies a .bin in),
//  Remove (unloads the active tag without deleting the dump), Restore backup
//  (puts the pre-write backup back and reloads the tag) and Format (asks the
//  runtime to clear the tag's app area/owner settings and write it back).
//  Tapping a list row loads/applies that dump to the running runtime.
//
//  What the runtime does with the tag is its own side (see AmiiboBridge): an
//  encrypted retail dump without keys is served read-only, so the page shows
//  a read-only note and hides Format; a write-back failure reported by the
//  runtime status is shown below. The runtime parses the dump; the info card
//  (name, UID, write count) displays its status JSON.
//
//  0.6.5 user-supplied keys: the Amiibo keys card imports a user-picked key
//  file (staged to Documents/Amiibo/Keys/key_retail.bin after runtime
//  validation), shows loaded/none/error state and removes keys. With keys an
//  encrypted retail dump loads as retail-encrypted (writable, writes stay
//  encrypted); without keys the 0.6.4 read-only fallback stays. Key bytes are
//  never read by the app, shown, logged or uploaded.
//
//  The list removes the old dependency on the Files picker (automation could not
//  reliably tap it) and the Files picker remains only for copying new dumps in.
//  The picker is a UIDocumentPickerViewController in a sheet because SwiftUI's
//  fileImporter does not present from the in-game overlay NavigationStack.
//
//  The page follows the in-game menu's card language (inset grouped cards, the
//  shared SettingsStyle icon tile, hairline dividers and semantic colours) and is
//  pushed inside InGameMenuView's NavigationStack, so it has no NavigationStack
//  of its own.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct AmiiboPageView: View {
    /// Copies a picked .bin into Documents/Amiibo only (does not load it).
    let onImport: (URL) -> String?
    /// Loads one of the dumps already in Documents/Amiibo (a tapped row).
    let onSelect: (URL) -> String?
    /// Unloads the active tag only; the dump and its backup stay on disk.
    let onRemove: () -> String?
    /// Puts the loaded dump's backup back and reloads it; nil when no backup exists.
    var onRestore: (() -> String?)? = nil
    /// Asks the runtime to format the loaded tag (clear app area/register info
    /// and write the cleared tag back); nil hides the Format row.
    var onFormat: (() -> String?)? = nil
    /// Re-reads the runtime status/backup state (called when the page opens).
    var onRefresh: () -> Void = {}
    /// The dump the runtime currently has loaded, shown with a checkmark.
    let loadedName: String?
    /// The loaded tag is read-only (encrypted retail dump without keys).
    var readOnly: Bool = false
    /// A pre-write backup exists for the loaded dump.
    var backupAvailable: Bool = false
    /// Runtime `zk_amiibo_status()` snapshot (name/UID/writes/last write/keys).
    var status: AmiiboRuntimeStatus = .empty
    /// Imports a user-picked key file (0.6.5); nil hides the Amiibo keys card.
    var onImportKeys: ((URL) -> String?)? = nil
    /// Removes the user-supplied keys (runtime keys + managed key file).
    var onRemoveKeys: (() -> String?)? = nil

    @State private var files: [AmiiboFile] = []
    @State private var keysFileExists = false
    @State private var picker: PickerMode? = nil
    @State private var errorMessage: String? = nil
    @State private var noticeMessage: String? = nil
    @State private var confirmation: Confirmation? = nil

    private enum PickerMode: String, Identifiable {
        case dump
        case keys

        var id: String { rawValue }
    }

    private enum Confirmation: Identifiable {
        case restore(name: String)
        case format
        case importKeys
        case removeKeys

        var id: String {
            switch self {
            case .restore(let name): return "restore-" + name
            case .format: return "format"
            case .importKeys: return "import-keys"
            case .removeKeys: return "remove-keys"
            }
        }
    }

    private let rowHorizontalPadding: CGFloat = 16
    private let cardSpacing: CGFloat = 20

    private var cardBackground: Color { Color(.secondarySystemGroupedBackground) }
    private var primaryText: Color { Color.primary }
    private var dividerColor: Color { Color(.separator) }

    private var tintBlue: Color { Color(.systemBlue) }
    private var tintGreen: Color { Color(.systemGreen) }
    private var tintOrange: Color { Color(.systemOrange) }
    private var accentRed: Color { Color(.systemRed) }

    var body: some View {
        VStack(alignment: .leading, spacing: cardSpacing) {
            actionsCard
            if loadedName != nil || status.loaded {
                infoCard
            }
            if !files.isEmpty {
                filesCard
            }
            if onImportKeys != nil || onRemoveKeys != nil {
                keysCard
            }
            if readOnly {
                noticeRow(icon: "lock.fill",
                          text: L10n.tr("This encrypted amiibo dump is read-only without keys. The game sees its character, but writes are not saved."),
                          color: tintOrange,
                          identifier: "amiibo-read-only")
            }
            if status.lastWrite == "failed" {
                noticeRow(icon: "exclamationmark.triangle.fill",
                          text: L10n.format("The last write was not saved: %@",
                                            status.lastWriteError ?? L10n.tr("unknown error")),
                          color: accentRed,
                          identifier: "amiibo-write-error")
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(accentRed)
                    .lineLimit(SettingsStyle.explanationLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, rowHorizontalPadding)
                    .accessibilityIdentifier("amiibo-error")
            }
            if let noticeMessage {
                Text(noticeMessage)
                    .font(.footnote)
                    .foregroundStyle(tintGreen)
                    .lineLimit(SettingsStyle.explanationLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, rowHorizontalPadding)
                    .accessibilityIdentifier("amiibo-notice")
            }
        }
        .onAppear {
            refreshFiles()
            onRefresh()
        }
        .sheet(item: $picker) { mode in
            AmiiboDocumentPicker(
                contentTypes: mode == .keys
                    ? [UTType.data]
                    : [UTType(filenameExtension: "bin") ?? UTType.data],
                onPick: { url in
                    picker = nil
                    switch mode {
                    case .dump: importPicked(url)
                    case .keys: importKeysPicked(url)
                    }
                },
                onCancel: { picker = nil }
            )
            .ignoresSafeArea()
        }
        .alert(item: $confirmation) { item in
            switch item {
            case .restore(let name):
                return Alert(
                    title: Text(L10n.format("Restore the backup of “%@”?", name)),
                    message: Text(L10n.tr("Replaces the current dump with its backup. Changes saved to the tag since the backup was created are lost.")),
                    primaryButton: .destructive(Text(L10n.tr("Restore"))) { restoreBackup() },
                    secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                )
            case .format:
                return Alert(
                    title: Text(L10n.tr("Format this amiibo?")),
                    message: Text(L10n.tr("Clears the tag's application area and owner/name settings, then writes the cleared tag back to its dump. Restore from the backup to undo this.")),
                    primaryButton: .destructive(Text(L10n.tr("Format"))) { formatAmiibo() },
                    secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                )
            case .importKeys:
                return Alert(
                    title: Text(L10n.tr("Import amiibo keys?")),
                    message: Text(L10n.tr("Importing keys reloads the loaded dump from its file and discards changes that were not written back yet. The key file is stored at Documents/Amiibo/Keys/key_retail.bin and is never uploaded.")),
                    primaryButton: .default(Text(L10n.tr("Import"))) { picker = .keys },
                    secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                )
            case .removeKeys:
                return Alert(
                    title: Text(L10n.tr("Remove amiibo keys?")),
                    message: Text(L10n.tr("Clears the runtime keys and removes key_retail.bin from Documents/Amiibo/Keys. The loaded encrypted dump is reloaded from its file (unsaved changes are discarded) and loads read-only again. Save a copy of the key file first if you need it.")),
                    primaryButton: .destructive(Text(L10n.tr("Remove"))) { removeKeys() },
                    secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                )
            }
        }
        .accessibilityIdentifier("amiibo-page")
    }

    // MARK: - Cards

    private var actionsCard: some View {
        card {
            actionRow(L10n.tr("Load"),
                      systemImage: "square.and.arrow.down",
                      tint: tintBlue,
                      identifier: "amiibo-load") {
                errorMessage = nil
                noticeMessage = nil
                picker = .dump
            }
            if loadedName != nil {
                rowDivider
                actionRow(L10n.tr("Remove amiibo"),
                          systemImage: "trash",
                          tint: accentRed,
                          identifier: "amiibo-remove",
                          destructive: true) {
                    removeLoaded()
                }
                if backupAvailable, onRestore != nil {
                    rowDivider
                    actionRow(L10n.tr("Restore backup"),
                              systemImage: "arrow.counterclockwise",
                              tint: tintOrange,
                              identifier: "amiibo-restore") {
                        errorMessage = nil
                        noticeMessage = nil
                        if let loadedName { confirmation = .restore(name: loadedName) }
                    }
                }
                if !readOnly, onFormat != nil {
                    rowDivider
                    actionRow(L10n.tr("Format amiibo"),
                              systemImage: "eraser",
                              tint: accentRed,
                              identifier: "amiibo-format",
                              destructive: true) {
                        errorMessage = nil
                        noticeMessage = nil
                        confirmation = .format
                    }
                }
            }
        }
    }

    /// Read-only runtime status for the loaded tag: what the runtime parsed from
    /// the dump (name/UID/write count) — the app does not decode the 540 bytes.
    private var infoCard: some View {
        card {
            infoRow(L10n.tr("Name"), value: status.name ?? "—", identifier: "amiibo-info-name")
            rowDivider
            infoRow(L10n.tr("UID"), value: status.uid ?? "—", identifier: "amiibo-info-uid")
            rowDivider
            infoRow(L10n.tr("Writes"),
                    value: status.writeCounter.map { String($0) } ?? "—",
                    identifier: "amiibo-info-writes")
        }
    }

    private var filesCard: some View {
        card {
            ForEach(files.indices, id: \.self) { index in
                if index > 0 { rowDivider }
                fileRow(files[index])
            }
        }
        .accessibilityIdentifier("amiibo-files")
    }

    private func fileRow(_ file: AmiiboFile) -> some View {
        Button {
            select(file)
        } label: {
            HStack(spacing: SettingsStyle.iconTitleSpacing) {
                iconTile("dot.radiowaves.left.and.right", tint: tintBlue)
                Text(file.name)
                    .font(.body)
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                if loadedName == file.name {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(tintGreen)
                }
            }
            .padding(.horizontal, rowHorizontalPadding)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("amiibo-file-" + file.name)
    }

    /// 0.6.5 user-supplied keys: loaded/none/error status, Import/Replace and
    /// Remove actions, and a note that key files stay local and are never logged
    /// or uploaded. Only rendered when the runtime supports keys (0.6.5+).
    private var keysCard: some View {
        card {
            HStack(spacing: SettingsStyle.iconTitleSpacing) {
                iconTile("key.fill", tint: tintGreen)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("Amiibo keys"))
                        .font(.body)
                        .foregroundStyle(primaryText)
                    Text(keysStatusText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(SettingsStyle.explanationLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, rowHorizontalPadding)
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("amiibo-keys-status")
            if let keysError = status.keysError, !keysError.isEmpty {
                rowDivider
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accentRed)
                        .accessibilityHidden(true)
                    Text(L10n.format("Amiibo keys error: %@", keysError))
                        .font(.footnote)
                        .foregroundStyle(accentRed)
                        .lineLimit(SettingsStyle.explanationLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, rowHorizontalPadding)
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("amiibo-keys-error")
            }
            if onImportKeys != nil {
                rowDivider
                actionRow(keysFileExists || status.keysLoaded ? L10n.tr("Replace keys") : L10n.tr("Import keys"),
                          systemImage: "square.and.arrow.down",
                          tint: tintBlue,
                          identifier: "amiibo-keys-import") {
                    errorMessage = nil
                    noticeMessage = nil
                    if loadedName != nil {
                        confirmation = .importKeys
                    } else {
                        picker = .keys
                    }
                }
            }
            if onRemoveKeys != nil, status.keysLoaded || keysFileExists {
                rowDivider
                actionRow(L10n.tr("Remove keys"),
                          systemImage: "trash",
                          tint: accentRed,
                          identifier: "amiibo-keys-remove",
                          destructive: true) {
                    errorMessage = nil
                    noticeMessage = nil
                    confirmation = .removeKeys
                }
            }
            rowDivider
            Text(L10n.tr("Keys are user-supplied and stored at Documents/Amiibo/Keys/key_retail.bin. They are never bundled, downloaded, logged or uploaded. With keys, an encrypted retail dump reads and writes in full (writes stay encrypted); without keys it stays read-only."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(SettingsStyle.explanationLineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, rowHorizontalPadding)
                .padding(.vertical, 9)
                .accessibilityIdentifier("amiibo-keys-note")
        }
    }

    private var keysStatusText: String {
        if status.keysLoaded {
            return L10n.format("Keys loaded (%@): encrypted retail dumps can be read and written; writes stay encrypted.", AmiiboKeysStore.managedFileName)
        }
        if keysFileExists {
            return L10n.tr("A key file is present in Documents/Amiibo/Keys but is not loaded.")
        }
        return L10n.tr("No keys loaded: encrypted retail dumps are read-only.")
    }

    private func infoRow(_ title: String, value: String, identifier: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(primaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, rowHorizontalPadding)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func noticeRow(icon: String, text: String, color: Color, identifier: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(text)
                .font(.footnote)
                .foregroundStyle(color)
                .lineLimit(SettingsStyle.explanationLineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, rowHorizontalPadding)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Actions

    private func refreshFiles() {
        files = AmiiboStore.availableFiles(documents: StorageInspector.documentsURL)
        keysFileExists = AmiiboKeysStore.managedKeyExists(documents: StorageInspector.documentsURL)
    }

    /// Imports the picked key file; the runtime validates and stages it before
    /// it becomes key_retail.bin (a bad file never replaces a good key file).
    private func importKeysPicked(_ url: URL) {
        guard let onImportKeys else { return }
        if let error = onImportKeys(url) {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = L10n.tr("Amiibo keys loaded.")
        }
        onRefresh()
        refreshFiles()
    }

    private func removeKeys() {
        guard let onRemoveKeys else { return }
        if let error = onRemoveKeys() {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = L10n.tr("Amiibo keys removed.")
        }
        onRefresh()
        refreshFiles()
    }

    /// Copies the picked file into Documents/Amiibo; the list row is what loads
    /// it, so this never applies the amiibo to the runtime.
    private func importPicked(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        if let error = onImport(url) {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = nil
        }
        onRefresh()
        refreshFiles()
    }

    private func select(_ file: AmiiboFile) {
        if let error = onSelect(file.url) {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = nil
        }
        onRefresh()
        refreshFiles()
    }

    private func removeLoaded() {
        if let error = onRemove() {
            errorMessage = error
            noticeMessage = nil
            return
        }
        errorMessage = nil
        noticeMessage = nil
        onRefresh()
        refreshFiles()
    }

    private func restoreBackup() {
        guard let loadedName, let onRestore else { return }
        if let error = onRestore() {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = L10n.format("Restored the backup of “%@”.", loadedName)
        }
        onRefresh()
        refreshFiles()
    }

    private func formatAmiibo() {
        guard let onFormat else { return }
        if let error = onFormat() {
            errorMessage = error
            noticeMessage = nil
        } else {
            errorMessage = nil
            noticeMessage = L10n.tr("Amiibo formatted.")
        }
        onRefresh()
        refreshFiles()
    }

    // MARK: - Card pieces

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(RoundedRectangle(cornerRadius: SettingsStyle.cardCornerRadius, style: .continuous)
                .fill(cardBackground))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(dividerColor)
            .frame(height: 0.5)
            .padding(.leading, rowHorizontalPadding + SettingsStyle.iconSize + SettingsStyle.iconTitleSpacing)
    }

    private func iconTile(_ systemImage: String, tint: Color) -> some View {
        RoundedRectangle(cornerRadius: SettingsStyle.iconCornerRadius, style: .continuous)
            .fill(tint)
            .frame(width: SettingsStyle.iconSize, height: SettingsStyle.iconSize)
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: SettingsStyle.iconFontSize, weight: .medium))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }

    private func actionRow(_ title: String,
                           systemImage: String,
                           tint: Color,
                           identifier: String,
                           destructive: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SettingsStyle.iconTitleSpacing) {
                iconTile(systemImage, tint: tint)
                Text(title)
                    .font(.body)
                    .foregroundStyle(destructive ? accentRed : primaryText)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(.horizontal, rowHorizontalPadding)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Files picker

/// A Files picker for the Amiibo Load button. The picker is the sheet content
/// (SwiftUI's fileImporter did not present from the game menu's overlay), and
/// both picking and cancelling report back so the sheet always closes.
private struct AmiiboDocumentPicker: UIViewControllerRepresentable {
    /// Content types the picker accepts: dumps use .bin, keys accept any file
    /// (the runtime validates the 160-byte key file format).
    let contentTypes: [UTType]
    let onPick: (URL) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: contentTypes,
            asCopy: true
        )
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController,
                                context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void
        private let onCancel: () -> Void

        init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                onPick(url)
            } else {
                onCancel()
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}