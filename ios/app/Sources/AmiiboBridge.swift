//
//  AmiiboBridge.swift
//  3ds2apple
//
//  The C ABI side of the in-game Amiibo page. The app copies the
//  picked .bin into Documents/Amiibo and points the runtime at it; the runtime
//  reads the dump into memory and serves it as an amiibo tag. Calls can be made
//  while a game runs (gpu patch: the next scan/tag read sees the change).
//  Returning -1 leaves the previous amiibo (or none) in place; the reason is in
//  zk_last_error() on the calling thread.
//
//  Contract (ios/ZakuroBridge.h):
//    int32_t zk_set_amiibo_path(const char *path);
//    int32_t zk_clear_amiibo(void);
//    int32_t zk_amiibo_read_only(void);   // 1 = encrypted retail dump without keys
//    const char *zk_amiibo_status(void);   // JSON snapshot, "{}" when nothing is loaded
//    int32_t zk_amiibo_format(void);       // format + write back; -1 on failure/read-only
//    int32_t zk_amiibo_set_keys_path(const char *path); // 0.6.5 user keys (160 B
//                                         // amiitool key_retail.bin); -1 + error
//    int32_t zk_amiibo_clear_keys(void);   // remove keys; 0
//  zk_amiibo_status() always returns an object: with no tag loaded it carries
//  {loaded:false, keys_loaded, encrypted_rw, keys_error}; with a tag it also
//  has the 0.6.4 fields and keys_*; mode adds "retail-encrypted" with keys.
//  (zk_amiibo_restore() exists in the runtime but the app restores from its file
//   backup and reloads with zk_set_amiibo_path, so it does not wrap it.)
//

import Foundation

enum AmiiboBridge {
    /// Points the runtime at one amiibo dump file; nil on success.
    static func setPath(_ path: String) -> String? {
        let result = path.withCString { pointer in
            zk_set_amiibo_path(pointer)
        }
        return result == 0 ? nil : lastErrorMessage()
    }

    /// Removes the active amiibo from the runtime; nil on success.
    static func clear() -> String? {
        zk_clear_amiibo() == 0 ? nil : lastErrorMessage()
    }

    /// Whether the loaded tag is read-only (an encrypted retail dump served in
    /// generic mode without keys: game writes stay in memory and are not saved).
    static func readOnly() -> Bool {
        zk_amiibo_read_only() != 0
    }

    /// The runtime's `zk_amiibo_status()` JSON snapshot ("{}" when nothing is
    /// loaded or the buffer is empty). The app parses it tolerantly for the
    /// Amiibo page's info card and the diagnostics report.
    static func statusJSON() -> String {
        guard let pointer = zk_amiibo_status() else { return "{}" }
        let text = String(cString: pointer)
        return text.isEmpty ? "{}" : text
    }

    /// Formats the loaded tag through the runtime (clear its application area
    /// and owner/name settings, write the cleared dump back); nil on success,
    /// the runtime's reason otherwise (read-only tags are refused).
    static func format() -> String? {
        zk_amiibo_format() == 0 ? nil : lastErrorMessage()
    }

    /// Loads the user's 160-byte amiitool retail key file (validated by the
    /// runtime); nil on success, the runtime's reason otherwise. A failure
    /// keeps the previous keys and tag untouched.
    static func setKeysPath(_ path: String) -> String? {
        let result = path.withCString { pointer in
            zk_amiibo_set_keys_path(pointer)
        }
        return result == 0 ? nil : lastErrorMessage()
    }

    /// Removes the runtime keys (the current encrypted tag falls back to the
    /// read-only generic mode); nil on success.
    static func clearKeys() -> String? {
        zk_amiibo_clear_keys() == 0 ? nil : lastErrorMessage()
    }

    /// zk_last_error() on the calling thread, copied immediately.
    private static func lastErrorMessage() -> String {
        guard let pointer = zk_last_error() else {
            return L10n.tr("the runtime did not explain")
        }
        let text = String(cString: pointer)
        return text.isEmpty ? L10n.tr("the runtime did not explain") : text
    }
}
