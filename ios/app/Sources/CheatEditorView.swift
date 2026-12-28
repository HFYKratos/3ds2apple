//
//  CheatEditorView.swift
//  3ds2apple
//
//  0.6.6 in-game cheat editor, modelled on Azahar's ConfigureCheats: Name,
//  Notes and Code fields with Save / Delete / Cancel, name and code required,
//  a note line equal to "citra_enabled" refused (it would become the enable
//  marker), invalid code lines warned about (kept and not run, like the
//  runtime) with a Save anyway confirmation, the runtime's 256 KiB / 128
//  cheats / 1024 lines limits enforced before saving, and a Save / Discard /
//  Cancel prompt when leaving with unsaved edits (Azahar CheckSaveCheat). The
//  file itself is Documents/Cheats/<TITLEID>.txt; the caller (InGameMenuView)
//  writes the whole document and reloads the runtime, so the list, file and
//  running game stay in step. Nothing is bundled or downloaded.
//  0.6.7: validation/write errors show in a pinned banner between the
//  navigation bar and the form (visible above the landscape keyboard), a new
//  error is also announced to VoiceOver, and the form dismisses the keyboard
//  interactively; a blocked Save still writes nothing and opens no alert.
//

import SwiftUI
import UIKit

/// One in-game editing session: the whole parsed file (`base`), the entry being
/// edited (nil = Add) and the initial draft (dirty tracking).
struct CheatEditorContext: Identifiable {
    let id = UUID()
    let base: CheatDocument
    let index: Int?
    let initial: CheatDraft
}

/// The cheat editor sheet. `onCommit` writes the resulting document (Add,
/// Edit, Delete or Import all go through it) and reloads the runtime; its
/// completion reports a user-facing error, if any.
struct CheatEditorView: View {
    let context: CheatEditorContext
    let onCommit: (CheatDocument, @escaping (String?) -> Void) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: CheatDraft
    @State private var errorMessage: String?
    @State private var showsBlockingMessage = false
    @State private var isSaving = false
    @State private var activeAlert: EditorAlert?
    @State private var isDirtyPromptPresented = false

    private enum EditorAlert: Identifiable {
        case delete
        case invalidLines

        var id: String {
            switch self {
            case .delete: return "delete"
            case .invalidLines: return "invalidLines"
            }
        }
    }

    init(context: CheatEditorContext,
         onCommit: @escaping (CheatDocument, @escaping (String?) -> Void) -> Void) {
        self.context = context
        self.onCommit = onCommit
        _draft = State(initialValue: context.initial)
    }

