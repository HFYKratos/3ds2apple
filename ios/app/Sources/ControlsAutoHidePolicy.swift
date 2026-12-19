//
//  ControlsAutoHidePolicy.swift
//  3ds2apple
//
//  0.6.2-beta3 build 2 (task-113 ②): pure state transitions for the
//  auto-hidden-for-skin virtual controls. The flag is persisted in AppSettings
//  (UI.controlsAutoHiddenForSkin) so selecting Built-in after a relaunch (or
//  launching without the skin) restores the controls that were hidden ONLY
//  because a skin became active. A user's explicit off choice is never
//  overridden; manually turning the controls on clears the automatic flag.
//

import Foundation

/// The two persisted controls-visibility values involved in the skin rule.
struct ControlsAutoHideState: Equatable {
    /// True only when the controls are currently off because a skin hid them
    /// automatically (persisted as UI.controlsAutoHiddenForSkin).
    var autoHidden: Bool
    /// The user-visible Show virtual controls switch (I3.showTouchControls).
    var showControls: Bool
}

enum ControlsAutoHidePolicy {
    /// A skin started/stopped owning the look. Active + currently shown ->
    /// auto-hide and remember it. Artwork gone + auto-hidden -> restore the
    /// controls and clear the flag. A manual off state is left alone.
    static func afterSkinArtworkChange(_ state: ControlsAutoHideState,
                                       skinArtworkActive: Bool) -> ControlsAutoHideState {
        if skinArtworkActive {
            if state.showControls {
                return ControlsAutoHideState(autoHidden: true, showControls: false)
            }
            return state
        }
        if state.autoHidden {
            return ControlsAutoHideState(autoHidden: false, showControls: true)
        }
        return state
    }

    /// The device rotated (or the interface direction changed): the direction
    /// that is now on screen either has a skin (0.6.3) or uses the app's own
    /// controls. Entering a skin direction follows the same rule as a skin
    /// starting to own the look: shown controls auto-hide and the automatic flag
    /// is set, so rotating back to a Built-in direction restores them. Leaving a
    /// skin direction restores auto-hidden controls; a manual off state and a
    /// manually cleared flag keep their meaning exactly like `afterSkinArtworkChange`.
    /// This is what stops a portrait Built-in -> landscape skin rotation from
    /// leaving the app's vector controls on top of the skin's own artwork.
    static func afterDirectionChange(_ state: ControlsAutoHideState,
                                     skinArtworkActive: Bool) -> ControlsAutoHideState {
        afterSkinArtworkChange(state, skinArtworkActive: skinArtworkActive)
    }

    /// The user toggled Show virtual controls. Turning it on clears the
    /// automatic flag (the next skin deselection must not touch it); turning it
    /// off leaves the flag as-is (an auto-hidden state stays restorable).
    static func afterManualShowToggle(_ state: ControlsAutoHideState,
                                      showControls: Bool) -> ControlsAutoHideState {
        var next = state
        next.showControls = showControls
        if showControls { next.autoHidden = false }
        return next
    }

    /// Startup / rotation reconciliation. If the controls were auto-hidden and
    /// the skin no longer owns the look (it was switched to Built-in while no
    /// GameView was mounted, or removed before launch), show them again. If the
    /// skin is still active keep them hidden; if the user had turned them on
    /// before the relaunch, the automatic flag is stale and is cleared.
    static func reconcileAtLaunch(_ state: ControlsAutoHideState,
                                  skinArtworkActive: Bool) -> ControlsAutoHideState {
        if state.showControls {
            return ControlsAutoHideState(autoHidden: false, showControls: true)
        }
        if state.autoHidden && !skinArtworkActive {
            return ControlsAutoHideState(autoHidden: false, showControls: true)
        }
        return state
    }
}
