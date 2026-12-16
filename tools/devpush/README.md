# devpush - 3ds2apple device bridge (Rust)

A small CLI that talks to an iPhone/iPad through Apple usbmuxd (USB or Wi-Fi):

- list connected devices (name/model/iOS version/transport)
- install / uninstall a signed IPA through installation_proxy
- read Info.plist attributes of an installed app (the JSON `keys` map includes
  `CFBundleShortVersionString`, `CFBundleVersion` and the shell's
  `ThreeDS2ApplePackageVersion`, which the Windows launcher uses to decide whether an
  overwrite install is needed)
- open an app's container with house_arrest (VendContainer) + AFC and
  put / get / ls / stat / mkdir / rm / put-tar, with progress events and a
  90-second stall watchdog

It is the device side of the launcher-first architecture; the Windows and macOS
launchers sign/install with official Impactor/plumesign or Xcode and call this
binary for container pushes. The launcher flow is documented in the root README;
this file is the devpush contract/quickstart.

## Data-only policy (3ds2apple flow)

The bridge can move any container file, but the launcher flow only pushes user
data: `Documents/Games/<TITLEID>/{GameRom.cci, GameInfo.json}`. Per-game
executable code (`GamePack.dylib`) and `GameCatalog.json` are embedded in the
signed shell IPA by the launcher/build step and must never be copied into
Documents - iOS dyld refuses unsigned code. Launchers push ROM first and GameInfo.json last; executable code is out of
scope here.

The Windows launcher also tolerates **orphaned game data**: a `Documents/Games/<TITLEID>`
directory whose game is no longer in the launcher library. The bridge must keep
listing/statting such data but never delete it; the launcher shows the orphaned games,
blocks an overwrite app install unless the user explicitly confirms, and keeps no app
entry for them (GameRom/saves stay in Documents).

## Build and test (host-side; no device required)

    cargo build --release --manifest-path tools/devpush/Cargo.toml
    cargo test --manifest-path tools/devpush/Cargo.toml

The binary is `tools/devpush/target/release/devpush` (Windows: `devpush.exe`).
Dependencies: `idevice` (MIT, pinned to the v0.1.68 release; official Impactor
v2.7.3 pins an older revision internally, the protocol is unchanged), tokio, plist, clap, serde, sha2. See THIRD_PARTY.md.

The unit/integration tests cover the tar stream, stall watchdog, NDJSON/exit-code
contract and a full mock-device roundtrip; they do not need an iPhone.

## Mock backend (CI / launcher dry-run)

    devpush --mock-dir /tmp/devpush-mock --json devices
    devpush --mock-dir /tmp/devpush-mock --json install --ipa Shell.ipa --bundle-id com.kratos.3ds2apple
    devpush --mock-dir /tmp/devpush-mock --json put --bundle-id com.kratos.3ds2apple \
        --local GameRom.cci --remote Documents/Games/0004000000055D00/GameRom.cci

The mock keeps `state.json` (devices + installed apps) and maps container paths to
`containers/<bundleId>/` and `documents/<bundleId>/` under the mock root. Same JSON
contract and exit codes as a real device.

Mock installs also merge optional `<mock>/install-attrs.json` into the app-attr `keys`
map, so launcher tests can simulate an installed shell version without an iPhone:

    echo '{"ThreeDS2ApplePackageVersion":"0.1.6-beta2","CFBundleVersion":"7"}' \
        > /tmp/devpush-mock/install-attrs.json

## Environment variables

| Variable | Meaning |
|---|---|
| `USBMUXD_SOCKET_ADDRESS` | usbmuxd address: host:port or a Unix socket path (default: local usbmuxd) |
| `DEVPUSH_MOCK_DIR` | enable the filesystem mock backend |
| `DEVPUSH_STALL_SECONDS` | stall watchdog timeout (default 90, 0 disables) |
| `DEVPUSH_PROGRESS_MS` | progress event interval (default 1000 ms) |

## Real-device manual test (agents have no device)

1. Connect the iPhone/iPad by USB, unlock it and tap Trust; enable Developer Mode on iOS 16+.
2. `devpush devices --json` must list the UDID with `paired: true`.
3. Install the base shell IPA with Impactor/plumesign (Windows) or Xcode/devicectl (macOS).
4. `devpush app-attr --bundle-id com.kratos.3ds2apple --json` must report `installed: true`.
5. Push a file with `devpush put ...`, verify with `devpush stat/ls`, pull it back with `devpush get` and compare sha256.
6. Kill the USB connection during a large put: the command must exit 6 with `stall_timeout` after the timeout, not hang.
7. `devpush put-tar --manifest ...` then `devpush tar-ok ...` must print `ok: true`.

## License

GPL-3.0-or-later from 0.6.1, same as the repository (0.6.0 and earlier releases
were Apache-2.0; see LICENSE and THIRD_PARTY_LICENSES.md). The service usage
pattern (house_arrest VendContainer + AFC, installation_proxy) follows S2Arm's
s2a-devpush (Apache-2.0); the idevice dependency is MIT. See NOTICE. No Apple ID
handling, no custom signing.
