# Media credits and provenance

All screenshots, marketing artwork and logos on this site, in the press kit and in the READMEs are **project-owned media, captures of the project's own launchers, or device captures of the app's own Settings / Layout / Local Play / Gamepad / Skin management / Other / About pages**. No commercial game names, icons, artwork, gameplay frames or real title IDs appear; no device owner names, user names, Apple IDs, Team IDs, certificate counts, UDIDs or account details are published. The game-free, synthetic-fixture and masked items below were audited before publication.

For 0.6.3 (released 2026-12-21) the media set was refreshed: 0.6.3 iOS captures replace the 0.6.2 iOS set; the Windows 0.6.2 empty-library and Settings safe-crop captures and macOS 0.6.2 empty-library frames are retained with explicit 0.6.2 labels, and the Linux 0.6.1 safe captures are retained with an explicit 0.6.1 label. The old 0.6.2 iOS images were retired and removed. The hero, OG and social-preview composites were rebuilt on 2026-12-21 from the 0.6.3 iPhone captures and the retained launcher captures. The full published screenshot set is **24 images** (12 iOS 0.6.3, 4 Windows 0.6.2, 2 macOS 0.6.2, 6 Linux 0.6.1).

## Current files → source

| Committed file(s) | Source / provenance |
|---|---|
| `docs/assets/screenshots/ios-settings-root-0.6.3.png`, `ios-settings-layout-0.6.3.png`, `ios-settings-layout-hybrid-0.6.3.png`, `ios-settings-localplay-0.6.3.png`, `ios-settings-localplay-room-0.6.3.png`, `ios-settings-gamepad-0.6.3.png`, `ios-settings-gamepad-reset-0.6.3.png`, `ios-settings-skins-0.6.3.png`, `ios-settings-other-0.6.3.png`, `ios-settings-about-0.6.3.png` | 0.6.3 device captures (QA set 2026-12-21, physical iPhone, iOS 16.7.16, light appearance, Simplified Chinese UI, 800×1732 after downscale from 1125×2436); no game loaded. Layout shows the new **Large screen proportion** row; the Hybrid image shows the Hybrid selection with the new proportion hint. Local Play room image: member nickname masked by QA; Other and About show **version 0.6.3 · build 1** / package version 0.6.3 and legal links (About bottom legal text is not published). Evidence: `verification-0.6.3/screenshots-0.6.3/ios/`. |
| `docs/assets/screenshots/ios-settings-controls-0.6.3.png`, `ios-settings-controls-reset-0.6.3.png` | 0.6.3 in-game Virtual control options sheet (gear → Virtual control options); QA cropped the sheet to remove the game prompt (800×1170); the second shows the lower portion with Edit layout and Reset virtual controls. Evidence: `verification-0.6.3/screenshots-0.6.3/ios/`. |
| `docs/assets/screenshots/windows-launcher-library-empty-en-0.6.2.png`, `windows-launcher-library-empty-zh-0.6.2.png` | **0.6.2** Windows empty-library captures (software-rendered env-gated build variant; 1120×781; 0 games, no paths/IDs); retained and labelled 0.6.2. Evidence: `verification-0.6.2/screenshots-062/windows-062/`. |
| `docs/assets/screenshots/windows-launcher-settings-updates-language-en-0.6.2.png`, `windows-launcher-settings-updates-language-zh-0.6.2.png` | **0.6.2** Windows Settings safe crops (software-rendered env-gated build variant; 568×550 EN / 568×534 zh-Hans), losslessly cropped from the internal Windows settings captures `windows-settings-{en,zh}.png` (1120×781). Each crop keeps the close button, the complete **Launcher updates** and **Language** cards and the cut-off Logs & diagnostics heading; it excludes the left column (Apple ID & signing, Device & connection, Advanced build settings), the Logs path rows and the bottom status bar, so no paths, usernames, device/account details, tool errors or red status are shown. The EN image's Language description contains the literal language name `简体中文` as part of its English UI text (the same wording as the Linux 0.6.1 EN safe crop), not a fallback. Evidence: `verification-0.6.2/post-release-062/public-materials-062/` (crop script and coordinates, source/output SHA-256, visual and safety audit). |
| `docs/assets/screenshots/macos-launcher-library-empty-light-en-0.6.2.png`, `macos-launcher-library-empty-dark-en-0.6.2.png` | **0.6.2** macOS empty-library headless SnapshotRenderer frames (safe fixture; `MOCK / DRY RUN` badge; 0 games; 2360×1320 downscaled to 1180×660); retained and labelled 0.6.2. Other safe-18 frames, including full settings/library/deploy screens, are not published because they contain placeholder Team ID/certificate-count text or synthetic device details. Evidence: `verification-0.6.2/screenshots-062/macos-safe-18/`. |
| `docs/assets/screenshots/launcher-linux-library-demo-en-0.6.1.png`, `launcher-linux-library-demo-zh-0.6.1.png` | **0.6.1** Linux launcher `--ui-smoke` capture of the synthetic fixture library (Example Game / Second Example / Third Example; synthetic IDs and fixture paths only); retained and labelled 0.6.1. |
| `docs/assets/screenshots/launcher-linux-settings-updates-language-en-0.6.1.png`, `launcher-linux-settings-updates-language-zh-0.6.1.png` | **0.6.1** safe crops of the Linux launcher settings showing only **Launcher updates** and **Language**; no device/account/log-path details; retained and labelled 0.6.1. |
| `docs/assets/screenshots/launcher-linux-library-empty-en-0.6.1.png`, `launcher-linux-library-empty-zh-0.6.1.png` | **0.6.1** Linux launcher empty-library `--ui-smoke` captures (0 entries, no paths/IDs); retained and labelled 0.6.1. |
| `docs/assets/hero.png` (1600×900), `og.png` (1200×630), `social-preview.png` (1280×640) | Rebuilt 2026-12-21 from the safe captures: 0.6.3 iPhone Settings root and Layout device captures, the Windows 0.6.2 empty-library capture and the macOS 0.6.2 empty-library light capture; dark grid, project-owned wordmark. Captions state “no game data”. |
| `docs/assets/readme-icon.png`, `icon.png`, `logo-512.png`, `logo-256.png`, `logo-128.png`, `favicon.svg`, `favicon-32.png`, `apple-touch-icon.png` | project-owned app icon variants |

