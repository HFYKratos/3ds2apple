//
//  GameView.swift
//  3ds2apple
//
//  The running game: the two 3DS screens on the CAMetalLayer (or the CGImage
//  readback fallback), the on-screen controls and the in-game overlay menu.
//
//  Layout: the picture fills the whole game view (safe-area
//  aware, plain black around it) with no title bar, no rounded card and no
//  reserved control pad. The on-screen controls float over the picture as a
//  full-screen overlay from the user's layout profile. Adds the pause
//  menu's virtual-control options (per-row visibility and size) and the in-game
//  edit mode: the menu closes, the game stays paused, the HUD is hidden and the
//  controls are dragged directly over the frozen picture until the centered Done
//  pill saves the current direction and resumes the game. The FPS counter and the
//  pause/menu button are translucent floating controls: FPS in the top-trailing
//  safe-area corner in both orientations, pause next to it in portrait and
//  bottom-centre in landscape.
//
//  The screen arrangement comes from the split Settings choices: the landscape
//  preset (large / single / side / hybrid / original / custom) and the separate
//  portrait preset (default / original / custom). Every preset is a presenter
//  arrangement (includes LargeTopRight / Hybrid / TopFullWidth, ABI 5-7); only
//  the custom-layout rectangles are drawn by the app's readback path, which needs
//  the session to skip the presenter for the next load. The no-presenter
//  emergency fallback mirrors every arrangement in SwiftUI (hybrid draws the
//  upper screen twice).
//
//  Opening the in-game menu pauses emulation; the runtime and the last frame stay
//  until resume. When a title starts the 3DS software keyboard, the session stops
//  its frame loop and publishes the request; this view shows the keyboard overlay
//  on top of everything. Answering it resumes the game.
//
//  Debug launch hooks (`-previewGameView`, `-previewScreenLayout <layout>`,
//  `-previewLandscape`, see DebugLaunch.swift) render the same view without a
//  ROM: two synthetic test images (GameViewPreview.swift) go through the real
//  layout geometry, and the normal game path is untouched.
//

import Combine
import CoreGraphics
import Foundation
import SwiftUI
import UIKit

struct GameView: View {
    @ObservedObject var model: ROMSession
    @ObservedObject var settings: AppSettings

    @Environment(\.displayScale) private var displayScale
    /// Scene phase for the multi-tasking privacy cover: while the app is not
    /// active (app switcher, lock screen, Control Center) the game is covered so
    /// its picture never appears in a system snapshot.
    @Environment(\.scenePhase) private var scenePhase

    @State private var isMenuPresented = false
    /// In-game control editing: the pause menu closes, the runtime stays
    /// paused and the on-screen controls are dragged over the frozen picture.
    @State private var isEditingControls = false
    @State private var controlDraft: ControlLayoutProfile?
    /// The direction whose profile is being edited (fixed when edit mode opens).
    @State private var editingOrientation: ControlLayoutOrientation = .portrait
    @State private var sheet: GameSheet?
    /// Navigation path for the Settings sheet, so a 3ds2apple://settings/skin
    /// deep link can push the Skin management category while a game runs.
    @State private var settingsPath = NavigationPath()

    @State private var isConfirmationPresented = false
    @State private var confirmationKind: ConfirmationKind = .reset

    /// App buttons: FF is a toggle (2x / the menu's normal speed)
    /// and the toast reports quick save/load results.
    @State private var fastForwardToggled = false
    @State private var quickSaveToast: String?
    /// The point size `screenStage` currently reports: the safe-area content
    /// box.
    @State private var screenStageSize: CGSize = .zero

    private let topScreen = ZakuroScreen(which: 0)
    private let bottomScreen = ZakuroScreen(which: 1)

    /// ROM-free preview launch (`-previewGameView`); never set in normal use.
    private let isPreviewingGame = DebugLaunch.previewGameView
    /// `-previewLandscape` forces the landscape arrangement for screenshots.
    private let forcedLandscape = DebugLaunch.previewLandscape

    private enum ConfirmationKind {
        case reset
        case exit
    }

    /// One sheet slot for the pages the game view can present.
    private enum GameSheet: Identifiable {
        case quickDisplaySettings
        case settings
        case saveManager

        var id: String {
            switch self {
            case .quickDisplaySettings: return "quick-display"
            case .settings: return "settings"
            case .saveManager: return "save-manager"
            }
        }
    }

    private var isLoaded: Bool {
        if case .loaded = model.phase { return true }
        return false
    }

    private var romName: String { model.currentGame?.title ?? L10n.tr("Game") }

