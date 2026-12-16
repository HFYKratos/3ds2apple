# Media credits and provenance

All images on this site, in the press kit and in the READMEs are **project-owned synthetic
media or headless captures of the project's own launchers**. No commercial game screenshots,
logos, box art, ROM data, save data or game assets appear anywhere, and no commercial game name
is used in any filename, caption or alt text.

The portrait/landscape previews and the in-game/layout/overlay screenshots are the 0.2.1
synthetic refresh. The launcher screenshots were refreshed for 0.3.1 (2026-11-28); the iOS Settings
and Local Play/Debug captures were refreshed for 0.6.1 (2026-12-16), replacing the 0.3.1 iOS
Settings captures; and the marketing artwork (hero, Open Graph card, social preview, demo poster and
demo GIF) was rebuilt on 2026-11-28 from the compliant 0.2.1/0.3.1 captures. Every file is listed below.

## Sources

| Committed file | Built from |
|---|---|
| docs/assets/portrait.png | out/sim-shots/20261125-0.2.1-final/01-preview-portrait.png (iOS Simulator synthetic preview, 1290x2796 -> 900x1951) |
| docs/assets/landscape.png | out/sim-shots/20261125-0.2.1-final/02-preview-landscape.png (2796x1290 -> 1400x646) |
| docs/assets/hero.png | marketing composite generated 2026-11-28 (1600x900) from the 0.3.1 Windows/Linux launcher captures and the synthetic portrait preview; no game imagery |
| docs/assets/og.png | marketing Open Graph / Twitter card generated 2026-11-28 (1200x630) from the 0.3.1 Windows/macOS/Linux launcher captures and the synthetic portrait preview |
| docs/assets/social-preview.png | repository social preview generated 2026-11-28 (1280x640) from the same current captures; upload manually in GitHub -> Settings -> Social preview (the API does not expose it) |
| docs/assets/demo-poster.png | first frame of the 2026-11-28 demo loop (960x640): synthetic iPhone game view, wordmark and a 0.3.1 Windows launcher capture |
| docs/assets/demo.gif | 4-slide slideshow rebuilt 2026-11-28 (960x640, ~6 s loop): iPhone game view + Windows launcher -> three-platform launchers -> iOS 26/27 grouped Settings device captures -> Metal/no-CPU-JIT path; synthetic and headless captures only |
| docs/assets/screenshots/controls-*.png, layout-*.png, overlay-position.png, pause-virtual-controls.png, performance-overlay.png | 0.2.1 synthetic in-game / layout / overlay screenshots from out/sim-shots/20261125-0.2.1-final/ |
| docs/assets/screenshots/ios-settings-root.png, ios-localplay-v2.png, ios-localplay-room-v2.png, ios-debug-v2.png | 0.6.1 device captures (iPhone10,3, iOS 16.7.16, 3ds2apple 0.6.1 0015-ui2 QA shell): the Settings root (with Local Play and Skin management), the Local Play page (Current room, Create a room, Nearby rooms, local-network permission), a Local Play current room (Joined 1/8, this device is the relay) and the Debug page (no diagnostics export) — Simplified Chinese system UI, app pages only. Downscaled to 800 px wide and palette-quantised. No game data. The 0.3.1 iOS Settings captures (old Settings root, System and Layout) were retired for 0.6.1. |
| docs/assets/screenshots/windows-launcher-library-empty-en.png, -zh.png, windows-launcher-library-en.png | 0.3.1 Windows launcher (official `3ds2apple-0.3.1-windows-x64.zip`) under Wine + Xvfb with the developer `--ui-smoke` mode, light theme, deterministic synthetic fixtures (Example Game / Second Example). Downscaled/quantised; no ROM or game data. |
| docs/assets/screenshots/macos-launcher-library-empty-dark-en.png, -light-en.png, macos-launcher-settings-dark-en.png | 0.3.1 macOS launcher (official `3ds2apple-0.3.1-macos-universal.zip`) headless SwiftUI SnapshotRenderer (`--screenshot-dir ... --mock`), downscaled to 1180 px and palette-quantised. The amber MOCK / DRY RUN badge is part of the headless fixture. Library/Deploy mock frames that embed commercial titles were excluded. |
| docs/assets/screenshots/launcher-linux-library-en.png, -zh.png | 0.3.1 Linux launcher (published Linux `tar.gz`) headless `--ui-smoke` capture under Xvfb, isolated HOME and relative workspace; the bottom 44 px status strip was cropped (headless run has no device/sign-in). Synthetic demo entries only. |
| docs/assets/readme-icon.png | original 3ds2apple app icon (project-owned, 1024x1024) |
| docs/assets/logo-*.png, favicon*, apple-touch-icon.png | project-owned app icon variants |

Captions and alt text state the capture generation (0.2.1 synthetic or 0.3.1 current) and mark
headless mock captures as such.

## Why the images are synthetic

The iOS in-game screenshots are Simulator captures of the app's preview test harness, not a game:
the two "screens" are flat blue and purple grids labelled **TOP 400x240** and **BOTTOM 320x240**,
with the control overlay, in-game menu and Settings UI. No ROM is loaded and no game data is
rendered. The 0.6.1 captures are real device screenshots of the Settings root, Local Play and Debug pages
(no game is loaded; the app's game library and in-game screens are deliberately not published
because they would show the test game's cover art or picture). The launcher screenshots show the launchers' built-in synthetic demo
entries or an empty library, never a real game.

## How the media was produced

- Pillow (Python) composition, Lanczos resizing, rounded cards, shadows, captions and Open
  Graph artwork for the 0.2.1 media set.
- demo.gif: 960x640, 4 slides, per-slide captions, 128-colour palette, ~6 s loop (~370 KB);
  hero/OG/social-preview are Pillow composites of the compliant captures above, exported as
  8-bit PNG (no game imagery, no version-stamped copy).
- New 0.3.1 captures: Windows launcher via Wine/Xvfb `--ui-smoke`; macOS launcher via the
  headless SnapshotRenderer; iOS Settings via device screenshots; Linux launcher via Xvfb
  `--ui-smoke`. They are downscaled and palette-quantised to keep the committed media set small.
- No CDN, no external font, no tracker: system fonts only for the site.

## Licence and press use

The app icon and these composite images are (c) 2026 3ds2apple contributors and covered by the
repository's licence: GPL-3.0-or-later from 0.6.1 (0.6.0 and earlier: Apache-2.0; text at
`licenses/Apache-2.0.txt`). The `docs/press/media-kit.zip` in this repository is the 0.6.1 media
kit, updated under GPL-3.0-or-later; the v0.6.0 kit remains in the immutable v0.6.0 tag and
release. Press and reviewers may reuse them unmodified with credit to "3ds2apple (HFYKratos)" and
must not imply endorsement by the project or by Nintendo.

## Not included

No Nintendo ROMs, decryption keys, BIOS, system files, fonts or game assets; no gameplay
screenshots; no generated C; no signed IPA; no commercial game names. 3ds2apple is not
affiliated with, endorsed by or sponsored by Nintendo.