## Retired or not published in the 0.6.3 refresh

| File(s) / set | Reason |
|---|---|
| 0.6.2 iOS set (12): `ios-settings-*-0.6.2.png` | Replaced by the 0.6.3 iOS captures; removed rather than mixed as 0.6.3. The 0.6.2 release snapshot is kept in the internal evidence. |
| 0.6.3 optional extra captures (`layout-bottom`, `layout-hybrid-bottom`, `about-bottom`, `08b-controls-bottom`) | Optional QA evidence only; the public 12-image set uses the main Layout/Hybrid/About/Controls captures. |
| 0.6.1 iOS set and 0.6.1 macOS set | Replaced earlier; not republished. |
| Windows raw settings originals (`windows-settings-en.png`, `windows-settings-zh.png`) | Not published as full screenshots: the left column shows a Device & connection error, the Logs sections show machine-specific paths and the status bar shows Not ready. Only the lossless Launcher updates + Language safe crops listed above are published. |
| Windows Deploy and fixture captures (`windows-deploy-*`, `windows-library-example-game-*`) | Not published. The Deploy originals show missing USB devices, missing-tool warnings and a red Not ready state; their paths are relative, such as `Bin/…`, and contain no machine-specific drive paths. The example-game fixture originals contain dev-fixture details, including machine-specific fixture paths and synthetic fixture IDs. No Deploy image is published. |
| macOS safe-18 full library/deploy/settings frames | Contain placeholder account/team/certificate text, synthetic device names or fixture paths; not published. |
| 0.6.1 About/Other dark captures and old 0.2.1/0.3.1 synthetic previews | Not published / retired earlier. |

## Why the images are safe

- 0.6.3 iOS images are screenshots of the app's own UI with no game loaded and no skin gallery opened: Settings root, Layout (with the new Large screen proportion row), Hybrid selection, Local Play, Virtual control options (game prompt cropped out), Gamepad, Skin management (the row page, not the skin gallery), Other and About. They show app UI, generic device/OS/version rows, storage totals and legal links only; no ROM data, game art, game names, real title IDs, save thumbnails, device owner name, user name (Local Play member masked), Apple ID, Team ID, UDID, serial number, certificate count or machine path.
- Windows captures are software-rendered 0.6.2 images: the two empty-library frames plus the two Settings safe crops (Launcher updates + Language cards only; no paths, IDs, usernames, device/account details, tool errors or red status). Raw Windows settings/deploy originals are not published.
- macOS captures are 0.6.2 empty-library headless-mock frames (`MOCK / DRY RUN`, 0 games); full settings/library/deploy frames are excluded.
- Linux 0.6.1 captures are empty libraries, Launcher updates/Language safe crops, or the synthetic Example Game fixture; labelled 0.6.1.
- The marketing artwork is composed only from those safe captures plus the project icon and wordmark; captions state “no game data”.
- The QA raw capture folder (`_raw-ios-capture/`) is private and not included: it contains the unmasked Local Play nickname and the uncropped controls screenshot with a game prompt.

## Production

- iOS: QA captures on a physical iPhone (0.6.3 build 1, iOS 16.7.16, light, Simplified Chinese UI); 1125×2436 originals, 800-px-wide PNGs used for the site/kit; the controls images are 800×1170 sheet crops. Evidence: `verification-0.6.3/screenshots-0.6.3/ios/`.
- Launchers: Windows 0.6.2 empty-library and safe-cropped Settings captures (software-rendered variant, env-gated; the safe crops are integer-pixel lossless crops with no redraw or text edits); macOS 0.6.2 empty-library SnapshotRenderer frames (downscaled 1180×660); Linux 0.6.1 safe `--ui-smoke` captures — all retained and labelled.
- Marketing: Pillow composite (dark grid, Noto Sans wordmark, rounded device/card frames) from the captures above; generated 2026-12-21.
- No CDN, no external font, no tracker: system fonts only for the site.

## Licence and press use

The app icon, screenshots and composite images are © 2026 3ds2apple contributors and covered by the repository licence: GPL-3.0-or-later from 0.6.1 (0.6.0 and earlier Apache-2.0; text at `licenses/Apache-2.0.txt`). Press and reviewers may reuse them unmodified with credit to “3ds2apple (HFYKratos)” and without implying endorsement; do not edit the images to add game art, commercial game names, device owner names or account details.

## Not included

No Nintendo ROMs, decryption keys, BIOS, system files, fonts or game assets; no gameplay screenshots; no generated C; no signed IPA; no commercial game names, device owner names or account details. 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo.
