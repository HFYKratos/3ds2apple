# Media credits and provenance

All screenshots, marketing artwork and logos on this site, in the press kit and in the READMEs are **project-owned media, captures of the project's own launchers, or device captures of the app's own Settings / Local Play / Debug pages**. No commercial game screenshots, logos, box art, ROM data, save data, game assets, device owner names, Apple ID/Team ID details or commercial game names appear anywhere, and no commercial game name is used in a filename, caption or alt text.

For 0.6.1 (released 2026-12-17) the media set was refreshed. The old 0.2.1 synthetic previews (in-game controls, layouts, overlay) and the 0.3.1 launcher captures were **retired and removed**, and the 0.6.1 iOS Settings set was re-captured in light appearance including About and Other. The Windows 0.6.1 capture is not published (pending the rebuilt launcher capture); the macOS and Linux launcher captures are empty-library runs, safe Launcher updates / Language crops, or Linux synthetic Example Game / Second Example entries.

## Current files → source

| Committed file | Built from |
|---|---|
| `docs/assets/screenshots/ios-settings-root-0.6.1.png`, `ios-settings-general-0.6.1.png`, `ios-settings-graphics-0.6.1.png`, `ios-settings-layout-0.6.1.png`, `ios-settings-performance-overlay-0.6.1.png`, `ios-settings-skins-empty-0.6.1.png`, `ios-settings-about-0.6.1.png`, `ios-settings-other-0.6.1.png` | 0.6.1 device captures on iPhone X (iPhone10,3, iOS 16.7.16, 3ds2apple 0.6.1, light appearance, Simplified Chinese system UI) taken 2026-12-17; source set `verification-0.6.1/screenshots-0.6.1/iphone-x/` (800 px downscales + originals + accessibility-tree sources + capture log); no game data, no game names, no account/device-owner/UDID details |
| `docs/assets/screenshots/ios-localplay-v2.png`, `ios-localplay-room-v2.png`, `ios-debug-v2.png` | 0.6.1 device captures from the 2026-12-16 QA set (Local Play page, Local Play current room, Debug; iPhone X, iOS 16.7.16, Simplified Chinese UI); no game data, no diagnostics export, no account/device-owner details |
| `docs/assets/screenshots/macos-launcher-library-empty-light-en-0.6.1.png`, `macos-launcher-library-empty-dark-en-0.6.1.png` | 0.6.1 macOS launcher headless SnapshotRenderer empty-library captures (`MOCK / DRY RUN` fixture, 0 games; 2360×1320 → 1180×660, palette-quantised); no game entries or account/device-owner details |
| `docs/assets/screenshots/macos-launcher-settings-updates-language-light-en-0.6.1.png`, `...-dark-en-0.6.1.png` | Safe crops of the 0.6.1 macOS launcher Settings window showing only **Launcher updates** (current version 0.6.1) and **Language** (1154×891); device name, Apple ID certificate/profile counts, Team ID and logs are outside the crop and are not published |
| `docs/assets/screenshots/launcher-linux-library-demo-en-0.6.1.png`, `launcher-linux-library-demo-zh-0.6.1.png` | 0.6.1 Linux launcher `--ui-smoke` captures of the **synthetic** fixture library (Example Game / Second Example; synthetic title IDs `0004000000055E00` / `000400000011C500` and `/tmp/3ds2apple-ui-fixture` paths); no commercial game names, device owner names, certificates or account details; bottom 44 px status strip cropped |
| `docs/assets/screenshots/launcher-linux-settings-updates-language-en-0.6.1.png`, `...-zh-0.6.1.png` | Safe crops of the 0.6.1 Linux launcher `--ui-smoke` Settings view showing only **Launcher updates** and **Language** (588×612); no device/account/log-path details |
| `docs/assets/screenshots/launcher-linux-library-empty-en-0.6.1.png`, `launcher-linux-library-empty-zh-0.6.1.png` | 0.6.1 Linux launcher `--ui-smoke` empty-library captures (1240×776; bottom status strip cropped); no entries, paths or IDs |
| `docs/assets/hero.png` (1600×900), `og.png` (1200×630), `social-preview.png` (1280×640) | Rebuilt 2026-12-17 from the 0.6.1 safe captures: iPhone Settings root and Local Play device captures, plus the empty-library macOS capture; dark grid, project-owned wordmark/icon, caption “no game data”; no game entries, commercial names or device-owner/account details |
| `docs/assets/readme-icon.png`, `icon.png`, `logo-512.png`, `logo-256.png`, `logo-128.png`, `favicon.svg`, `favicon-32.png`, `apple-touch-icon.png` | project-owned app icon variants |