    private var isEditing: Bool { context.index != nil }
    private var isDirty: Bool { draft != context.initial }
    private var validation: CheatDraftValidation { context.base.validating(draft, at: context.index) }
    private var displayName: String {
        let name = CheatDocument.normalizedName(draft.name)
        return name.isEmpty ? L10n.tr("(unnamed)") : name
    }
    private var displayedErrorMessage: String? {
        if let errorMessage { return errorMessage }
        return showsBlockingMessage ? validation.blockingMessage : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 0.6.7: pinned error banner. The single `cheat-editor-error`
                // element lives between the navigation bar and the form so a
                // blocked Save stays visible while the landscape keyboard covers
                // the lower form (the Code field and the old inline error were
                // below the fold). The invalid-line warning stays under Code.
                if let message = displayedErrorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemGroupedBackground))
                        .accessibilityIdentifier("cheat-editor-error")
                }
                Form {
                    Section {
                        TextField(L10n.tr("Cheat name"), text: $draft.name)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("cheat-editor-name")
                    } header: {
                        Text("Name")
                    }

                    Section {
                        ZStack(alignment: .topLeading) {
                            if draft.notes.isEmpty {
                                Text(L10n.tr("Optional notes, one per line"))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $draft.notes)
                                .frame(minHeight: 80)
                                .accessibilityIdentifier("cheat-editor-notes")
                        }
                    } header: {
                        Text("Notes")
                    }

                    Section {
                        ZStack(alignment: .topLeading) {
                            if draft.code.isEmpty {
                                Text(L10n.tr("XXXXXXXX YYYYYYYY, one per line"))
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $draft.code)
                                .font(.system(.footnote, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .frame(minHeight: 180)
                                .accessibilityIdentifier("cheat-editor-code")
                        }
                        if let warning = validation.invalidLineWarning {
                            Text(warning)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("cheat-editor-warning")
                        }
                    } header: {
                        Text("Code")
                    } footer: {
                        Text(L10n.tr("The runtime runs lines of XXXXXXXX YYYYYYYY; other lines are kept but not run."))
                    }

                    if isEditing {
                        Section {
                            Button(role: .destructive) {
                                activeAlert = .delete
                            } label: {
                                Label(L10n.tr("Delete cheat"), systemImage: "trash")
                            }
                            .disabled(isSaving)
                            .accessibilityIdentifier("cheat-editor-delete")
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(isEditing ? L10n.tr("Edit cheat") : L10n.tr("New cheat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("Cancel")) {
                        cancelTapped()
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier("cheat-editor-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("Save")) {
                        saveTapped()
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier("cheat-editor-save")
                }
            }
            .interactiveDismissDisabled(isDirty || isSaving)
            .onChange(of: draft) { _ in
                if errorMessage != nil { errorMessage = nil }
            }
            // Dirty leave prompt (Azahar CheckSaveCheat): Save / Discard /
            // Cancel, default Cancel. The sheet is modal, so switching rows,
            // Add, Import, the Enable toggle and closing the menu are not
            // reachable while edits are pending; interactive dismissal is
            // disabled while dirty, so Cancel is the only way out and it asks
            // here. Save runs the same validation/confirmation as the Save
            // button and only leaves the editor on success.
            .confirmationDialog(
                L10n.format("Save changes to “%@”?", displayName),
                isPresented: $isDirtyPromptPresented,
                titleVisibility: .visible
            ) {
                Button(L10n.tr("Save")) { saveTapped() }
                Button(L10n.tr("Discard"), role: .destructive) { dismiss() }
                Button(L10n.tr("Cancel"), role: .cancel) {}
            } message: {
                Text(L10n.tr("Your changes to this cheat have not been saved."))
            }
            .alert(item: $activeAlert) { alert in
                switch alert {
                case .delete:
                    return Alert(
                        title: Text(L10n.format("Delete “%@”?", displayName)),
                        message: Text(L10n.tr("It is removed from this title's cheat file and the loaded cheat list, then the file is saved. This cannot be undone.")),
                        primaryButton: .destructive(Text(L10n.tr("Delete"))) { commitDelete() },
                        secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                    )
                case .invalidLines:
                    return Alert(
                        title: Text(L10n.tr("Save cheat?")),
                        message: Text(L10n.format("%ld line(s) are not valid and will not run. Save anyway?", validation.invalidLineCount)),
                        primaryButton: .default(Text(L10n.tr("Save anyway"))) { commitSave() },
                        secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                    )
                }
            }
        }
    }

    /// VoiceOver: announce a newly shown save/delete error once.
    private func announce(_ message: String) {
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func cancelTapped() {
        if isDirty {
            isDirtyPromptPresented = true
        } else {
            dismiss()
        }
    }

    private func saveTapped() {
        errorMessage = nil
        showsBlockingMessage = true
        let check = validation
        guard check.canSave else {
            if let message = check.blockingMessage {
                announce(message)
            }
            return
        }
        if check.needsInvalidLineConfirmation {
            activeAlert = .invalidLines
        } else {
            commitSave()
        }
    }

    private func commitSave() {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        let document = context.base.applying(draft, at: context.index)
        onCommit(document) { error in
            isSaving = false
            if let error {
                errorMessage = error
                announce(error)
            } else {
                dismiss()
            }
        }
    }

    private func commitDelete() {
        guard !isSaving, let index = context.index else { return }
        isSaving = true
        errorMessage = nil
        let document = context.base.removingEntry(at: index)
        onCommit(document) { error in
            isSaving = false
            if let error {
                errorMessage = error
                announce(error)
            } else {
                dismiss()
            }
        }
    }
}
