//
//  CheatEditorView.swift
//  3ds2apple
//
//  0.6.6 in-game cheat editor, modelled on Azahar's ConfigureCheats: Name,
//  Notes and Code fields with Save / Delete / Cancel, name and code required,
//  invalid code lines warned about (kept and not run, like the runtime) with a
//  confirmation on save, the runtime's 256 KiB / 128 cheats / 1024 lines limits
//  enforced before saving, and a Discard changes? prompt when leaving with
//  unsaved edits. The file itself is Documents/Cheats/<TITLEID>.txt; the caller
//  (InGameMenuView) writes the whole document and reloads the runtime, so the
//  list, file and running game stay in step. Nothing is bundled or downloaded.
//

import SwiftUI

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

    private enum EditorAlert: Identifiable {
        case discard
        case delete
        case invalidLines

        var id: String {
            switch self {
            case .discard: return "discard"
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
    private var displayedErrorMessage: String? {
        if let errorMessage { return errorMessage }
        return showsBlockingMessage ? validation.blockingMessage : nil
    }

    var body: some View {
        NavigationStack {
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
                    if let message = displayedErrorMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("cheat-editor-error")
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
                        .accessibilityIdentifier("cheat-editor-delete")
                    }
                }
            }
            .navigationTitle(isEditing ? L10n.tr("Edit cheat") : L10n.tr("Add cheat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("Cancel")) {
                        if isDirty {
                            activeAlert = .discard
                        } else {
                            dismiss()
                        }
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
            .alert(item: $activeAlert) { alert in
                switch alert {
                case .discard:
                    return Alert(
                        title: Text(L10n.tr("Discard changes?")),
                        message: Text(L10n.tr("Your changes to this cheat have not been saved.")),
                        primaryButton: .destructive(Text(L10n.tr("Discard"))) { dismiss() },
                        secondaryButton: .cancel(Text(L10n.tr("Keep editing")))
                    )
                case .delete:
                    return Alert(
                        title: Text(L10n.tr("Delete this cheat?")),
                        message: Text(L10n.tr("It is removed from this title's cheat file and the loaded cheat list, then the file is saved. This cannot be undone.")),
                        primaryButton: .destructive(Text(L10n.tr("Delete"))) { commitDelete() },
                        secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                    )
                case .invalidLines:
                    return Alert(
                        title: Text(L10n.tr("Save cheat?")),
                        message: Text(L10n.format("%ld code line(s) are not valid and will not run. Save anyway?", validation.invalidLineCount)),
                        primaryButton: .default(Text(L10n.tr("Save anyway"))) { commitSave() },
                        secondaryButton: .cancel(Text(L10n.tr("Cancel")))
                    )
                }
            }
        }
    }

    private func saveTapped() {
        errorMessage = nil
        showsBlockingMessage = true
        let check = validation
        guard check.canSave else { return }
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
            } else {
                dismiss()
            }
        }
    }
}