    var body: some View {
        GeometryReader { geometry in
            let isLandscape = forcedLandscape || geometry.size.width > geometry.size.height
            ZStack {
                gameBackground

                gameContent(isLandscape: isLandscape)

                if isMenuPresented {
                    InGameMenuView(
                        romName: romName,
                        titleID: model.currentGame?.titleID,
                        game: model.currentGame,
                        dlcReport: model.dlcLoadReport,
                        dlcWarning: model.dlcLaunchWarning,
                        onImportAmiibo: { model.importAmiibo($0) },
                        onSelectAmiibo: { model.loadAmiiboFile($0) },
                        onRemoveAmiibo: { model.removeAmiibo() },
                        onRestoreAmiiboBackup: { model.restoreAmiiboBackup() },
                        onFormatAmiibo: { model.formatAmiibo() },
                        onAmiiboAppear: { model.onAmiiboPageAppear() },
                        onImportAmiiboKeys: { model.importAmiiboKeys($0) },
                        onRemoveAmiiboKeys: { model.removeAmiiboKeys() },
                        amiiboFileName: model.amiiboFileName,
                        amiiboReadOnly: model.amiiboReadOnly,
                        amiiboBackupAvailable: model.amiiboBackupAvailable,
                        amiiboStatus: model.amiiboRuntimeStatus,
                        orientation: isLandscape ? .landscape : .portrait,
                        settings: settings,
                        saveStates: model.saveStates,
                        onResume: resumeGame,
                        onEditControls: { beginControlEditing(isLandscape: isLandscape) },
                        onReset: { requestConfirmation(.reset) },
                        onSettings: { sheet = .settings },
                        onExit: { requestConfirmation(.exit) },
                        onLoadStateCompleted: resumeAfterStateLoad
                    )
                    // One container animation only: the whole menu slides up from
                    // the bottom edge and fades in (the in-game menu itself keeps
                    // no transition, so nothing animates twice and stutters).
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(1)
                }

                // The 3DS software keyboard: the title waits on the applet and
                // the session has stopped the frame loop, so this overlay is the
                // only interactive surface. It covers the on-screen controls and
                // the pause button on purpose.
                if let request = model.keyboardRequest {
                    KeyboardOverlayView(request: request) { text, button in
                        model.answerKeyboard(text: text, button: button)
                    }
                    .zIndex(10)
                }

                // Multi-tasking privacy: the app switcher's snapshot and the
                // lock screen must not show the game. The opaque cover sits
                // above the menu and the keyboard overlay and disappears when
                // the scene is active again.
                if scenePhase != .active {
                    privacyCover
                        .zIndex(20)
                }
            }
            .onAppear {
                model.onHotkey = { action in
                    handleHotkey(action)
                }
                // The mapping store's non-HotkeyAction hotkeys.
                model.onMappingHotkey = { target, pressed in
                    handleMappingHotkey(target, pressed: pressed)
                }
                syncPresentedLayout(isLandscape)
                // Entering the game applies the same skin rule as selecting a
                // skin in-game: auto-hide the app's controls when a skin owns
                // the look (covers a skin chosen in Settings while no GameView
                // was mounted), restore them when the automatic flag is set and
                // the skin is gone (Built-in chosen while unmounted / removed
                // before launch), and leave a manual off state alone. Rotation
                // applies the same rule for the direction on screen (see
                // skinControlsDirectionDidChange).
                skinControlsModeDidChange(isLandscape: isLandscape)
                // Headless screenshot hooks; inert in normal launches.
                if DebugLaunch.previewPauseMenu {
                    isMenuPresented = true
                }
                if DebugLaunch.previewControlEdit {
                    beginControlEditing(isLandscape: isLandscape)
                }
                UIDevice.current.beginGeneratingDeviceOrientationNotifications()
                syncMotionSuppression()
            }
            .onChange(of: isLandscape) { newValue in
                syncPresentedLayout(newValue)
                skinControlsDirectionDidChange(isLandscape: newValue)
            }
            // 0.6.7 (M-3A-STATE, diag #2): pass each new value explicitly.
            // Reading the environment `scenePhase` inside `.onChange(of:
            // scenePhase)` can still return the previous phase; after
            // Home→foreground / Control Centre that left `motionSuppressed`
            // stuck true and the source `waiting` until the next menu toggle.
            // (Motion suppression does not depend on `isLandscape`, so the
            // rotation handler no longer writes it.)
            .onChange(of: isMenuPresented) { newValue in
                syncMotionSuppression(menuPresented: newValue)
            }
            .onChange(of: isEditingControls) { newValue in
                syncMotionSuppression(editingControls: newValue)
            }
            .onChange(of: scenePhase) { newPhase in
                syncMotionSuppression(phase: newPhase)
            }
            .onChange(of: isConfirmationPresented) { newValue in
                syncMotionSuppression(confirmationPresented: newValue)
            }
            .onChange(of: sheet?.id) { newID in
                syncMotionSuppression(sheetPresented: newID != nil)
            }
            .onChange(of: isLoaded) { newValue in
                syncMotionSuppression(loaded: newValue)
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIDevice.orientationDidChangeNotification
            )) { _ in
                // The interface can finish rotating a moment after the device
                // does. Resync once with the direction the interface is really
                // in; the captured direction of the last layout pass may belong
                // to the old orientation (swapped-layout report).
                DispatchQueue.main.async {
                    syncPresentedLayout(currentLayoutIsLandscape)
                }
            }
            .onChange(of: model.currentGame?.titleID) { _ in
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.landscapeScreenLayout) { _ in
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.portraitScreenLayout) { _ in
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.skinPortraitIdentifier) { _ in
                syncPresentedLayout(isLandscape)
                skinControlsModeDidChange(isLandscape: isLandscape)
            }
            .onChange(of: settings.skinLandscapeIdentifier) { _ in
                syncPresentedLayout(isLandscape)
                skinControlsModeDidChange(isLandscape: isLandscape)
            }
            .onChange(of: settings.showTouchControls) { shown in
                // The user turned the app's controls on manually: clear the
                // persisted auto-hidden-for-skin flag so a later skin change or
                // Built-in selection does not treat this as automatic. A manual
                // off leaves the flag alone (an auto-hidden state stays restorable).
                let current = ControlsAutoHideState(
                    autoHidden: settings.controlsAutoHiddenForSkin,
                    showControls: settings.showTouchControls
                )
                let next = ControlsAutoHidePolicy.afterManualShowToggle(current, showControls: shown)
                if next != current {
                    settings.controlsAutoHiddenForSkin = next.autoHidden
                    settings.persist()
                }
            }
            .onChange(of: settings.customScreenLayout) { _ in
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.smallScreenPosition) { _ in
                // The Large screen layout places its small screen
                // through the custom viewport path, so a place change is a
                // presentation change.
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.largeScreenProportion) { _ in
                // The Large screen proportion changes
                // the arrangement through the same custom viewport path.
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.swapScreens) { _ in
                // Swap screens changes the Azahar geometry of Large, Side,
                // Original and Portrait layouts (not only the screen identities),
                // so the presenter/readback placement must be re-applied.
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.perGameOverrides) { _ in
                // A per-game swap/rotation override changes the effective layout
                // geometry as well; GameView owns the presented placement.
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.hybridSidebarSwap) { _ in
                // Hybrid sidebar top/bottom swap. The presenter
                // flag and the readback/preview slots both follow it.
                syncPresentedLayout(isLandscape)
            }
            .onChange(of: settings.playbackSpeed) { _ in
                // The menu's default speed overrides an active Turbo toggle.
                fastForwardToggled = false
                model.setTurboUnlimited(false)
                model.setPlaybackSpeed(settings.playbackSpeedValue)
            }
            .onChange(of: settings.turboSpeed) { _ in
                if fastForwardToggled {
                    if settings.turboLimit {
                        model.setTurboUnlimited(false)
                        model.setPlaybackSpeed(settings.turboSpeedValue)
                    } else {
                        model.setTurboUnlimited(true)
                    }
                }
            }
            .onChange(of: settings.turboLimit) { enabled in
                guard fastForwardToggled else { return }
                if enabled {
                    model.setTurboUnlimited(false)
                    model.setPlaybackSpeed(settings.turboSpeedValue)
                } else {
                    model.setTurboUnlimited(true)
                }
            }
            .onChange(of: settings.runSpeedLimit) { enabled in
                if !enabled {
                    fastForwardToggled = false
                    model.setTurboUnlimited(false)
                }
                model.setRunSpeedLimitEnabled(enabled)
            }
            .onChange(of: model.phase) { phase in
                switch phase {
                case .idle, .failed, .finished: fastForwardToggled = false
                default: break
                }
            }
            .onDisappear {
                model.onHotkey = nil
                model.onMappingHotkey = nil
                if isEditingControls {
                    AppOrientation.endOverride()
                }
                UIDevice.current.endGeneratingDeviceOrientationNotifications()
                // Leaving the game view always stops the tilt source; the next
                // game's onAppear re-syncs the suppression from its live state.
                model.setMotionSuppressed(true)
            }
        }
        .sheet(item: $sheet) { presentedSheet in
            switch presentedSheet {
            case .quickDisplaySettings:
                QuickDisplaySettingsView(settings: settings)
            case .settings:
                NavigationStack(path: $settingsPath) {
                    SettingsView(settings: settings, model: model)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { sheet = nil }
                            }
                        }
                }
            case .saveManager:
                NavigationStack {
                    SaveManagerView(
                        model: model,
                        saveStates: model.saveStates,
                        onLoadStateCompleted: resumeAfterStateLoad
                    )
                }
            }
        }
        .alert(confirmationTitle, isPresented: $isConfirmationPresented) {
            Button(confirmationButtonTitle, role: .destructive) {
                performConfirmedAction()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
        // The game owns the whole screen: hide the clock, battery and signal
        // (the skin's SAVE/LOAD chips sit next to the notch at the very top).
        .statusBarHidden(true)
        .onAppear {
            openPendingSkinManagement()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openSkinManagement)) { _ in
            openPendingSkinManagement()
        }
    }

    /// Opens Settings -> Skin management for a 3ds2apple://settings/skin deep
    /// link received while a game is running (the request is consumed once and
    /// the category is pushed after the Settings navigation destination exists).
    private func openPendingSkinManagement() {
        guard SkinManagementRouter.shared.consume() else { return }
        settingsPath = NavigationPath()
        sheet = .settings
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            settingsPath.append(SettingsCategory.skin)
        }
    }

    // MARK: - Full-bleed layout

    /// The picture and the floating controls over it. Both orientations are the
    /// same ZStack: the screens fill the stage and everything else floats.
    private func gameContent(isLandscape: Bool) -> some View {
        GeometryReader { fullGeometry in
            let fullSize = fullGeometry.size
            let orientation = presentationOrientation(isLandscape)
            let content = contentStage(for: orientation, fullSize: fullSize)
            let skinArtwork = isSkinArtworkActive(isLandscape)
            // Whole skin full-window: the skin background, item art, hit
            // frames, outputFrames/holes, screens, touch mapping, app controls,
            // Settings gear, HUD and the edit canvas all share this one stage.
            // Stock keeps the safe-area content box; the black window background
            // stays edge-to-edge in both modes.
            let stage = content.stageRect(skinArtworkActive: skinArtwork)
            let stageW = max(stage.width, 1)
            let stageH = max(stage.height, 1)
            let skinLayout = skinArtwork ? activeSkinArtworkLayout(isLandscape) : nil
            let skinDirectory = skinArtwork ? activeSkinInstalledSkin(isLandscape)?.skinDirectoryURL : nil
            let editGeometry = ControlEditGeometry(container: stage, content: content)
            // 0.6.6 motion-pad accessibility: the "screens" identifier lives only on
            // the game-content container below; the touch tilt pad is a sibling of
            // that container (after its closing brace), so the pad's own
            // accessibilityIdentifier("motion-pad") is not overridden by the
            // ancestor identifier. (0.6.5 and the first 0.6.6 build exposed
            // name="screens" on the pad node because the identifier sat on the
            // whole root ZStack.)
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    // The picture, the whole skin (background art, item art, hit
                    // frames, outputFrames/holes and screens) and the app controls all
                    // use the same stage: the whole window while a skin owns the look
                    // (so the skin fills the screen including the notch / Dynamic
                    // Island / home indicator areas), the safe-area content box for
                    // stock. Background holes, screen viewports and item frames come
                    // from one SkinLayout built on this stage, so they cannot drift
                    // (no doubled image / misalignment).
                    screenStage(isLandscape: isLandscape)
                        .frame(width: stageW, height: stageH)
                        .position(x: stage.midX, y: stage.midY)
                        .disabled(!isGameInputEnabled)

                    if skinArtwork, let layout = skinLayout, let directory = skinDirectory {
                        skinBackgroundLayer(layout: layout,
                                            packageDirectory: directory,
                                            holes: SkinBackgroundComposition.holes(for: layout))
                            .frame(width: stageW, height: stageH)
                            .position(x: stage.midX, y: stage.midY)
                    }

                    // Stock-mode Quick save/load: app-only buttons anchored in the
                    // safe-area margin outside the picture, drawn in the outer
                    // full-window layer below the app controls (the stage-local Group
                    // below is the content box, so the stock layer stays here). Skin
                    // mode draws the same layer inside the stage group, above the skin
                    // item artwork/hit frames and below the app controls.
                    if !isEditingControls,
                       isLoaded || isRuntimeStarting || isPreviewingGame,
                       !skinArtwork, showsTouchControls {
                        marginQuickControls(isLandscape: isLandscape, content: content)
                            .frame(width: max(fullSize.width, 1), height: max(fullSize.height, 1))
                            .position(x: fullSize.width / 2, y: fullSize.height / 2)
                            .disabled(!isGameInputEnabled)
                    }

                    if isEditingControls, let controlDraft {
                        // The editor canvas is the whole game window; ControlEditGeometry
                        // maps each control's real runtime container / margin anchor
                        // position into this canvas, so preview == Done == re-entry.
                        InGameControlEditOverlay(
                            profile: controlDraft,
                            geometry: editGeometry,
                            isVisible: {
                                settings.isControlVisible($0, orientation: editingOrientation)
                            },
                            sizeScale: { settings.controlSizeScale(for: $0) },
                            opacityScale: settings.controlsBackgroundOpacity,
                            haptics: settings.haptics,
                            onMove: { element, point in moveControl(element, to: point) },
                            onDone: { finishControlEditing() },
                            onReset: { resetControlsFromEditor() },
                            onCancel: { cancelControlEditing() }
                        )
                        .frame(width: max(fullSize.width, 1), height: max(fullSize.height, 1))
                        .position(x: fullSize.width / 2, y: fullSize.height / 2)
                    } else if isLoaded || isRuntimeStarting || isPreviewingGame {
                        Group {
                            if skinArtwork, let layout = skinLayout, let directory = skinDirectory {
                                // The skin owns the whole look. Its item layer draws
                                // every item with artwork; an item WITHOUT artwork
                                // draws nothing (the background art owns its look) and
                                // its hit area still works.
                                skinControllerOverlay(layout: layout,
                                                      packageDirectory: directory,
                                                      orientation: orientation)
                                    .disabled(!isGameInputEnabled)
                                // Quick save/load are app-only. In skin mode the
                                // full-window margin layer is drawn above the skin's
                                // item artwork/hit frames (app-only buttons must stay
                                // readable and tappable) and below the app controls/HUD.
                                // The whole-window stage makes the fullSize layer align
                                // with the window (stock mode keeps its margin layer in
                                // the outer ZStack above, below the app controls). It is
                                // hidden while the control editor draws them at the same
                                // runtime anchors (the edit branch replaces this group).
                                if skinArtwork {
                                    marginQuickControls(isLandscape: isLandscape, content: content)
                                        .frame(width: max(fullSize.width, 1), height: max(fullSize.height, 1))
                                        .position(x: fullSize.width / 2, y: fullSize.height / 2)
                                        .disabled(!isGameInputEnabled)
                                }
                                if settings.showTouchControls {
                                    controlsOverlay(isLandscape: isLandscape,
                                                    skippedElements: [],
                                                    profile: skinVectorControlsProfile(isLandscape: isLandscape))
                                        .disabled(!isGameInputEnabled)
                                } else {
                                    // A skin auto-hides the app's controls, but the
                                    // Settings button must stay reachable exactly like
                                    // stock (Settings-only overlay at its HOME-slot place
                                    // in the same full-window container). This overlay
                                    // is above the skin layer, so the skin's hit frames
                                    // cannot swallow the gear.
                                    controlsOverlay(isLandscape: isLandscape)
                                        .disabled(!isGameInputEnabled)
                                }
                            } else {
                                controlsOverlay(isLandscape: isLandscape)
                                    .disabled(!isGameInputEnabled)
                            }
                        }
                        .frame(width: stageW, height: stageH)
                        .position(x: stage.midX, y: stage.midY)
                    }

                    // The pause/FPS HUD is hidden while the controls are edited.
                    if !isEditingControls {
                        floatingHUD(isLandscape: isLandscape)
                            .frame(width: stageW, height: stageH)
                            .position(x: stage.midX, y: stage.midY)
                    }

                    // Quick-save confirmation toast (never intercepts input).
                    if let quickSaveToast, !isEditingControls {
                        Text(quickSaveToast)
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.black.opacity(0.62)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, 76)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("quick-save-toast")
                            .frame(width: stageW, height: stageH)
                            .position(x: stage.midX, y: stage.midY)
                    }
                }
                .frame(width: max(fullSize.width, 1), height: max(fullSize.height, 1),
                       alignment: .topLeading)
                .accessibilityIdentifier("screens")

                // 0.6.5 app-only touch tilt pad: 96 pt circle at the top centre
                // of the full window (portrait y = safeTop + 64, landscape y =
                // safeTop + 56). 0.6.6: it is a sibling of the "screens"
                // accessibility container (not a descendant), so its own
                // identifier ("motion-pad") is not overridden by that ancestor.
                // It sits above the skin/controls and below the in-game menu,
                // keyboard and privacy cover (which live in the outer ZStack);
                // touches outside the circle pass through. It is not part of
                // ControlLayout or the control editor (Edit a11y stays 16) and
                // is hidden while editing.
                if showsMotionPad {
                    let safeTop = GameViewDeviceMetrics.current().insets(for: orientation).top
                    MotionTiltPadView(
                        onChanged: { dx, dy in model.setMotionPadTilt(dx: dx, dy: dy) },
                        onReleased: { model.releaseMotionPadTilt() }
                    )
                    .position(x: fullSize.width / 2,
                              y: safeTop + (isLandscape ? 56 : 64))
                    .zIndex(6)
                }

            }
            .frame(width: max(fullSize.width, 1), height: max(fullSize.height, 1),
                   alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    /// Full-window layer for the app-only Quick save/load buttons anchored in
    /// the safe-area margin. The anchors resolve against the safe-area content
    /// box in both modes, so they stay clear of the sensor and the picture even
    /// while a skin fills the whole window. Only placements with a `marginAnchor`
    /// are drawn here (custom profiles without anchors keep the Quick buttons in
    /// the runtime container via VirtualControlsView).
    private func marginQuickControls(isLandscape: Bool,
                                     content: GameViewContentStage) -> some View {
        let orientation = presentationOrientation(isLandscape)
        let skinArtwork = isSkinArtworkActive(isLandscape)
        return MarginQuickControlsView(
            profile: settings.controlLayout(for: orientation),
            content: content,
            isActive: skinArtwork ? true : showsTouchControls,
            opacityScale: settings.controlsBackgroundOpacity,
            highContrast: settings.effectiveControlAppearance(titleID: presentationTitleID) == .highContrast,
            haptics: settings.haptics,
            isVisible: { settings.isControlVisible($0, orientation: orientation) },
            sizeScale: { settings.controlSizeScale(for: $0) },
            onQuickSave: { performQuickSave() },
            onQuickLoad: { performQuickLoad() }
        )
    }

    /// The safe-area content box for this direction, using the live window's
    /// notch/Dynamic-Island/home-bar insets and the full game-view geometry.
    private func contentStage(for orientation: ControlLayoutOrientation,
                              fullSize: CGSize) -> GameViewContentStage {
        let insets = GameViewDeviceMetrics.current().insets(for: orientation)
        return GameViewContentStage(fullSize: fullSize,
                                    top: insets.top,
                                    leading: insets.leading,
                                    bottom: insets.bottom,
                                    trailing: insets.trailing)
    }

    // MARK: - Controller skin artwork (P1-B)

    /// The resolved skin layout for the current direction and stage: while a
    /// skin owns the look, `presentationStage` is the whole game window, so
    /// background art, screen placement, holes, item artwork, hit frames and
    /// app controls all share the full-window layout (whole-skin
    /// full-screen). One layout means background holes and screens cannot drift.
    private func activeSkinArtworkLayout(_ isLandscape: Bool) -> SkinLayout? {
        let orientation = presentationOrientation(isLandscape)
        guard let identifier = settings.storedSkinIdentifier(for: orientation) else { return nil }
        let stage = presentationStage(isLandscape)
        guard stage.width >= 1, stage.height >= 1 else { return nil }
        return ControllerSkins.shared.artworkLayout(identifier: identifier,
                                                    orientation: orientation,
                                                    stage: stage)
    }

    private func activeSkinInstalledSkin(_ isLandscape: Bool) -> SkinInstalledSkin? {
        let orientation = presentationOrientation(isLandscape)
        guard let identifier = settings.storedSkinIdentifier(for: orientation) else { return nil }
        return ControllerSkins.shared.installedSkin(identifier: identifier)
    }

    /// The app's default controls while a skin owns the look: the shipped
    /// defaults centred as one cluster (the skin art already occupies the
    /// skin-declared positions), or the user's custom profile once they have
    /// edited it (the editor saves controlLayoutMode = .custom).
    private func skinVectorControlsProfile(isLandscape: Bool) -> ControlLayoutProfile {
        let orientation: ControlLayoutOrientation = isLandscape ? .landscape : .portrait
        if settings.controlLayoutMode == .custom {
            return settings.storedControlLayout(for: orientation)
        }
        return ControlLayoutProfile.centeredDefault(for: orientation)
    }

    /// Applies a ControlsAutoHidePolicy result to the persisted settings only
    /// when it actually changed something.
    private func applyControlsAutoHide(_ next: ControlsAutoHideState,
                                       from current: ControlsAutoHideState) {
        guard next != current else { return }
        settings.controlsAutoHiddenForSkin = next.autoHidden
        settings.showTouchControls = next.showControls
        settings.persist()
    }

    /// The device rotated or the interface direction changed: the direction now
    /// on screen either has a skin or uses the app's own controls. Entering a
    /// skin direction auto-hides the app's vector controls and remembers the
    /// automatic flag (so rotating back to Built-in restores them); leaving it
    /// restores auto-hidden controls. Manual off/on semantics are unchanged.
    /// Without this, rotating from portrait Built-in into a landscape-only skin
    /// left the app's buttons on top of the skin's own artwork.
    private func skinControlsDirectionDidChange(isLandscape: Bool) {
        let current = ControlsAutoHideState(
            autoHidden: settings.controlsAutoHiddenForSkin,
            showControls: settings.showTouchControls
        )
        let next = ControlsAutoHidePolicy.afterDirectionChange(
            current, skinArtworkActive: isSkinArtworkActive(isLandscape)
        )
        applyControlsAutoHide(next, from: current)
        logSkinRendererDiagnostics(isLandscape: isLandscape)
    }

    /// One syslog line per direction change that explains whether the skin
    /// renderer is active and why not: selected skin, usable report, screens and
    /// stage. QA uses it when a skin does not draw on the device.
    private func logSkinRendererDiagnostics(isLandscape: Bool) {
        let orientation: ControlLayoutOrientation = isLandscape ? .landscape : .portrait
        let stored = settings.storedSkinIdentifier(for: orientation)
        guard stored != nil else { return }
        let stage = presentationStage(isLandscape)
        let selected = stored.flatMap {
            ControllerSkins.shared.selectedSkin(identifier: $0, orientation: orientation)
        }
        let layout = stored.flatMap {
            ControllerSkins.shared.artworkLayout(identifier: $0,
                                                 orientation: orientation,
                                                 stage: stage)
        }
        let errors = selected?.report.errors.map(\.code.rawValue).joined(separator: ",") ?? "-"
        let warnings = selected?.report.warnings.map(\.code.rawValue).joined(separator: ",") ?? "-"
        let variant = selected.map { selectedSkin -> String in
            selectedSkin.selection.device.rawValue + "/" + selectedSkin.selection.variant.rawValue
        } ?? "-"
        AppLog.log(
            "[3ds2apple] skin renderer: direction=%@ stored=%@ selected=%@ variant=%@ reportErrors=%@ reportWarnings=%@ stage=%.0fx%.0f layout=%@ screens=%ld translucent=%@ background=%@ active=%@",
            orientation.rawValue,
            stored ?? "none",
            selected == nil ? "nil" : "ok",
            variant,
            errors,
            warnings,
            Double(stage.width), Double(stage.height),
            layout == nil ? "nil" : "ok",
            layout?.screens == nil ? 0 : 2,
            layout?.translucent == true ? "yes" : "no",
            layout?.backgroundAssetName ?? "-",
            isSkinArtworkActive(isLandscape) ? "yes" : "no"
        )
    }

    /// A skin was selected/deselected or its artwork changed: hide the app's
    /// controls when skin artwork becomes active, and restore them when it goes
    /// away if they were only hidden automatically (persisted flag). The decision
    /// logic is the pure ControlsAutoHidePolicy; rotation uses the same rule
    /// through skinControlsDirectionDidChange.
    private func skinControlsModeDidChange(isLandscape: Bool) {
        let current = ControlsAutoHideState(
            autoHidden: settings.controlsAutoHiddenForSkin,
            showControls: settings.showTouchControls
        )
        let next = ControlsAutoHidePolicy.afterSkinArtworkChange(
            current, skinArtworkActive: isSkinArtworkActive(isLandscape)
        )
        applyControlsAutoHide(next, from: current)
        logSkinRendererDiagnostics(isLandscape: isLandscape)
    }

    /// The skin background layer: above the opaque picture stage for both normal
    /// (holes punched) and translucent overlay skins. It shares the stage's skin
    /// layout (whole window while a skin owns the look), holes and opacity with
    /// the item artwork layer, so background art and foreground never drift.
    @ViewBuilder
    private func skinBackgroundLayer(layout: SkinLayout,
                                     packageDirectory: URL,
                                     holes: [CGRect]) -> some View {
        if let assetName = layout.backgroundAssetName {
            // Stage background artwork; the caller frames this at the same stage
            // rect as the item layer. Holes come from this layout in the same
            // coordinates, so background art, holes and foreground align.
            SkinBackgroundLayerView(layout: layout,
                                    assetName: assetName,
                                    packageDirectory: packageDirectory,
                                    opacityScale: settings.controlsBackgroundOpacity,
                                    holes: holes)
                .accessibilityIdentifier("skin-background-layer")
        }
    }

    /// The skin's item artwork plus its own interactive controls on the
    /// safe-area content stage. The artwork itself is never hit-tested; only the
    /// skin's item frames are, so a control drawn over the picture does not
    /// swallow the touchscreen.
    private func skinControllerOverlay(layout: SkinLayout,
                                       packageDirectory: URL,
                                       orientation: ControlLayoutOrientation) -> some View {
        SkinControllerOverlay(
            layout: layout,
            packageDirectory: packageDirectory,
            opacityScale: settings.controlsBackgroundOpacity,
            isItemVisible: { item in
                switch item.kind {
                case .touch, .passive:
                    return true
                case .button(let key), .analog(let key):
                    guard let element = key.controlElement else { return true }
                    // The app owns Quick save/load whenever an anchored Quick
                    // sits at its safe-area margin anchor (the full-window
                    // MarginQuickControlsView owns it in skin mode) or while Show
                    // virtual controls is on (the app draws unanchored Quick
                    // buttons in the runtime container); only an anchorless Quick
                    // with the controls hidden leaves the skin's own chips in
                    // charge. No duplicate app Quick + skin chip.
                    if settings.controlLayout(for: orientation)
                        .suppressesSkinQuickChip(element, showTouchControls: settings.showTouchControls) {
                        return false
                    }
                    return settings.isControlVisible(element, orientation: orientation)
                case .dpad:
                    return settings.isControlVisible(.dpadUp, orientation: orientation)
                }
            },
            // The artwork stays visible while the menu is open; the hit layer
            // follows the vector overlay's rule so the skin's Settings control
            // remains reachable when "Show virtual controls" is off (its hit
            // layer only responds to .settings in that case).
            hitTestingEnabled: !model.isPaused,
            deadzone: settings.effectiveAnalogDeadzone(titleID: presentationTitleID),
            haptics: settings.haptics,
            // "Show virtual controls" now only controls the APP's
            // own buttons; the skin's hit layer is always live (the skin is the
            // whole control UI while the skin supplies the artwork).
            showsOnlySettings: false,
            // info.json debug=true outlines the skin's hit frames (the layer
            // already draws them); there is no app-wide debug switch.
            debugShowsHitFrames: layout.debugHitboxes,
            onButton: { bit, pressed in model.setOverlayButton(bit, pressed: pressed) },
            onCirclePad: { x, y in model.setOverlayStick(x: x, y: y) },
            onCStick: { x, y in model.setOverlayCStick(x: x, y: y) },
            onFastForward: { _ in toggleFastForward() },
            onQuickSave: { performQuickSave() },
            onQuickLoad: { performQuickLoad() },
            onSwapScreens: { performSwapScreens() },
            onSettings: { openInGameMenu() },
            // ManicEMU v1.9.0: one root sound.caf shared by the skin's buttons.
            onButtonSound: {
                guard let identifier = settings.storedSkinIdentifier(for: orientation),
                      let url = ControllerSkins.shared.buttonSoundURL(identifier: identifier) else {
                    return
                }
                SkinButtonSoundPlayer.shared.play(url: url)
            }
        )
        .accessibilityIdentifier("skin-controls-overlay")
    }

    /// The picture area: the stage (whole window for a whole-skin full-screen
    /// look, the safe-area content box for stock), plain black, no card styling.
    private func screenStage(isLandscape: Bool) -> some View {
        GeometryReader { geometry in
            let skinArtwork = isSkinArtworkActive(isLandscape)
            // The picture box is the same unified stage in both
            // modes (skin or app preset). The measured frame is logged only.
            let available = presentationStage(isLandscape)
            screenContent(available: available, isLandscape: isLandscape)
                .onAppear {
                    updateScreenStageSize(geometry.size)
                    if skinArtwork,
                       !SkinArtworkPictureStage.isAligned(pictureBox: available,
                                                          artworkStage: geometry.size) {
                        AppLog.log(
                            "[3ds2apple] skin picture box: %.0fx%.0f measured frame %.0fx%.0f",
                            Double(available.width), Double(available.height),
                            Double(geometry.size.width), Double(geometry.size.height)
                        )
                    }
                }
                .onChange(of: geometry.size) { updateScreenStageSize($0) }
        }
        .background(Color.black)
        // The caller frames this at the stage rect: the whole window while a
        // skin owns the look (whole-skin full-screen), the safe-area
        // content box for stock. The black window background stays edge-to-edge.
        .accessibilityIdentifier("screens-area")
    }

    /// Keeps the stage size the presentation values are derived from. The first
    /// layout pass can report the stage before the parent's onAppear, so a resync
    /// follows the first known size (skin rectangles depend on the stage).
    ///
    /// The direction is derived from the size that just arrived, NOT from the
    /// value captured when this body was built: during a rotation the old body's
    /// callback can run after the new body's onAppear, and re-applying the old
    /// direction's layout left the portrait arrangement on the landscape screen
    /// (and the other way round) — the swapped-layout report.
    private func updateScreenStageSize(_ size: CGSize) {
        guard size.width >= 1, size.height >= 1, size != screenStageSize else { return }
        screenStageSize = size
        let directionIsLandscape = forcedLandscape || size.width > size.height
        if isSkinArtworkActive(directionIsLandscape) {
            let window = GameViewDeviceMetrics.current()
                .stagePointSize(for: presentationOrientation(directionIsLandscape))
            AppLog.log("[3ds2apple] skin artwork stage: %@ measured %.0fx%.0f window %.0fx%.0f",
                       directionIsLandscape ? "landscape" : "portrait",
                       Double(size.width), Double(size.height),
                       Double(window.width), Double(window.height))
        }
        // The stage changes size when the device rotates or the safe-area insets
        // / window change (iPad Split View). Re-derive the presenter rectangles
        // from the new stage; the session also re-normalises the custom
        // viewports against the new drawable (presentedDrawableSizeChanged).
        DispatchQueue.main.async {
            syncPresentedLayout(directionIsLandscape)
        }
    }

    /// The floating on-screen controls inside the runtime stage (the safe-area
    /// content box for stock, the whole window while a skin owns the look). They
    /// take no layout space, so hiding them never moves the picture.
    /// `skippedElements` is passed through while skin artwork draws those
    /// controls itself (P1-B).
    private func controlsOverlay(isLandscape: Bool,
                                 skippedElements: Set<ControlElement> = [],
                                 profile: ControlLayoutProfile? = nil) -> some View {
        // Turning "Show virtual controls" off hides every button except the
        // Settings button: it stays in its HOME slot and keeps opening the
        // in-game menu. While the menu is paused the whole layer stays hidden.
        let settingsOnly = !settings.showTouchControls
        return VirtualControlsView(
            profile: profile ?? settings.controlLayout(for: isLandscape ? .landscape : .portrait),
            opacityScale: settings.controlsBackgroundOpacity,
            deadzone: settings.effectiveAnalogDeadzone(titleID: presentationTitleID),
            highContrast: settings.effectiveControlAppearance(titleID: presentationTitleID) == .highContrast,
            haptics: settings.haptics,
            onButton: { bit, pressed in model.setOverlayButton(bit, pressed: pressed) },
            onCirclePad: { x, y in model.setOverlayStick(x: x, y: y) },
            onCStick: { x, y in model.setOverlayCStick(x: x, y: y) },
            isVisible: {
                settings.isControlVisible($0, orientation: isLandscape ? .landscape : .portrait)
            },
            sizeScale: { settings.controlSizeScale(for: $0) },
            onFastForward: { _ in toggleFastForward() },
            onQuickSave: { performQuickSave() },
            onQuickLoad: { performQuickLoad() },
            onSwapScreens: { performSwapScreens() },
            onSettings: { openInGameMenu() },
            fastForwardActive: fastForwardToggled,
            showsOnlySettings: settingsOnly,
            skippedElements: skippedElements
        )
        .opacity(showsTouchControls ? 1 : (settingsOnly && !model.isPaused ? 1 : 0))
        .allowsHitTesting(showsTouchControls || (settingsOnly && !model.isPaused))
        // While the in-game menu (or another paused surface) is up, the controls
        // and the Settings gear stay behind it: hide the whole overlay from
        // accessibility so VoiceOver/WDA do not see a stale gear node. Closing
        // the menu restores the nodes.
        .accessibilityHidden(model.isPaused)
        .accessibilityIdentifier("touch-controls-overlay")
    }

    /// The performance overlay. The overlay position (six corners) and its lines
    /// come from the Performance overlay settings; it is framed at the runtime
    /// stage, so stock keeps its safe-area insets and a whole-skin look uses the
    /// whole window.
    @ViewBuilder
    private func floatingHUD(isLandscape: Bool) -> some View {
        if isLoaded || isPreviewingGame {
            PerformanceOverlayView(model: model, settings: settings, isPreview: isPreviewingGame)
                .frame(maxWidth: .infinity, maxHeight: .infinity,
                       alignment: settings.performanceOverlayPosition.alignment)
                .padding(.horizontal, 10)
                .padding(.top, isLandscape ? 6 : 0)
                .padding(.bottom, isLandscape ? 22 : 34)
            // The Settings button is always visible, so there is
            // no floating pause fallback any more.
        }
    }

    private var gameBackground: some View {
        Color.black.ignoresSafeArea()
    }

    /// Records the arrangement of this device direction in the session: the
    /// presenter arrangement, or the requirement to skip the presenter and draw
    /// the picture through the readback path.
    /// The running game's title ID and its effective (per-game override or
    /// global) presentation values. Overrides are keyed by title ID.
    private var presentationTitleID: String? { model.currentGame?.titleID }

    private func presentationOrientation(_ isLandscape: Bool) -> ControlLayoutOrientation {
        isLandscape ? .landscape : .portrait
    }

    /// The direction the interface is in right now, read from the live scene.
    /// Late callbacks (orientation changes, a deferred stage resync) must use
    /// this rather than a direction captured when an older body was built.
    private var currentLayoutIsLandscape: Bool {
        forcedLandscape || GameViewDeviceMetrics.currentLayoutOrientation == .landscape
    }

    /// True while the active controller skin drives the picture through its own
    /// artwork in this direction (P1-B). The skin's screen rectangles are
    /// fixed, so the picture is upright, not swapped and keeps its native shape.
    private func isSkinArtworkActive(_ isLandscape: Bool) -> Bool {
        settings.isSkinArtworkActive(for: presentationOrientation(isLandscape))
    }

    /// The point space the current direction is laid out in.
    ///
    /// - Whole-skin full-screen: while a skin owns the look, the stage is
    ///   the whole game window. The skin's background art, item art, hit frames,
    ///   outputFrames/holes, screens, the presenter/readback mapping, app
    ///   controls, Settings gear, HUD and edit canvas all share this coordinate
    ///   space, so the skin fills the display including the notch / Dynamic
    ///   Island / home indicator areas and nothing drifts relative to it.
    /// - Stock: the safe-area content box (window minus the live safe-area
    ///   insets) is the stage for the screens, presenter/readback mapping,
    ///   controls and touchscreen maps; only the black window background is
    ///   full-window.
    ///
    /// Use the live window metrics rather than the measured GeometryReader frame:
    /// the measured frame can briefly be inflated by safe-area expansion
    /// (device log: 375x856 / 856x375 instead of 375x812 / 812x375).
    private func presentationStage(_ isLandscape: Bool) -> CGSize {
        let orientation = presentationOrientation(isLandscape)
        let metrics = GameViewDeviceMetrics.current()
        if isSkinArtworkActive(isLandscape) {
            let full = metrics.stagePointSize(for: orientation)
            if full.width >= 1, full.height >= 1 { return full }
        }
        let stage = metrics.contentStageSize(for: orientation)
        if stage.width >= 1, stage.height >= 1 { return stage }
        if screenStageSize.width >= 1, screenStageSize.height >= 1 {
            return screenStageSize
        }
        return metrics.screenPointSize(for: orientation)
    }

    /// A selected skin forces the picture presentation its rectangles were drawn
    /// for (design D5/D9); otherwise the user's settings apply.
    private func presentedScreenRotation(_ isLandscape: Bool) -> ScreenRotation {
        if let skin = settings.skinPresentationOverride(for: presentationOrientation(isLandscape)) {
            return skin.rotation
        }
        return settings.effectiveScreenRotation(titleID: presentationTitleID)
    }
    private func presentedIntegerScale(_ isLandscape: Bool) -> Bool {
        if let skin = settings.skinPresentationOverride(for: presentationOrientation(isLandscape)) {
            return skin.integerScale
        }
        return settings.effectiveIntegerScale(titleID: presentationTitleID)
    }
    private func presentedSwapScreens(_ isLandscape: Bool) -> Bool {
        if let skin = settings.skinPresentationOverride(for: presentationOrientation(isLandscape)) {
            return skin.swapScreens
        }
        return settings.effectiveSwapScreens(titleID: presentationTitleID)
    }
    private func presentedScreenAspect(_ isLandscape: Bool) -> ScreenAspect {
        if let skin = settings.skinPresentationOverride(for: presentationOrientation(isLandscape)) {
            return skin.screenAspect
        }
        return settings.effectiveScreenAspect(titleID: presentationTitleID)
    }

    private func syncPresentedLayout(_ isLandscape: Bool) {
        let orientation = presentationOrientation(isLandscape)
        let rawSwap = presentedSwapScreens(isLandscape)
        let layout = settings.effectiveScreenLayout(isLandscape: isLandscape,
                                                    swappedOverride: rawSwap)
        if model.screenLayout != layout {
            model.setScreenLayout(layout)
        }
        model.setReadbackPresentationRequired(
            settings.usesReadbackPresentation(isLandscape: isLandscape)
        )
        // A swapped Single screen is already the lower-only arrangement; every
        // other swapped layout keeps swapping the slot screen identities.
        model.setScreenSwap(settings.effectiveSlotSwap(isLandscape: isLandscape,
                                                       swappedOverride: rawSwap))
        // Only the landscape Hybrid preset uses the sidebar swap;
        // the presenter (0013) and readback/preview paths share this decision.
        model.setHybridSidebarSwap(settings.usesHybridSidebarSwap(isLandscape: isLandscape))
        model.setScreenRotation(presentedScreenRotation(isLandscape))
        model.setIntegerScaling(presentedIntegerScale(isLandscape))
        // The GPU custom layout needs the current direction's rectangles; every
        // other preset ignores this. One source of truth for the presenter, the
        // readback fallback and the skin artwork holes: the effective placement
        // (the skin rectangles while a skin supplies the artwork, the user's
        // layout else), normalised to the stage — the whole window while a skin
        // owns the look (whole-skin full-screen), the safe-area content box
        // for stock. The Metal view's drawable is the same stage, so the
        // presenter viewports, holes, picture and touch map share one box.
        let stage = presentationStage(isLandscape)
        let placement = settings.effectiveCustomScreenPlacement(for: orientation,
                                                                stage: stage,
                                                                swappedOverride: rawSwap)
        // Skin outputFrames are the exact picture rectangles
        // (stretched); the user's own custom layout keeps the native-shape fit.
        let skinArtwork = isSkinArtworkActive(isLandscape)
        model.setCustomScreenStretch(skinArtwork)
        model.setCustomScreenPlacement(placement)
        // Screen filters follow the active skin representation's screen
        // identity; the presenter applies them live and the readback path keeps
        // the full Core Image chain. Built-in layouts clear the GPU chains.
        let skinLayout = skinArtwork ? activeSkinArtworkLayout(isLandscape) : nil
        model.setScreenFilters(top: skinLayout?.screens?.topFilters,
                               bottom: skinLayout?.screens?.bottomFilters)
        if skinArtwork {
            // Device diagnosis for the skin screen-rectangle report: the two
            // normalised rectangles the presenter and the artwork mask share,
            // and the stage they were computed against.
            AppLog.log(
                "[3ds2apple] skin screens %@ stage %.0fx%.0f measured %.0fx%.0f drawable %@: top %.3f,%.3f %.3fx%.3f bottom %.3f,%.3f %.3fx%.3f",
                orientation.rawValue,
                Double(stage.width), Double(stage.height),
                Double(screenStageSize.width), Double(screenStageSize.height),
                String(format: "%.0fx%.0f", model.presentedDrawableSize.width,
                       model.presentedDrawableSize.height),
                placement.top.x, placement.top.y, placement.top.width, placement.top.height,
                placement.bottom.x, placement.bottom.y, placement.bottom.width, placement.bottom.height
            )
        }
    }

    // MARK: - Menu

    /// Opens the in-game menu: one slide-up spring for the card, and the runtime
    /// pause (frame-loop/audio teardown on the main thread) runs after the
    /// animation starts so it cannot delay the first animated frame. The guard
    /// keeps a fast Resume from leaving the runtime paused behind a closed menu.
    private func openInGameMenu() {
        guard !isMenuPresented, !isEditingControls else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            isMenuPresented = true
        }
        if !isPreviewingGame {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard isMenuPresented else { return }
                model.pauseForMenu()
            }
        }
    }

    /// Glass pause button; opens the in-game menu and pauses the runtime.
    private func pauseButton(size: CGFloat) -> some View {
        Button {
            openInGameMenu()
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.black.opacity(0.38)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        }
        .accessibilityIdentifier("in-game-menu")
    }

    // MARK: - In-game control editing

    /// Opens the in-game control edit mode. The pause menu already paused the
    /// runtime, so this only closes the menu and keeps that pause in place. The
    /// editor keeps the direction fixed (AppOrientation override) so the runtime
    /// container and the editor canvas cannot disagree mid-edit.
    private func beginControlEditing(isLandscape: Bool) {
        let orientation: ControlLayoutOrientation = isLandscape ? .landscape : .portrait
        if isSkinArtworkActive(isLandscape) {
            // A selected skin draws its own full look and turns the app's
            // controls off. To move/resize the default buttons the user must
            // turn Show virtual controls back on first (they appear as one
            // centred cluster); while they are hidden there is nothing to edit.
            guard settings.showTouchControls else {
                quickSaveToast = L10n.tr("Show virtual controls first, then the default controls can be moved and resized.")
                return
            }
            editingOrientation = orientation
            // Keep the margin anchors: an untouched Quick button stays at its
            // real safe-area anchor; dragging it detaches the anchor
            // (ControlEditGeometry) and stores a container-relative placement.
            controlDraft = skinVectorControlsProfile(isLandscape: isLandscape)
        } else {
            editingOrientation = orientation
            controlDraft = settings.controlLayout(for: orientation)
        }
        AppOrientation.beginOverride(orientation == .landscape ? .landscape : .portrait)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isMenuPresented = false
        }
        isEditingControls = true
    }

    /// One control was dragged: update the draft placement with the point the
    /// overlay normalised to the runtime container. Dragging a margin-anchored
    /// Quick button clears its anchor; the D-pad moves all four directions.
    private func moveControl(_ element: ControlElement, to point: CGPoint) {
        guard let draft = controlDraft else { return }
        controlDraft = draft.moving(element, toNormalized: point)
    }

    /// Done: save the edited profile as the Custom layout for the direction,
    /// leave edit mode and resume the game directly (it stayed paused since the
    /// menu opened it, so there is no extra pause/resume).
    private func finishControlEditing() {
        guard isEditingControls else { return }
        if let draft = controlDraft {
            settings.setControlLayout(draft, for: editingOrientation)
            settings.controlLayoutMode = .custom
            settings.persist()
        }
        controlDraft = nil
        isEditingControls = false
        AppOrientation.endOverride()
        if !isPreviewingGame {
            model.resumeFromMenu()
        }
    }

    /// Cancel: discard the draft without saving or resetting the stored layout,
    /// leave edit mode and resume the game directly (it stayed paused since the
    /// menu opened it). The persisted profile/mode, Quick anchors and positions
    /// stay exactly as they were before entering the editor.
    private func cancelControlEditing() {
        guard isEditingControls else { return }
        controlDraft = nil
        isEditingControls = false
        AppOrientation.endOverride()
        if !isPreviewingGame {
            model.resumeFromMenu()
        }
    }

    /// The edit overlay's Reset. Restores the
    /// shipped virtual controls (standard profiles + Quick margin anchors,
    /// default hidden rows, 100% sizes, Show virtual controls on, auto-hidden
    /// flag cleared), discards the draft, leaves edit mode and resumes.
    private func resetControlsFromEditor() {
        guard isEditingControls else { return }
        settings.resetVirtualControls()
        controlDraft = nil
        isEditingControls = false
        AppOrientation.endOverride()
        if !isPreviewingGame {
            model.resumeFromMenu()
        }
    }

    // MARK: - Physical controller hotkeys

    /// Executes a physical 2–4 button hotkey. The GameControllerManager has
    /// already suppressed the combination from the guest while it is held.
    private func handleHotkey(_ action: HotkeyAction) {
        switch action {
        case .toggleTurbo:
            toggleFastForward()
        case .quickSave:
            performQuickSave()
        case .quickLoad:
            performQuickLoad()
        case .swapScreens:
            performSwapScreens()
        case .rotateScreen:
            rotateScreensClockwise()
        case .openMenu:
            openInGameMenu()
        }
    }

    /// The mapping store's hotkeys that are not HotkeyAction cases.
    /// Close game uses the same confirmation as the menu's close row, pause and
    /// resume keep the in-game menu closed, and Turbo Hold applies the fast
    /// forward speed while the mapped input is held.
    private func handleMappingHotkey(_ target: ControllerHotkeyTarget, pressed: Bool) {
        switch target {
        case .closeGame:
            guard pressed, !isPreviewingGame else { return }
            requestConfirmation(.exit)
        case .pauseResume:
            guard pressed, !isMenuPresented, !isEditingControls, isLoaded else { return }
            if model.isPaused {
                model.resumeFromMenu()
            } else {
                model.pauseForMenu()
            }
        case .turboHold:
            setTurboHoldActive(pressed)
        case .cycleLayout:
            guard pressed, !isMenuPresented, !isEditingControls,
                  isLoaded || isPreviewingGame else { return }
            cycleScreenLayout()
        default:
            // The other targets are delivered through onHotkey as legacy
            // HotkeyAction values; nothing left to route here.
            break
        }
    }

    /// Cycle Layout hotkey: advances the current direction's
    /// screen-layout preset list (Azahar CYCLE_LAYOUT; landscape order follows
    /// Azahar's landscapeValues, portrait the picker order). A selected skin owns
    /// the screen rectangles, so the cycle is a no-op while skin artwork is active.
    private func cycleScreenLayout() {
        let orientation = forcedLandscape
            ? ControlLayoutOrientation.landscape
            : GameViewDeviceMetrics.currentLayoutOrientation
        guard !isSkinArtworkActive(orientation == .landscape) else { return }
        switch orientation {
        case .landscape:
            let all = AzaharScreenLayoutGeometry.landscapeCycleOrder
            guard let index = all.firstIndex(of: settings.landscapeScreenLayout) else { return }
            settings.landscapeScreenLayout = all[(index + 1) % all.count]
        case .portrait:
            let all = AzaharScreenLayoutGeometry.portraitCycleOrder
            guard let index = all.firstIndex(of: settings.portraitScreenLayout) else { return }
            settings.portraitScreenLayout = all[(index + 1) % all.count]
        }
        settings.persist()
    }

    /// Turbo Hold: hold the mapped input for fast forward, release to restore
    /// the selected speed. A latched fast-forward (the HUD button) keeps its
    /// speed when the hold ends.
    private func setTurboHoldActive(_ active: Bool) {
        guard settings.runSpeedLimit, isLoaded else { return }
        if active {
            if settings.turboLimit {
                model.setTurboUnlimited(false)
                model.setPlaybackSpeed(settings.turboSpeedValue)
            } else {
                model.setTurboUnlimited(true)
            }
        } else if fastForwardToggled {
            if settings.turboLimit {
                model.setTurboUnlimited(false)
                model.setPlaybackSpeed(settings.turboSpeedValue)
            } else {
                model.setTurboUnlimited(true)
            }
        } else {
            model.setTurboUnlimited(false)
            model.setPlaybackSpeed(settings.playbackSpeedValue)
        }
    }

    /// True while the active skin pins the picture to its own screen rectangles
    /// in the interface direction that is on screen (rotation, swapping, aspect
    /// and integer scaling are disabled then, design D5/D9).
    private var isSkinScreenLayoutLocked: Bool {
        isSkinArtworkActive(GameViewDeviceMetrics.currentLayoutOrientation == .landscape)
    }

    /// The physical-controller "Rotate screen" hotkey. It replaced the global
    /// four-way rotation setting with the "Rotate screen clockwise" switch, so the
    /// hotkey toggles that switch (and a per-app override, when the running game
    /// has one, between upright and clockwise; the per-application page still
    /// edits the four-way override).
    private func rotateScreensClockwise() {
        guard !isSkinScreenLayoutLocked else {
            showToast(L10n.tr("Screen layout and screen rotation are controlled by the active skin."))
            return
        }
        if let titleID = presentationTitleID,
           var overrides = settings.overrides(for: titleID) {
            let current = settings.effectiveScreenRotation(titleID: titleID)
            overrides.screenRotationRaw = (current == .clockwise
                ? ScreenRotation.upright
                : ScreenRotation.clockwise).rawValue
            settings.setPerGameOverrides(overrides, for: titleID)
        } else {
            settings.rotateScreenClockwise.toggle()
            settings.persist()
        }
    }

    /// Turbo button: one tap switches the runtime to the
    /// configured Turbo speed (or unlimited guest frames when Turbo limit is
    /// off), the next tap restores the menu's Default speed. With Run speed
    /// limit off the runtime is already unlimited, so the button does nothing.
    private func toggleFastForward() {
        guard settings.runSpeedLimit else { return }
        fastForwardToggled.toggle()
        if fastForwardToggled {
            if settings.turboLimit {
                model.setTurboUnlimited(false)
                model.setPlaybackSpeed(settings.turboSpeedValue)
            } else {
                model.setTurboUnlimited(true)
            }
        } else {
            model.setTurboUnlimited(false)
            model.setPlaybackSpeed(settings.playbackSpeedValue)
        }
        if settings.haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    /// A quick load of the quick slot, with a short toast on success.
    private func performQuickLoad() {
        guard model.saveStates.canLoad else { return }
        model.saveStates.load(slot: SaveStateSupport.quickSlot) { result in
            guard case .success = result else { return }
            if settings.haptics {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            showToast(L10n.tr("Quick loaded"))
        }
    }

    /// Swap screens: toggles the persisted setting (or the per-game override) and
    /// re-applies the presented layout: the Azahar geometry of Large, Side,
    /// Original and the portrait layouts depends on the swap, and Single switches
    /// between the upper and lower arrangement.
    private func performSwapScreens() {
        guard !isSkinScreenLayoutLocked else {
            showToast(L10n.tr("Screen layout and screen rotation are controlled by the active skin."))
            return
        }
        let current = settings.effectiveSwapScreens(titleID: presentationTitleID)
        if var overrides = settings.overrides(for: presentationTitleID) {
            overrides.swapScreens = !current
            settings.setPerGameOverrides(overrides, for: presentationTitleID ?? "")
        } else {
            settings.swapScreens = !current
            settings.persist()
        }
        syncPresentedLayout(currentLayoutIsLandscape)
        if settings.haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.12)) {
            quickSaveToast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.easeIn(duration: 0.18)) {
                quickSaveToast = nil
            }
        }
    }

    /// Quick-save button: save to the existing quick slot and show a
    /// short toast; an unavailable save is a silent no-op.
    private func performQuickSave() {
        guard model.saveStates.canSave else { return }
        model.saveStates.save(slot: SaveStateSupport.quickSlot)
        if settings.haptics {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        showToast(L10n.tr("Quick saved"))
    }

    private func resumeGame() {
        // A save or load is mid-serialization on the runtime queue; let it
        // finish (the menu disables Resume meanwhile, this is the guard).
        guard !model.saveStates.busy else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isMenuPresented = false
        }
        model.resumeFromMenu()
    }

    /// A state load succeeded: close the menu/sheet and continue the restored
    /// console. The game view keeps the last frame on screen until the next
    /// frame draws, and SaveStateSupport already dropped the audio buffered
    /// before the load.
    private func resumeAfterStateLoad() {
        sheet = nil
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isMenuPresented = false
        }
        model.resumeFromMenu()
    }

    private func requestConfirmation(_ kind: ConfirmationKind) {
        confirmationKind = kind
        isConfirmationPresented = true
    }

    private func performConfirmedAction() {
        guard !model.saveStates.busy else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            isMenuPresented = false
        }
        switch confirmationKind {
        case .reset:
            model.resetRuntime()
        case .exit:
            model.unload()
        }
    }

    private var confirmationTitle: String {
        switch confirmationKind {
        case .reset: return L10n.tr("Reset the game?")
        case .exit: return L10n.tr("Exit to home?")
        }
    }

    private var confirmationButtonTitle: String {
        switch confirmationKind {
        case .reset: return L10n.tr("Reset")
        case .exit: return L10n.tr("Exit")
        }
    }

    private var confirmationMessage: String {
        switch confirmationKind {
        case .reset:
            return L10n.tr("The game restarts from the beginning. Battery saves are kept.")
        case .exit:
            return L10n.tr("The runtime is released and the game closes. Save data stays on the device.")
        }
    }

    // MARK: - Multi-tasking privacy

    /// Opaque cover shown while the scene is not active: the app switcher's
    /// snapshot and the lock screen show this instead of the game.
    private var privacyCover: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text(L10n.tr("Paused"))
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .accessibilityIdentifier("background-privacy-cover")
    }

    // MARK: - Screens

    /// True while the screens should come from the CAMetalLayer: a presented
    /// load is running, or one is about to and the Metal view already exists.
    private var usesPresentedSurface: Bool {
        model.displayPath.usesMetalLayer
            || (isRuntimeStarting && model.metalScreenView != nil)
    }

    /// The screens inside `available`: the presented layer for the presenter
    /// arrangements, and the app's own placement for the custom layouts or the
    /// preview/emergency-fallback path.
    @ViewBuilder
    private func screenContent(available: CGSize, isLandscape: Bool) -> some View {
        if available.width >= 1, available.height >= 1 {
            if usesPresentedSurface, let metalView = model.metalScreenView {
                // A1: the presenter draws the chosen arrangement into the app's
                // CAMetalLayer; SwiftUI centres the layer and CoreAnimation
                // scales it into the box.
                let rawSwap = presentedSwapScreens(isLandscape)
                let layout = settings.effectiveScreenLayout(isLandscape: isLandscape,
                                                            swappedOverride: rawSwap)
                // A custom GPU layout fills the whole content stage (the
                // presenter draws the two screens at the effective rectangles:
                // user custom layout, Azahar Large, swapped Side/Original/Portrait,
                // or the skin outputFrames); the fixed arrangements keep their
                // fitted box.
                let box = layout == .custom
                    ? available
                    : contentSize(in: available, layout: layout, isLandscape: isLandscape)
                // Azahar alignment: landscape arrangements are centred in the
                // stage and portrait ones are top-aligned (the console stack
                // starts at the top). A full-stage custom placement fills the box
                // either way.
                if isLandscape {
                    presentedSurface(view: metalView, size: box)
                        .frame(width: available.width, height: available.height,
                               alignment: .center)
                } else {
                    presentedSurface(view: metalView, size: box)
                        .frame(width: available.width, height: available.height,
                               alignment: .top)
                }
            } else {
                readbackArrangement(in: available, isLandscape: isLandscape)
            }
        } else {
            Color.black
        }
    }

    private func presentedSurface(view: MetalScreenView, size: CGSize) -> some View {
        MetalScreenRepresentable(view: view)
            .frame(width: size.width, height: size.height)
            .overlay { metalFirstFramePlaceholder }
            .overlay { presentedTouchOverlay }
            .accessibilityIdentifier("metal-screen")
    }

    /// Readback path: the screen images placed by the same geometry the layout
    /// editors preview. A custom layout uses the whole game view as its
    /// placement stage; the emergency/preview path mirrors the presenter
    /// arrangement (fit/stretch, rotation, centring and, for hybrid, the second
    /// copy of the upper screen).
    @ViewBuilder
    private func readbackArrangement(in area: CGSize, isLandscape: Bool) -> some View {
        let orientation = presentationOrientation(isLandscape)
        let rotation = presentedScreenRotation(isLandscape)
        let rawSwap = presentedSwapScreens(isLandscape)
        let layout = settings.effectiveScreenLayout(isLandscape: isLandscape,
                                                    swappedOverride: rawSwap)
        if isSkinArtworkActive(isLandscape) {
            // P1-B fallback: the skin's own rectangles keep the picture and the
            // custom touch map aligned when the Metal presenter is unavailable.
            let placement = settings.effectiveCustomScreenPlacement(for: orientation,
                                                                    stage: area,
                                                                    swappedOverride: rawSwap)
            let viewports = CustomScreenGeometry.viewports(
                available: area,
                placement: placement,
                rotation: rotation,
                displayScale: displayScale,
                integerScale: presentedIntegerScale(isLandscape),
                screenSwapped: rawSwap
            )
            let skinLayout = activeSkinArtworkLayout(isLandscape)
            readbackScreens((top: viewports.top, bottom: viewports.bottom, topSmall: nil),
                            layoutBox: area, area: area,
                            stretches: false, alignTop: !isLandscape, isLandscape: isLandscape,
                            screenSwapped: rawSwap,
                            topFilters: skinLayout?.screens?.topFilters,
                            bottomFilters: skinLayout?.screens?.bottomFilters)
        } else if let viewports = PresetScreenGeometry.readbackViewports(
            settings: settings,
            orientation: orientation,
            stage: area,
            rotation: rotation,
            displayScale: displayScale,
            integerScale: presentedIntegerScale(isLandscape),
            swappedOverride: rawSwap
        ) {
            readbackScreens(viewports, layoutBox: area, area: area,
                            stretches: false, alignTop: !isLandscape, isLandscape: isLandscape,
                            screenSwapped: rawSwap)
        } else {
            let hybridSidebarSwap = settings.usesHybridSidebarSwap(isLandscape: isLandscape)
            let stretch = presentedScreenAspect(isLandscape) == .stretch
            let arrangementAspect = ScreenGeometry.contentAspect(
                layout: layout,
                rotation: rotation,
                screenSwapped: rawSwap,
                hybridSidebarSwap: hybridSidebarSwap
            )
            // Fit/4:3 and integer scaling: the content box from the settings,
            // which keeps the arrangement's aspect and may be snapped to whole
            // pixels. Stretch places the arrangement first and scales it to the
            // area after (CoreAnimation does the same to the presented layer).
            let layoutBox: CGSize = stretch
                ? ScreenGeometry.fittedSize(aspect: arrangementAspect, in: area)
                : contentSize(in: area, layout: layout, isLandscape: isLandscape)
            let viewports = ScreenGeometry.layoutViewports(
                available: layoutBox,
                layout: layout,
                rotation: rotation,
                hybridSidebarSwap: hybridSidebarSwap,
                screenSwapped: rawSwap
            )
            // Azahar alignment: the landscape arrangement box is centred in the
            // stage, the portrait one top-aligned; a stretched arrangement always
            // fills the area. A swapped Single screen is already `.lowerOnly`, so
            // it does not also flip the slot identities.
            let slotsSwapped = settings.effectiveSlotSwap(isLandscape: isLandscape,
                                                          swappedOverride: rawSwap)
            readbackScreens(viewports, layoutBox: layoutBox, area: area,
                            stretches: stretch, alignTop: !isLandscape, isLandscape: isLandscape,
                            hybridSidebarSwap: hybridSidebarSwap,
                            screenSwapped: slotsSwapped,
                            hybridGlobalSwap: layout == .hybrid && rawSwap)
        }
    }

    /// Draws the screen images at their viewports. The hybrid arrangement has
    /// the left large screen plus the upper and lower sidebar slots; normally
    /// the upper slot shows the small upper screen and the lower slot the lower
    /// screen, and `hybridSidebarSwap` swaps the slots' screens/heights. Every
    /// other arrangement has one upper and one lower viewport.
    ///
    /// Screen identity, touch and filters follow the **screen** (the lower
    /// screen's content is the touchscreen), never a fixed slot. Normal Hybrid
    /// flips the slot identities under global `swapScreens` and lets the sidebar
    /// swap decide which screen starts in which sidebar slot; Hybrid + global
    /// Swap uses the three-slot Azahar layout (left large lower screen, repeated
    /// lower screen in the right column, left large only touchable). See
    /// `HybridSidebarGeometry`.
    /// The presenter-mirror path passes `stretches: true` only for the Stretch
    /// aspect setting (the arrangement is fitted first and then fills the area,
    /// like CoreAnimation scaling the presented layer); every other mode shows
    /// the fitted box centred in the area with black around it.
    private func readbackScreens(_ viewports: (top: CGRect?, bottom: CGRect?, topSmall: CGRect?),
                                 layoutBox: CGSize,
                                 area: CGSize,
                                 stretches: Bool,
                                 alignTop: Bool,
                                 isLandscape: Bool,
                                 hybridSidebarSwap: Bool = false,
                                 screenSwapped: Bool? = nil,
                                 hybridGlobalSwap: Bool = false,
                                 topFilters: [SkinScreenFilter]? = nil,
                                 bottomFilters: [SkinScreenFilter]? = nil) -> some View {
        let stretchX = stretches && layoutBox.width > 0 ? area.width / layoutBox.width : 1
        let stretchY = stretches && layoutBox.height > 0 ? area.height / layoutBox.height : 1
        return ZStack(alignment: .topLeading) {
            Color.clear
            let swapped = screenSwapped ?? presentedSwapScreens(isLandscape)
            let sidebarSwapped = hybridSidebarSwap && viewports.topSmall != nil
            // Hybrid + global Swap uses Azahar's three-slot geometry: the left
            // large place is the lower screen, the right column keeps the top
            // screen slot and repeats the lower screen (only the sidebar swap
            // exchanges the two right slots), and only the large place is
            // touchable. Normal Hybrid keeps the old rule (global swap flips the
            // slot identities; touch follows the lower screen's slot).
            let largeUpper = hybridGlobalSwap
                ? HybridSidebarGeometry.swappedLargeIsUpper()
                : HybridSidebarGeometry.largeScreenIsUpper(globalSwapped: swapped)
            let upperSlotUpper = hybridGlobalSwap
                ? HybridSidebarGeometry.swappedUpperSlotIsUpper(sidebarSwapped: sidebarSwapped)
                : HybridSidebarGeometry.screenIsUpper(
                    slot: .upper, sidebarSwapped: sidebarSwapped, globalSwapped: swapped)
            let lowerSlotUpper = hybridGlobalSwap
                ? HybridSidebarGeometry.swappedLowerSlotIsUpper(sidebarSwapped: sidebarSwapped)
                : HybridSidebarGeometry.screenIsUpper(
                    slot: .lower, sidebarSwapped: sidebarSwapped, globalSwapped: swapped)
            let largeTouch = hybridGlobalSwap
                ? HybridSidebarGeometry.swappedLargeIsTouchscreen()
                : HybridSidebarGeometry.largeIsTouchscreen(globalSwapped: swapped)
            let upperTouch = hybridGlobalSwap
                ? false
                : HybridSidebarGeometry.slotIsTouchscreen(
                    slot: .upper, sidebarSwapped: sidebarSwapped, globalSwapped: swapped)
            let lowerTouch = hybridGlobalSwap
                ? false
                : HybridSidebarGeometry.slotIsTouchscreen(
                    slot: .lower, sidebarSwapped: sidebarSwapped, globalSwapped: swapped)
            if let top = viewports.top {
                readbackScreen(
                    image: screenImage(isUpper: largeUpper),
                    screen: largeUpper ? topScreen : bottomScreen,
                    identifier: "top-screen",
                    isTouchscreen: largeTouch,
                    isLandscape: isLandscape,
                    filters: largeUpper ? topFilters : bottomFilters
                )
                .frame(width: top.width, height: top.height)
                .offset(x: top.minX, y: top.minY)
            }
            // Hybrid's upper sidebar slot: normally the small upper screen
            // (5:3); with the sidebar swap it is the lower screen (4:3).
            if let topSmall = viewports.topSmall {
                readbackScreen(
                    image: screenImage(isUpper: upperSlotUpper),
                    screen: upperSlotUpper ? topScreen : bottomScreen,
                    identifier: "top-small-screen",
                    isTouchscreen: upperTouch,
                    isLandscape: isLandscape,
                    filters: upperSlotUpper ? topFilters : bottomFilters
                )
                .frame(width: topSmall.width, height: topSmall.height)
                .offset(x: topSmall.minX, y: topSmall.minY)
            }
            if let bottom = viewports.bottom {
                readbackScreen(
                    image: screenImage(isUpper: lowerSlotUpper),
                    screen: lowerSlotUpper ? topScreen : bottomScreen,
                    identifier: "bottom-screen",
                    isTouchscreen: lowerTouch,
                    isLandscape: isLandscape,
                    filters: lowerSlotUpper ? topFilters : bottomFilters
                )
                .frame(width: bottom.width, height: bottom.height)
                .offset(x: bottom.minX, y: bottom.minY)
            }
        }
        .frame(width: layoutBox.width, height: layoutBox.height, alignment: .topLeading)
        .scaleEffect(x: stretchX, y: stretchY)
        .frame(width: area.width, height: area.height,
               alignment: alignTop ? .top : .center)
    }

    /// The frame the readback path (and the preview) shows for one screen.
    private func screenImage(isUpper: Bool) -> CGImage? {
        if isPreviewingGame {
            return isUpper ? DebugPreviewScreens.upper : DebugPreviewScreens.lower
        }
        return isUpper ? model.topScreenImage : model.bottomScreenImage
    }

    /// One screen's image in its viewport, turned with the screen rotation
    /// setting. The gesture on the lower screen is attached inside the turn, so
    /// the touch position is reported in the 3DS screen's own upright pixels.
    private func readbackScreen(
        image: CGImage?,
        screen: ZakuroScreen,
        identifier: String,
        isTouchscreen: Bool,
        isLandscape: Bool,
        filters: [SkinScreenFilter]? = nil
    ) -> some View {
        let rotation = presentedScreenRotation(isLandscape)
        let displayImage = image.map { SkinScreenFilters.applied($0, filters: filters) }
        return ZStack {
            Color.black
            if let displayImage {
                rotatedScreenImage(displayImage, rotation: rotation)
            }
            if isTouchscreen {
                bottomTouchOverlay(rotation: rotation)
            }
        }
        .accessibilityIdentifier(identifier)
    }

    /// The screen picture turned by `rotation`. The inner frame uses the
    /// unrotated shape, so a quarter turn fills the (swapped) viewport.
    private func rotatedScreenImage(_ image: CGImage, rotation: ScreenRotation) -> some View {
        GeometryReader { geometry in
            let quarterTurn = rotation == .clockwise || rotation == .counterClockwise
            let innerWidth = quarterTurn ? geometry.size.height : geometry.size.width
            let innerHeight = quarterTurn ? geometry.size.width : geometry.size.height
            Image(decorative: image, scale: 1.0)
                .resizable()
                .scaledToFit()
                .frame(width: innerWidth, height: innerHeight)
                .rotationEffect(.degrees(rotationDegrees(rotation)))
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .clipped()
    }

    private func rotationDegrees(_ rotation: ScreenRotation) -> Double {
        switch rotation {
        case .upright: return 0
        case .clockwise: return 90
        case .upsideDown: return 180
        case .counterClockwise: return -90
        }
    }

    /// No placeholder text is drawn while the first frame is pending
    /// (the last startup placeholder label was removed).
    private var metalFirstFramePlaceholder: some View {
        EmptyView()
    }

    // MARK: - Screen geometry

    /// The picture's box inside `available`, from the display settings (used for
    /// the presenter arrangements; the custom layouts place their screens
    /// explicitly in the whole game view).
    private func contentSize(in available: CGSize, layout: ScreenLayout, isLandscape: Bool) -> CGSize {
        ScreenGeometry.contentSize(
            available: available,
            layout: layout,
            rotation: presentedScreenRotation(isLandscape),
            aspect: presentedScreenAspect(isLandscape),
            integerScale: presentedIntegerScale(isLandscape),
            displayScale: displayScale,
            screenSwapped: presentedSwapScreens(isLandscape),
            hybridSidebarSwap: settings.usesHybridSidebarSwap(isLandscape: isLandscape)
        )
    }

    // MARK: - Touchscreen

    /// A1: touch on the presented layer. The layer shows the whole arrangement
    /// the display settings chose; the runtime maps the normalised point with the
    /// same layout/rotation and ignores touches that are not on the lower screen.
    private var presentedTouchOverlay: some View {
        GeometryReader { geometry in
            TouchCapture(
                shape: .rectangle,
                onBegan: { location in sendPresentedTouch(location, in: geometry.size) },
                onMoved: { location in sendPresentedTouch(location, in: geometry.size) },
                onEnded: { clearTouchPoint() },
                onCancelled: { clearTouchPoint() }
            )
            .frame(width: max(geometry.size.width, 1), height: max(geometry.size.height, 1))
        }
    }

    private func sendPresentedTouch(_ location: CGPoint, in size: CGSize) {
        guard isTouchscreenEnabled else { return }
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        model.setPresentedTouch(
            normalisedX: location.x / width,
            normalisedY: location.y / height
        )
    }

    private func clearTouchPoint() {
        model.setTouchPoint(x: nil, y: nil)
    }

    /// Drag/tap on a readback lower-screen image sends 3DS touchscreen
    /// coordinates in lower-screen pixels while a runtime is loaded. `rotation`
    /// is the screen's display turn: the touch is mapped back into the screen's
    /// own upright pixels, like the presented path does in the runtime.
    private func bottomTouchOverlay(rotation: ScreenRotation) -> some View {
        GeometryReader { geometry in
            TouchCapture(
                shape: .rectangle,
                onBegan: { location in sendBottomTouch(location, in: geometry.size, rotation: rotation) },
                onMoved: { location in sendBottomTouch(location, in: geometry.size, rotation: rotation) },
                onEnded: { clearTouchPoint() },
                onCancelled: { clearTouchPoint() }
            )
            .frame(width: max(geometry.size.width, 1), height: max(geometry.size.height, 1))
        }
    }

    private func sendBottomTouch(_ location: CGPoint, in size: CGSize, rotation: ScreenRotation) {
        guard isTouchscreenEnabled else { return }
        let point = bottomScreenPoint(location, in: size, rotation: rotation)
        model.setTouchPoint(x: point.x, y: point.y)
    }

    /// Gameplay input (controls, touchscreen, skin hit layer) is live only while
    /// the game is actually on screen: not behind the in-game menu, keyboard,
    /// privacy cover, confirmation alert or the control editor. Embedded UIKit
    /// capture views also read `.disabled` through TouchCapture's environment.
    private var isGameInputEnabled: Bool {
        scenePhase == .active && !isMenuPresented && model.keyboardRequest == nil
            && !isEditingControls && !isConfirmationPresented && sheet == nil
    }

    /// 0.6.5 motion (2-axis tilt) suppression: the in-game menu (including the
    /// 0.3 s before its pause lands), control editing, previews, the privacy
    /// cover, Settings/Quick sheets, confirmation alerts and the not-loaded
    /// state all pause the source and zero the tilt.
    /// 0.6.7 (M-3A-STATE, diag #2): every input is supplied explicitly by the
    /// caller — the new value from each `.onChange`, or the current
    /// state/environment on appear. The environment `scenePhase` can still
    /// hold the previous phase inside `.onChange(of: scenePhase)`, which is
    /// what left `motionSuppressed` stuck true after background/Control
    /// Centre; the privacy cover keeps reading `scenePhase != .active`.
    private func motionSuppressedNow(phase: ScenePhase,
                                     menuPresented: Bool,
                                     editingControls: Bool,
                                     sheetPresented: Bool,
                                     confirmationPresented: Bool,
                                     loaded: Bool) -> Bool {
        menuPresented || editingControls || isPreviewingGame || phase != .active
            || sheetPresented || confirmationPresented || !loaded
    }

    /// Recomputes the suppression from the explicit new values (`nil` falls
    /// back to the current state/environment) and forwards it to the session.
    private func syncMotionSuppression(phase: ScenePhase? = nil,
                                       menuPresented: Bool? = nil,
                                       editingControls: Bool? = nil,
                                       sheetPresented: Bool? = nil,
                                       confirmationPresented: Bool? = nil,
                                       loaded: Bool? = nil) {
        model.setMotionSuppressed(motionSuppressedNow(
            phase: phase ?? scenePhase,
            menuPresented: menuPresented ?? isMenuPresented,
            editingControls: editingControls ?? isEditingControls,
            sheetPresented: sheetPresented ?? (sheet != nil),
            confirmationPresented: confirmationPresented ?? isConfirmationPresented,
            loaded: loaded ?? isLoaded))
    }

    /// The app-only touch tilt pad: only while a game runs with motion enabled
    /// and Touch pad as the source, and never behind a menu/keyboard/privacy
    /// surface or while editing controls (Edit a11y stays 16).
    private var showsMotionPad: Bool {
        settings.motionEnabled && settings.motionSource == .touchPad
            && isLoaded && !isPreviewingGame && isGameInputEnabled && !model.isPaused
    }

    private var isTouchscreenEnabled: Bool { isLoaded && isGameInputEnabled }

    private func bottomScreenPoint(
        _ location: CGPoint,
        in size: CGSize,
        rotation: ScreenRotation
    ) -> (x: UInt16, y: UInt16) {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let shownX = min(max(location.x / width, 0), 1)
        let shownY = min(max(location.y / height, 0), 1)
        // Undo the display turn: the same mapping the presenter uses for a
        // rotated screen, so a touch lands where the picture shows it.
        let normalisedX: CGFloat
        let normalisedY: CGFloat
        switch rotation {
        case .upright:
            normalisedX = shownX
            normalisedY = shownY
        case .clockwise:
            normalisedX = shownY
            normalisedY = 1 - shownX
        case .upsideDown:
            normalisedX = 1 - shownX
            normalisedY = 1 - shownY
        case .counterClockwise:
            normalisedX = 1 - shownY
            normalisedY = shownX
        }
        let pixelsX = normalisedX * CGFloat(Int(bottomScreen.width))
        let pixelsY = normalisedY * CGFloat(Int(bottomScreen.height))
        return (
            UInt16(clamping: Int(pixelsX.rounded())),
            UInt16(clamping: Int(pixelsY.rounded()))
        )
    }

    // MARK: - Derived state

    /// Whether the on-screen controls are visible right now.
    private var showsTouchControls: Bool {
        settings.showTouchControls && !model.isPaused
    }

    /// True while a ROM is being loaded: zk_create runs, or the first frames
    /// arrive. The legacy `.preparing` phase is accepted too (unreachable since
    /// the warm-up option was removed).
    private var isRuntimeStarting: Bool {
        if case .starting = model.phase { return true }
        if case .preparing = model.phase { return true }
        return false
    }

}

// MARK: - Skin artwork stage (P1-B)

/// Legacy helper from the edge-to-edge era, kept unused:
/// picture, controls and whole skin (background art included) live in the
/// safe-area content box; only the black window background stays edge-to-edge.
private struct SkinEdgeToEdgeStageModifier: ViewModifier {
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.ignoresSafeArea()
        } else {
            content
        }
    }
}