## Retired or not published in the 0.6.1 refresh

| File(s) | Reason |
|---|---|
| `docs/assets/screenshots/layout-large.png`, `layout-side.png`, `layout-hybrid.png`, `controls-visibility.png`, `controls-size.png`, `controls-hidden.png`, `overlay-position.png`, `performance-overlay.png`, `pause-virtual-controls.png` | 0.2.1 synthetic Simulator previews; the pages now use 0.6.1 Settings/Layout/Graphics/Performance-overlay device captures |
| `docs/assets/screenshots/windows-launcher-*.png`, `macos-launcher-library-empty-*.png`, `macos-launcher-settings-dark-en.png`, `launcher-linux-library-*.png` | 0.3.1 launcher captures / headless mock frames; replaced by the 0.6.1 macOS/Linux captures above (Windows 0.6.1 pending) |
| `docs/assets/screenshots/ios-settings-root.png` | Replaced by the 2026-12-17 0.6.1 light root capture (`ios-settings-root-0.6.1.png`); the 0.3.1 iOS Settings captures were retired earlier |
| `docs/assets/portrait.png`, `landscape.png`, `demo.gif`, `demo-poster.png` | 0.2.1/0.3.1-era synthetic preview and demo loop; removed, and the hero now uses the 0.6.1 marketing composite |
| 0.6.1 iOS dark-appearance Settings captures (QA `iphone-x/dark/`) | Not published: the public set uses the light captures; About/Other are published from the light set, Local Play/Debug retain the earlier 0.6.1 device captures |
| macOS full 0.6.1 library/deploy/settings captures, Linux full library/settings captures | They contain commercial game names, a personal device name, Apple ID certificate/profile counts, Team ID, real title IDs or log/device paths; they are **not published** and are excluded from the public evidence set |

## Why the images are safe

- The iOS images are screenshots of the app's own Settings, Local Play and Debug pages with no game loaded. They show app UI, status bar and storage totals only; no ROM data, game art, game names, save thumbnails, device owner name, Apple ID, UDID or serial number appears. The About page shows version 0.6.1 build 1 plus licence/GPL/third-party/platform-notice links; Other shows storage totals (installed games, saves, logs, skins), device model (iPhone), iOS 16.7.16, app version/build and language, with no username, game names or identifiers.
- macOS captures are either empty libraries or a crop restricted to Launcher updates + Language; the `MOCK / DRY RUN` badge is part of the headless fixture. Device name, Apple ID/Team ID/certificate counts and logs are outside the published frames.
- Linux captures are empty libraries, Launcher updates + Language crops, or the **synthetic** Example Game / Second Example fixture (synthetic IDs and fixture paths only). No commercial names or account/device-owner details appear.
- The marketing artwork is composed only from those safe captures plus the project icon and wordmark; captions state “no game data”.
- No ROMs, decryption keys, BIOS, fonts, game assets, signed IPAs, generated C or gameplay screenshots are included.

## Production

- iOS: QA captures on iPhone X (0.6.1); 800 px wide, palette-quantised PNGs; sources and accessibility trees kept in `verification-0.6.1/screenshots-0.6.1/iphone-x/`.
- Launchers: official 0.6.1 release assets; macOS headless SnapshotRenderer (mock/empty + settings crop), Linux `--ui-smoke` (fixture library, empty, settings crops); cropped/downscaled and palette-quantised.
- Marketing: Pillow composite (dark grid, Noto Sans wordmark, rounded device/card frames) from the captures above; generated 2026-12-17.
- No CDN, no external font, no tracker: system fonts only for the site.

## Licence and press use

The app icon, screenshots and composite images are © 2026 3ds2apple contributors and covered by the repository licence: GPL-3.0-or-later from 0.6.1 (0.6.0 and earlier Apache-2.0; text at `licenses/Apache-2.0.txt`). Press and reviewers may reuse them unmodified with credit to “3ds2apple (HFYKratos)” and must not imply endorsement by the project or by Nintendo.

## Not included

No Nintendo ROMs, decryption keys, BIOS, system files, fonts or game assets; no gameplay screenshots; no generated C; no signed IPA; no commercial game names, device owner names or account details. 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo.
