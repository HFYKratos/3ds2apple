//! Portable .32a build packages: manifest v1/v2, export, import and listing.
//!
//! A .32a file is a ZIP container (see builder/core/src/zip.rs) holding the AOT
//! build of one game together with the game data the user chose to include.
//! Root entries of the container:
//!
//! - manifest.json: schema v1 or v2, the single source of truth (first entry)
//! - GamePack-<TITLEID>.dylib: the real arm64 Mach-O GamePack
//! - GameInfo.json: the package manifest as it was exported
//! - cover.png: optional SMDH cover (present when exported)
//! - GameRom.<ext>: optional user ROM copy (present when a ROM was found)
//! - update.cia: optional decrypted update CIA (schema v2)
//! - dlc/<DLC_TITLEID>.cia: optional decrypted DLC CIAs, data-only (schema v2)
//!
//! Schema v2 is a pure increment: it is written only when an update and/or DLC
//! payload is carried, and a writer without payloads keeps writing v1 so older
//! launchers/CLIs can still read that package. Readers accept v1 and v2.
//! The update entry is bound to the AOT GamePack by `update.aotPackSha256`,
//! which must equal `pack.sha256`: the update data is the update the GamePack
//! was compiled from. DLC is data-only and is never compiled; it is only
//! validated (title family, decryption, size/hash) and stored.
//!
//! The format is user data, not repository content: a .32a can contain a user's
//! ROM and game data, so it lives in the gitignored workspace builds directory
//! and must never be committed or uploaded. This module is the single schema
//! writer; the Windows and macOS launchers only orchestrate the CLI and show the
//! paths.
//!
//! Export is atomic (temporary file then rename) and refuses a package that
//! cannot fit the ZIP32 container (4 GiB) before writing anything. Import
//! validates the ZIP structure, manifest schema/version, title ID, pack SHA256 +
//! Mach-O magic, GameInfo.json hash/shape and every optional payload hash before
//! installing anything into packages/<TITLE_ID>/. An existing package is only
//! replaced when the caller passes --replace; unrelated files are never deleted
//! and a failed replacement restores the previous managed files.

use std::collections::BTreeSet;
use std::io::{BufReader, BufWriter, Read, Write};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use builder_core::hash::{sha256_file, sha256_hex, HashingWriter};
use builder_core::zip::{ZipArchive, ZipCompression, ZipWriter};

use crate::error::{PackError, Result};
use crate::gameinfo::{
    self, GameInfo, PackFile, PackFormat, COVER_FILE, GAME_INFO_FILE, GAME_PACK_FILE, GAME_ROM_EXTENSIONS,
};
use crate::queue::{Queue, QueueEntry, QueueState};
use crate::rom::{self, DLC_TITLE_PREFIX, UPDATE_TITLE_PREFIX};
use crate::{plan, GAMEPACK_ABI_VERSION};

/// Compression policy for the game-data entries inside a .32a.
///
/// A user ROM (a .cci/.3ds/.cia), a decrypted update CIA and a decrypted DLC CIA
/// are already compressed; level-1 deflate cuts the export CPU a lot while
/// keeping the container smaller than a stored copy. Measured on 303/459/714 MB
/// user ROMs: see /mnt/data/3ds2apple/perf-0.3.3/P0A-RESULTS.md.
const PAYLOAD_ENTRY_COMPRESSION: ZipCompression = ZipCompression::Fast;

/// Manifest format identifier written to every .32a.
pub const BUILD_FORMAT: &str = "3ds2apple-build";
/// Newest manifest schema version this module understands (schema v4 adds the
/// unified GamePack state/provenance and device-draft / F4b signing; v1/v2/v3
/// stay readable and are written byte-for-byte as before).
pub const BUILD_SCHEMA_VERSION: u32 = 4;
/// Schema version written when update/DLC payloads are carried without a
/// PC-free signature (v2 stays a pure payload increment over v1).
pub const PAYLOAD_SCHEMA_VERSION: u32 = 2;
/// Schema version written when the GamePack is signed for PC-free import.
pub const SIGNED_BUILD_SCHEMA_VERSION: u32 = 3;
/// Schema version written for unified v4 signed packages (PC-built or F4b) and
/// device drafts. v4 is an additive superset of v3.
pub const UNIFIED_BUILD_SCHEMA_VERSION: u32 = 4;
/// v4 manifest `state` values.
pub const STATE_SIGNED: &str = "signed";
pub const STATE_DRAFT: &str = "draft";
/// v4 signature `signer` values (informational; trust stays Tier-1 + AMFI).
pub const SIGNER_PC: &str = "pc";
pub const SIGNER_DEVICE: &str = "device";
/// Signature format identifier recorded in schema-v3 manifests.
pub const SIGNATURE_FORMAT: &str = "apple-codesign-cms";
/// Only Apple development signing (get-task-allow sideloaded app) is accepted
/// for PC-free imports; ad-hoc and distribution signatures are refused.
pub const SIGNATURE_KIND_DEVELOPMENT: &str = "apple-development";
/// Oldest manifest schema version still accepted (no update/DLC payloads).
pub const MIN_BUILD_SCHEMA_VERSION: u32 = 1;
/// File extension of a build package.
pub const BUILD_PACKAGE_EXTENSION: &str = "32a";
/// Manifest file name (first ZIP entry).
pub const MANIFEST_FILE: &str = "manifest.json";
/// Fixed entry name of the optional decrypted update CIA (schema v2).
pub const UPDATE_ENTRY_FILE: &str = "update.cia";
/// Directory of the optional decrypted DLC CIAs inside the package (schema v2).
pub const DLC_DIRECTORY: &str = "dlc";
/// Maximum number of DLC CIAs one package may carry (the runtime attaches at
/// most 64 files for one load; see ios/ZakuroBridge.h).
pub const MAX_DLC_FILES: usize = 64;
/// The largest value a ZIP32 field can store: the .32a writer supports no ZIP64,
/// so the whole archive and every entry must stay below 4 GiB.
pub const ZIP32_MAX_BYTES: u64 = u32::MAX as u64;
/// Directory below the pack CLI output root that holds exported .32a files.
pub const BUILDS_DIRECTORY: &str = "builds";
/// Maximum accepted manifest size (bytes) when reading a foreign archive.
pub const MAX_MANIFEST_BYTES: u64 = 1024 * 1024;
/// Maximum accepted cover size (bytes): an SMDH cover is a few KiB.
pub const MAX_COVER_BYTES: u64 = 8 * 1024 * 1024;
/// Pack format tag written into the manifest (real Mach-O GamePack).
pub const PACK_FORMAT_MACHO: &str = "gamepack-macho";

const GAME_PACK_PREFIX: &str = "GamePack-";

fn default_opt_level() -> String {
    "O2".to_string()
}

fn default_pack_format() -> String {
    PACK_FORMAT_MACHO.to_string()
}

fn default_pack_abi_version() -> u32 {
    GAMEPACK_ABI_VERSION
}

fn default_absent_rom() -> BuildRomRef {
    BuildRomRef {
        included: false,
        file: None,
        bytes: None,
        sha256: None,
    }
}

/// Compiler versions recorded by the launcher that produced the pack.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildToolchain {
    #[serde(default)]
    pub clang: String,
    #[serde(default)]
    pub llvm: String,
}

/// Codegen options the pack was built with (advanced build settings).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildOptions {
    #[serde(rename = "optLevel", default = "default_opt_level")]
    pub opt_level: String,
    #[serde(default)]
    pub lto: bool,
    #[serde(rename = "fastMath", default)]
    pub fast_math: bool,
}

impl Default for BuildOptions {
    fn default() -> Self {
        Self {
            opt_level: default_opt_level(),
            lto: false,
            fast_math: false,
        }
    }
}

impl BuildOptions {
    /// Validate the optimization level (one of O1/O2/O3/Oz).
    pub fn validate(&self) -> Result<()> {
        match self.opt_level.as_str() {
            "O1" | "O2" | "O3" | "Oz" => Ok(()),
            other => Err(PackError::invalid(format!(
                "buildOptions.optLevel must be O1, O2, O3 or Oz (got {other:?})"
            ))),
        }
    }

    /// Canonical short marker used in launcher build-cache keys.
    pub fn cache_marker(&self) -> String {
        format!(
            "opt={};lto={};fastmath={}",
            self.opt_level,
            if self.lto { 1 } else { 0 },
            if self.fast_math { 1 } else { 0 }
        )
    }
}

/// Pack reference inside the manifest.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BuildPackRef {
    pub file: String,
    pub bytes: u64,
    pub sha256: String,
    #[serde(default = "default_pack_format")]
    pub format: String,
    #[serde(rename = "abiVersion", default = "default_pack_abi_version")]
    pub abi_version: u32,
}

/// v4 provenance: where and how the GamePack was built. Informational only
/// (never used for trust); no secrets, no UDID, no absolute paths.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildProvenance {
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    /// `pc` or `device`.
    pub origin: String,
    /// Lower-case hex 16..=64; required for device, forbidden for pc.
    #[serde(rename = "jobId", default, skip_serializing_if = "Option::is_none")]
    pub job_id: Option<String>,
    /// 64 lower-case hex = unsigned draft dylib sha256; required for device,
    /// forbidden for pc.
    #[serde(rename = "draftId", default, skip_serializing_if = "Option::is_none")]
    pub draft_id: Option<String>,
    #[serde(rename = "builtBy")]
    pub built_by: ProvenanceBuiltBy,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub toolchain: Option<ProvenanceToolchain>,
    pub build: ProvenanceBuild,
    #[serde(rename = "sourceRom", default, skip_serializing_if = "Option::is_none")]
    pub source_rom: Option<ProvenanceSourceRom>,
    #[serde(rename = "deviceClass", default, skip_serializing_if = "Option::is_none")]
    pub device_class: Option<String>,
    #[serde(rename = "gameInfoSource", default, skip_serializing_if = "Option::is_none")]
    pub game_info_source: Option<String>,
    #[serde(rename = "durationMs", default, skip_serializing_if = "Option::is_none")]
    pub duration_ms: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProvenanceBuiltBy {
    pub name: String,
    pub version: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub revision: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProvenanceToolchain {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub recomp3ds: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub llvm: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub linker: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wrapper: Option<String>,
    #[serde(rename = "abiVersion", default, skip_serializing_if = "Option::is_none")]
    pub abi_version: Option<u32>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProvenanceBuild {
    #[serde(rename = "optLevel")]
    pub opt_level: String,
    #[serde(default)]
    pub lto: bool,
    #[serde(rename = "fastMath", default)]
    pub fast_math: bool,
    pub threads: u32,
    #[serde(default)]
    pub chunked: bool,
    #[serde(default)]
    pub resumed: bool,
    #[serde(rename = "linkMode")]
    pub link_mode: String,
    #[serde(rename = "workerStackMB", default, skip_serializing_if = "Option::is_none")]
    pub worker_stack_mb: Option<u32>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProvenanceSourceRom {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub bytes: u64,
    pub sha256: String,
}

/// PC-free signing block (manifest schema v3).
///
/// `pack.bytes`/`pack.sha256` describe the **signed** GamePack dylib; this
/// block records the signing identity and the pre-signing bytes so a device can
/// reject unsigned/ad-hoc/other-team packages and an auditor can see exactly
/// which build was signed. The values are produced by the launcher from the
/// actual signing identity/profile; the manifest itself is not a signature —
/// the device must verify the dylib's CMS signature and team before `dlopen`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildSignatureRef {
    /// Fixed `apple-codesign-cms`.
    pub format: String,
    /// Fixed `apple-development` (the sideloaded app and dylib are both signed
    /// with an Apple development certificate for the same team).
    pub kind: String,
    /// Apple Developer Team ID (10 upper-case letters/digits) the dylib is
    /// signed for; the device compares this with its own app team.
    #[serde(rename = "teamId")]
    pub team_id: String,
    /// Lower-case hex SHA-256 of the leaf code-signing certificate DER.
    pub certificate_sha256: String,
    /// Optional hex serial number of the leaf code-signing certificate.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub certificate_serial: Option<String>,
    /// Size of the unsigned GamePack dylib before signing.
    pub unsigned_bytes: u64,
    /// Lower-case hex SHA-256 of the unsigned GamePack dylib before signing.
    pub unsigned_sha256: String,
    /// v4: who ran the signature (`pc` or `device`); informational.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signer: Option<String>,
    /// v4: ISO-8601 UTC signing time; informational (CMS signingTime is separate).
    #[serde(rename = "signedAt", default, skip_serializing_if = "Option::is_none")]
    pub signed_at: Option<String>,
}

/// Bundled game data reference. When included is false every other field is absent.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BuildRomRef {
    pub included: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub file: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bytes: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sha256: Option<String>,
}

/// Identity of the decrypted update a GamePack was AOT-compiled from.
///
/// The launcher reads it from its library state (`UpdatePackageInfo`) and passes
/// it to `builds export --aot-update`; the pack CLI cross-checks it against the
/// update CIA it actually reads and refuses a mismatch. The manifest records the
/// same identity so importers can never pair the update data with another pack.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AotUpdateIdentity {
    /// Full update title id (`0004000E` high word + base game low 32 bits).
    pub title_id: String,
    /// Raw TMD title version of the update (1..=u16::MAX).
    pub version: u16,
    /// Lower-case hex SHA-256 of the update CIA the pack was built from.
    pub sha256: String,
}

impl AotUpdateIdentity {
    /// Validate the shape before it is compared with a real update CIA.
    pub fn validate(&self) -> Result<()> {
        let title = parse_title_id("aot update titleID", &self.title_id)?;
        if (title >> 32) & 0xFFFF_FFFF != UPDATE_TITLE_PREFIX {
            return Err(PackError::invalid(format!(
                "aot update titleID {} is not an update title (0004000E high word)",
                self.title_id
            )));
        }
        if self.version == 0 {
            return Err(PackError::invalid(
                "aot update version must be >= 1 (the GamePack was built from a real update)",
            ));
        }
        require_sha256("aot update sha256", &self.sha256)?;
        Ok(())
    }
}

/// The optional decrypted update CIA carried by a schema-v2 package.
///
/// The update is data that the runtime attaches next to the base game; its code
/// is not in this entry (the AOT GamePack already contains the compiled update
/// code). `aot_pack_sha256` binds the pair: it must equal `pack.sha256`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildUpdateRef {
    /// Always true; kept explicit for the manifest reader/launcher UI.
    #[serde(default = "default_included")]
    pub included: bool,
    /// Fixed entry name, `update.cia`.
    pub file: String,
    #[serde(rename = "titleID")]
    pub title_id: String,
    /// Raw TMD title version (e.g. 4224).
    pub version: u16,
    /// How many contents the TMD lists.
    pub content_count: u32,
    /// Size of the executable content 0 (the code the GamePack compiled).
    pub content_zero_bytes: u64,
    /// Size of the whole decrypted CIA.
    pub bytes: u64,
    /// Lower-case hex SHA-256 of the whole decrypted CIA.
    pub sha256: String,
    #[serde(rename = "aotPackSha256")]
    pub aot_pack_sha256: String,
}

fn default_included() -> bool {
    true
}

/// One optional decrypted DLC CIA carried by a schema-v2 package (data-only).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildDlcRef {
    /// Entry name, strictly `dlc/<DLC_TITLE_ID>.cia`.
    pub file: String,
    #[serde(rename = "titleID")]
    pub title_id: String,
    /// Raw TMD title version (DLC often ships version 0).
    pub version: u16,
    /// How many contents the TMD lists.
    pub content_count: u32,
    pub bytes: u64,
    /// Lower-case hex SHA-256 of the whole decrypted CIA.
    pub sha256: String,
}

/// Which launcher/host produced the package.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SourceLauncher {
    #[serde(default)]
    pub os: String,
    #[serde(default)]
    pub version: String,
}

impl SourceLauncher {
    fn is_empty(&self) -> bool {
        self.os.is_empty() && self.version.is_empty()
    }
}

/// Manifest v1 of a .32a build package.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildManifest {
    pub format: String,
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    /// v4: `signed` or `draft`; absent for v1/v2/v3.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub state: Option<String>,
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub display_name: String,
    pub product_code: String,
    #[serde(rename = "aotVersion")]
    pub aot_version: u32,
    #[serde(rename = "appVersion")]
    pub app_version: String,
    #[serde(rename = "builtAt")]
    pub built_at: String,
    pub platform: String,
    #[serde(default)]
    pub toolchain: BuildToolchain,
    #[serde(rename = "buildOptions", default)]
    pub build_options: BuildOptions,
    pub pack: BuildPackRef,
    /// PC-free signing metadata (schema v3 only); absent for v1/v2.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signature: Option<BuildSignatureRef>,
    /// v4 build provenance; required for v4, absent for v1/v2/v3.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub provenance: Option<BuildProvenance>,
    #[serde(rename = "gameInfoSha256")]
    pub game_info_sha256: String,
    #[serde(
        rename = "coverSha256",
        default,
        skip_serializing_if = "Option::is_none"
    )]
    pub cover_sha256: Option<String>,
    #[serde(default = "default_absent_rom")]
    pub rom: BuildRomRef,
    /// Optional decrypted update CIA (schema v2 only), bound to the AOT pack.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub update: Option<BuildUpdateRef>,
    /// Optional decrypted DLC CIAs (schema v2 only), sorted by DLC title id.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub dlc: Vec<BuildDlcRef>,
    #[serde(rename = "sourceLauncher", default, skip_serializing_if = "SourceLauncher::is_empty")]
    pub source_launcher: SourceLauncher,
}

fn is_hex_sha256(value: &str) -> bool {
    value.len() == 64
        && value
            .chars()
            .all(|character| character.is_ascii_hexdigit() && !character.is_ascii_uppercase())
}

fn require_sha256(field: &str, value: &str) -> Result<()> {
    if is_hex_sha256(value) {
        Ok(())
    } else {
        Err(PackError::invalid(format!(
            "{field} must be 64 lower-case hex digits (got {value:?})"
        )))
    }
}

fn validate_single_line(field: &str, value: &str, max_chars: usize) -> Result<()> {
    if value.trim().is_empty() {
        return Err(PackError::invalid(format!("{field} must not be empty")));
    }
    if value.chars().any(|character| character.is_control()) {
        return Err(PackError::invalid(format!(
            "{field} must not contain control characters"
        )));
    }
    if value.chars().count() > max_chars {
        return Err(PackError::invalid(format!(
            "{field} must be at most {max_chars} characters"
        )));
    }
    Ok(())
}

fn validate_printable_ascii(field: &str, value: &str, max_chars: usize) -> Result<()> {
    if value.chars().count() > max_chars {
        return Err(PackError::invalid(format!(
            "{field} must be at most {max_chars} characters"
        )));
    }
    if !value
        .chars()
        .all(|character| character.is_ascii_graphic() || character == ' ')
    {
        return Err(PackError::invalid(format!(
            "{field} must be printable ASCII (got {value:?})"
        )));
    }
    Ok(())
}

/// True for the ISO-8601 UTC timestamps this module writes (YYYY-MM-DDTHH:MM:SSZ).
pub fn is_iso8601_utc(value: &str) -> bool {
    let bytes = value.as_bytes();
    if bytes.len() != 20 || bytes[4] != b'-' || bytes[7] != b'-' || bytes[10] != b'T' {
        return false;
    }
    if bytes[13] != b':' || bytes[16] != b':' || bytes[19] != b'Z' {
        return false;
    }
    for index in [0_usize, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18] {
        if !bytes[index].is_ascii_digit() {
            return false;
        }
    }
    true
}

impl BuildManifest {
    /// Validate every field before writing or acting on the manifest.
    pub fn validate(&self) -> Result<()> {
        if self.format != BUILD_FORMAT {
            return Err(PackError::invalid(format!(
                "manifest format must be {BUILD_FORMAT:?} (got {:?})",
                self.format
            )));
        }
        if self.schema_version > BUILD_SCHEMA_VERSION {
            return Err(PackError::invalid(format!(
                "unsupported build manifest schemaVersion {} (this launcher understands up to {}); update 3ds2apple",
                self.schema_version, BUILD_SCHEMA_VERSION
            )));
        }
        if self.schema_version < MIN_BUILD_SCHEMA_VERSION {
            return Err(PackError::invalid(format!(
                "unsupported build manifest schemaVersion {} (expected {MIN_BUILD_SCHEMA_VERSION} or {BUILD_SCHEMA_VERSION})",
                self.schema_version
            )));
        }
        let canonical = rom::canonical_title_id(&self.title_id)?;
        if canonical != self.title_id {
            return Err(PackError::invalid(format!(
                "manifest titleID {} is not canonical (expected {})",
                self.title_id, canonical
            )));
        }
        validate_single_line("manifest displayName", &self.display_name, 120)?;
        validate_printable_ascii("manifest productCode", &self.product_code, 32)?;
        if self.aot_version < 1 {
            return Err(PackError::invalid(format!(
                "manifest aotVersion must be >= 1 (got {})",
                self.aot_version
            )));
        }
        validate_printable_ascii("manifest appVersion", &self.app_version, 64)?;
        if self.app_version.trim().is_empty() {
            return Err(PackError::invalid("manifest appVersion must not be empty"));
        }
        if !is_iso8601_utc(&self.built_at) {
            return Err(PackError::invalid(format!(
                "manifest builtAt must be an ISO-8601 UTC timestamp like 2026-01-31T12:34:56Z (got {:?})",
                self.built_at
            )));
        }
        validate_printable_ascii("manifest platform", &self.platform, 32)?;
        if self.platform.trim().is_empty() {
            return Err(PackError::invalid("manifest platform must not be empty"));
        }
        validate_printable_ascii("manifest sourceLauncher.os", &self.source_launcher.os, 32)?;
        validate_printable_ascii(
            "manifest sourceLauncher.version",
            &self.source_launcher.version,
            64,
        )?;
        self.build_options.validate()?;
        self.pack.validate(&self.title_id)?;
        require_sha256("gameInfoSha256", &self.game_info_sha256)?;
        if let Some(cover) = &self.cover_sha256 {
            require_sha256("coverSha256", cover)?;
        }
        self.rom.validate()?;
        if self.schema_version < UNIFIED_BUILD_SCHEMA_VERSION
            && (self.state.is_some() || self.provenance.is_some())
        {
            return Err(PackError::invalid(format!(
                "build manifest schemaVersion {} must not carry v4 state/provenance fields",
                self.schema_version
            )));
        }
        self.validate_payloads()?;
        Ok(())
    }

    /// Validate the schema-v2 payload block and the schema-v3 signing block.
    ///
    /// - v1: no update/DLC payload and no signature.
    /// - v2: exactly the v2 payload increment over v1 (at least one payload, no
    ///   signature).
    /// - v3: the PC-free signed form; requires the signature block and may also
    ///   carry the v2 update/DLC payloads.
    fn validate_payloads(&self) -> Result<()> {
        let carries_payload = self.update.is_some() || !self.dlc.is_empty();
        match self.schema_version {
            MIN_BUILD_SCHEMA_VERSION => {
                if carries_payload || self.signature.is_some() {
                    return Err(PackError::invalid(
                        "build manifest schemaVersion 1 must not carry an update/DLC payload or signature; write schemaVersion 2 or 3 instead",
                    ));
                }
                return Ok(());
            }
            PAYLOAD_SCHEMA_VERSION => {
                if !carries_payload {
                    return Err(PackError::invalid(
                        "build manifest schemaVersion 2 requires an update or DLC payload; a package without them stays schemaVersion 1",
                    ));
                }
                if self.signature.is_some() {
                    return Err(PackError::invalid(
                        "build manifest schemaVersion 2 must not carry a signature; write schemaVersion 3 for a PC-free signed package",
                    ));
                }
            }
            SIGNED_BUILD_SCHEMA_VERSION => {
                let signature = self.signature.as_ref().ok_or_else(|| {
                    PackError::invalid(
                        "build manifest schemaVersion 3 requires a signature block (PC-free signed packages)",
                    )
                })?;
                if signature.signer.is_some() || signature.signed_at.is_some() {
                    return Err(PackError::invalid(
                        "build manifest schemaVersion 3 must not carry v4 signature.signer/signedAt; write schemaVersion 4",
                    ));
                }
                signature.validate()?;
            }
            UNIFIED_BUILD_SCHEMA_VERSION => {
                let state = self.state.as_deref().ok_or_else(|| {
                    PackError::invalid("build manifest schemaVersion 4 requires state (signed|draft)")
                })?;
                let provenance = self.provenance.as_ref().ok_or_else(|| {
                    PackError::invalid("build manifest schemaVersion 4 requires provenance")
                })?;
                provenance.validate(self)?;
                match state {
                    STATE_DRAFT => {
                        if self.signature.is_some() {
                            return Err(PackError::invalid(
                                "build manifest state=draft must not carry a signature block (draft-invalid)",
                            ));
                        }
                        if provenance.origin != "device" {
                            return Err(PackError::invalid(
                                "build manifest state=draft requires provenance.origin=device (invalid-provenance)",
                            ));
                        }
                        if provenance.draft_id.as_deref() != Some(self.pack.sha256.as_str()) {
                            return Err(PackError::invalid(
                                "build manifest state=draft requires provenance.draftId == pack.sha256 (signature-mismatch)",
                            ));
                        }
                    }
                    STATE_SIGNED => {
                        let signature = self.signature.as_ref().ok_or_else(|| {
                            PackError::invalid(
                                "build manifest state=signed requires a signature block",
                            )
                        })?;
                        signature.validate_v4()?;
                        let signer = signature.signer.as_deref().unwrap_or("");
                        match provenance.origin.as_str() {
                            "pc" => {
                                if signer != SIGNER_PC {
                                    return Err(PackError::invalid(
                                        "build manifest origin=pc requires signature.signer=pc (invalid-provenance)",
                                    ));
                                }
                            }
                            "device" => {
                                if signer != SIGNER_PC && signer != SIGNER_DEVICE {
                                    return Err(PackError::invalid(format!(
                                        "build manifest origin=device requires signature.signer pc|device (got {signer:?})"
                                    )));
                                }
                                if provenance.draft_id.as_deref()
                                    != Some(signature.unsigned_sha256.as_str())
                                {
                                    return Err(PackError::invalid(
                                        "build manifest origin=device requires provenance.draftId == signature.unsignedSha256 (signature-mismatch)",
                                    ));
                                }
                            }
                            other => {
                                return Err(PackError::invalid(format!(
                                    "build manifest provenance.origin must be pc|device (got {other:?})"
                                )));
                            }
                        }
                    }
                    other => {
                        return Err(PackError::invalid(format!(
                            "build manifest state must be signed|draft (got {other:?})"
                        )));
                    }
                }
            }
            other => {
                return Err(PackError::invalid(format!(
                    "unsupported build manifest schemaVersion {other} (expected {MIN_BUILD_SCHEMA_VERSION}..={BUILD_SCHEMA_VERSION})"
                )));
            }
        }
        if let Some(update) = &self.update {
            update.validate(&self.title_id, &self.pack.sha256)?;
        }
        validate_dlc_refs(&self.dlc, &self.title_id)?;
        Ok(())
    }

    /// Deterministic pretty JSON, the exact bytes stored as manifest.json.
    pub fn to_json(&self) -> Result<String> {
        self.validate()?;
        Ok(serde_json::to_string_pretty(self)?)
    }

    /// Parse and validate a manifest from JSON text.
    pub fn from_json(text: &str, source: &Path) -> Result<Self> {
        let manifest: Self = serde_json::from_str(text)
            .map_err(|error| PackError::json(source.to_path_buf(), error))?;
        manifest.validate()?;
        Ok(manifest)
    }
}

impl BuildPackRef {
    fn validate(&self, title_id: &str) -> Result<()> {
        let expected = format!("{GAME_PACK_PREFIX}{title_id}.dylib");
        if self.file != expected {
            return Err(PackError::invalid(format!(
                "manifest pack.file must be {expected:?} (got {:?})",
                self.file
            )));
        }
        if self.bytes == 0 {
            return Err(PackError::invalid("manifest pack.bytes must be > 0"));
        }
        require_sha256("manifest pack.sha256", &self.sha256)?;
        if self.format != PACK_FORMAT_MACHO {
            return Err(PackError::invalid(format!(
                "manifest pack.format must be {PACK_FORMAT_MACHO:?} (got {:?}); placeholder packs cannot be exported",
                self.format
            )));
        }
        if self.abi_version != GAMEPACK_ABI_VERSION {
            return Err(PackError::invalid(format!(
                "manifest pack.abiVersion {} is not the host ABI this launcher supports ({})",
                self.abi_version, GAMEPACK_ABI_VERSION
            )));
        }
        Ok(())
    }
}

impl BuildSignatureRef {
    /// Validate the schema-v3 signing metadata shape. Cryptographic
    /// verification (CMS certificate chain and team) belongs to the device and
    /// to the launcher; this checks names/lengths so a malformed manifest is
    /// refused on every path.
    fn validate(&self) -> Result<()> {
        if self.format != SIGNATURE_FORMAT {
            return Err(PackError::invalid(format!(
                "signature.format must be {SIGNATURE_FORMAT:?} (got {:?})",
                self.format
            )));
        }
        if self.kind != SIGNATURE_KIND_DEVELOPMENT {
            return Err(PackError::invalid(format!(
                "signature.kind must be {SIGNATURE_KIND_DEVELOPMENT:?} (got {:?}); ad-hoc and distribution signatures are not accepted for PC-free packages",
                self.kind
            )));
        }
        if self.team_id.len() != 10
            || !self
                .team_id
                .chars()
                .all(|character| character.is_ascii_uppercase() || character.is_ascii_digit())
        {
            return Err(PackError::invalid(format!(
                "signature.teamId must be 10 upper-case letters/digits (got {:?})",
                self.team_id
            )));
        }
        require_sha256("signature.certificateSha256", &self.certificate_sha256)?;
        if let Some(serial) = &self.certificate_serial {
            if serial.is_empty()
                || serial.len() > 64
                || !serial.chars().all(|character| character.is_ascii_hexdigit())
            {
                return Err(PackError::invalid(format!(
                    "signature.certificateSerial must be 1..=64 hex digits when present (got {serial:?})"
                )));
            }
        }
        if self.unsigned_bytes == 0 {
            return Err(PackError::invalid("signature.unsignedBytes must be > 0"));
        }
        require_sha256("signature.unsignedSha256", &self.unsigned_sha256)?;
        Ok(())
    }

    /// Validate the v4 signing block: the v3 shape plus the required `signer`
    /// and `signedAt` fields (informational; trust stays Tier-1 + AMFI).
    fn validate_v4(&self) -> Result<()> {
        self.validate()?;
        let signer = self.signer.as_deref().ok_or_else(|| {
            PackError::invalid("build manifest schemaVersion 4 signed package requires signature.signer (pc|device)")
        })?;
        if signer != SIGNER_PC && signer != SIGNER_DEVICE {
            return Err(PackError::invalid(format!(
                "signature.signer must be pc or device (got {signer:?})"
            )));
        }
        let signed_at = self.signed_at.as_deref().ok_or_else(|| {
            PackError::invalid("build manifest schemaVersion 4 signed package requires signature.signedAt")
        })?;
        if !is_iso8601_utc(signed_at) {
            return Err(PackError::invalid(format!(
                "signature.signedAt must be an ISO-8601 UTC timestamp like 2026-01-31T12:34:56Z (got {signed_at:?})"
            )));
        }
        Ok(())
    }
}

fn is_lower_hex_range(field: &str, value: &str, min_len: usize, max_len: usize) -> Result<()> {
    if value.len() < min_len
        || value.len() > max_len
        || !value
            .chars()
            .all(|character| character.is_ascii_hexdigit() && !character.is_ascii_uppercase())
    {
        return Err(PackError::invalid(format!(
            "{field} must be {min_len}..={max_len} lower-case hex digits (got {value:?})"
        )));
    }
    Ok(())
}

fn validate_provenance_text(field: &str, value: &str, max_chars: usize) -> Result<()> {
    if value.trim().is_empty() {
        return Err(PackError::invalid(format!("{field} must not be empty")));
    }
    if value.chars().any(|character| character.is_control()) {
        return Err(PackError::invalid(format!(
            "{field} must not contain control characters"
        )));
    }
    if value.chars().count() > max_chars {
        return Err(PackError::invalid(format!(
            "{field} must be at most {max_chars} characters"
        )));
    }
    Ok(())
}

impl BuildProvenance {
    /// Validate the v4 provenance object and its consistency with the rest of
    /// the manifest (gpu unified design §2.4; errors surface as
    /// `invalid-provenance`/`invalid-build-manifest` on the device side).
    fn validate(&self, manifest: &BuildManifest) -> Result<()> {
        if self.schema_version != 1 {
            return Err(PackError::invalid(format!(
                "provenance.schemaVersion must be 1 (got {})",
                self.schema_version
            )));
        }
        let is_device = match self.origin.as_str() {
            "device" => true,
            "pc" => false,
            other => {
                return Err(PackError::invalid(format!(
                    "provenance.origin must be pc|device (got {other:?})"
                )));
            }
        };
        validate_provenance_text("provenance.builtBy.name", &self.built_by.name, 64)?;
        validate_provenance_text("provenance.builtBy.version", &self.built_by.version, 64)?;
        if let Some(revision) = &self.built_by.revision {
            validate_provenance_text("provenance.builtBy.revision", revision, 64)?;
        }
        if is_device && self.built_by.name == "3ds2apple-launcher" {
            return Err(PackError::invalid(
                "provenance.builtBy.name must not be 3ds2apple-launcher when origin=device",
            ));
        }
        if !is_device && self.built_by.name == "s2a-device-engine" {
            return Err(PackError::invalid(
                "provenance.builtBy.name must not be s2a-device-engine when origin=pc",
            ));
        }
        if let Some(toolchain) = &self.toolchain {
            for (field, value) in [
                ("provenance.toolchain.recomp3ds", &toolchain.recomp3ds),
                ("provenance.toolchain.llvm", &toolchain.llvm),
                ("provenance.toolchain.linker", &toolchain.linker),
                ("provenance.toolchain.wrapper", &toolchain.wrapper),
            ] {
                if let Some(value) = value {
                    validate_provenance_text(field, value, 64)?;
                }
            }
        }
        // build block shape
        let opt = self.build.opt_level.as_str();
        if !matches!(opt, "O0" | "O1" | "O2" | "O3" | "Os") {
            return Err(PackError::invalid(format!(
                "provenance.build.optLevel must be O0, O1, O2, O3 or Os (got {opt:?})"
            )));
        }
        if !(1..=64).contains(&self.build.threads) {
            return Err(PackError::invalid(format!(
                "provenance.build.threads must be 1..=64 (got {})",
                self.build.threads
            )));
        }
        if !matches!(self.build.link_mode.as_str(), "archive" | "direct-objects") {
            return Err(PackError::invalid(format!(
                "provenance.build.linkMode must be archive|direct-objects (got {:?})",
                self.build.link_mode
            )));
        }
        if let Some(stack) = self.build.worker_stack_mb {
            if stack > 256 {
                return Err(PackError::invalid(format!(
                    "provenance.build.workerStackMB must be 0..=256 (got {stack})"
                )));
            }
        }
        if let Some(device_class) = &self.device_class {
            if device_class.trim().is_empty()
                || device_class.chars().count() > 64
                || !device_class
                    .chars()
                    .all(|character| character.is_ascii_graphic() || character == ' ')
            {
                return Err(PackError::invalid(
                    "provenance.deviceClass must be 1..=64 printable ASCII characters",
                ));
            }
        }
        if let Some(source) = &self.game_info_source {
            if !matches!(
                source.as_str(),
                "pc" | "device-smdh" | "device-existing" | "device-minimal" | "fixture"
            ) {
                return Err(PackError::invalid(format!(
                    "provenance.gameInfoSource must be pc|device-smdh|device-existing|device-minimal|fixture (got {source:?})"
                )));
            }
        }
        // origin/state matrix
        if is_device {
            if manifest.platform != "ios-device" {
                return Err(PackError::invalid(format!(
                    "provenance.origin=device requires platform ios-device (got {:?})",
                    manifest.platform
                )));
            }
            let job_id = self.job_id.as_deref().ok_or_else(|| {
                PackError::invalid("provenance.jobId is required when origin=device")
            })?;
            is_lower_hex_range("provenance.jobId", job_id, 16, 64)?;
            let draft_id = self.draft_id.as_deref().ok_or_else(|| {
                PackError::invalid("provenance.draftId is required when origin=device")
            })?;
            require_sha256("provenance.draftId", draft_id)?;
            let source = self.source_rom.as_ref().ok_or_else(|| {
                PackError::invalid("provenance.sourceRom is required when origin=device")
            })?;
            let canonical = rom::canonical_title_id(&source.title_id)?;
            if canonical != source.title_id || source.title_id != manifest.title_id {
                return Err(PackError::invalid(format!(
                    "provenance.sourceRom.titleID must equal titleID {} (got {})",
                    manifest.title_id, source.title_id
                )));
            }
            if source.bytes == 0 {
                return Err(PackError::invalid("provenance.sourceRom.bytes must be > 0"));
            }
            require_sha256("provenance.sourceRom.sha256", &source.sha256)?;
            if !manifest.source_launcher.os.is_empty() || !manifest.source_launcher.version.is_empty()
            {
                return Err(PackError::invalid(
                    "provenance.origin=device must not carry sourceLauncher",
                ));
            }
        } else {
            if !matches!(manifest.platform.as_str(), "windows" | "macos" | "linux") {
                return Err(PackError::invalid(format!(
                    "provenance.origin=pc requires platform windows|macos|linux (got {:?})",
                    manifest.platform
                )));
            }
            if self.job_id.is_some()
                || self.draft_id.is_some()
                || self.source_rom.is_some()
                || self.device_class.is_some()
            {
                return Err(PackError::invalid(
                    "provenance.origin=pc must not carry jobId/draftId/sourceRom/deviceClass",
                ));
            }
        }
        // cross-field consistency
        if let Some(prov_llvm) = self.toolchain.as_ref().and_then(|t| t.llvm.as_deref()) {
            if !manifest.toolchain.llvm.trim().is_empty()
                && manifest.toolchain.llvm.trim() != prov_llvm.trim()
            {
                return Err(PackError::invalid(
                    "provenance.toolchain.llvm must match top-level toolchain.llvm",
                ));
            }
        }
        let normalize_opt = |value: &str| -> String {
            if value == "Oz" { "Os".to_string() } else { value.to_string() }
        };
        if normalize_opt(&manifest.build_options.opt_level) != normalize_opt(&self.build.opt_level)
            || manifest.build_options.lto != self.build.lto
            || manifest.build_options.fast_math != self.build.fast_math
        {
            return Err(PackError::invalid(
                "provenance.build optLevel/lto/fastMath must match top-level buildOptions",
            ));
        }
        Ok(())
    }
}

impl BuildRomRef {
    fn validate(&self) -> Result<()> {
        if !self.included {
            if self.file.is_some() || self.bytes.is_some() || self.sha256.is_some() {
                return Err(PackError::invalid(
                    "manifest rom.included is false but rom.file/bytes/sha256 are present",
                ));
            }
            return Ok(());
        }
        let file = self
            .file
            .as_deref()
            .ok_or_else(|| PackError::invalid("manifest rom.file is required when rom.included is true"))?;
        if !gameinfo::is_game_rom_file_name(file) {
            return Err(PackError::invalid(format!(
                "manifest rom.file must be GameRom.<{}> (got {file:?})",
                GAME_ROM_EXTENSIONS.join("|")
            )));
        }
        let bytes = self
            .bytes
            .ok_or_else(|| PackError::invalid("manifest rom.bytes is required when rom.included is true"))?;
        if bytes == 0 {
            return Err(PackError::invalid("manifest rom.bytes must be > 0"));
        }
        let sha = self
            .sha256
            .as_deref()
            .ok_or_else(|| PackError::invalid("manifest rom.sha256 is required when rom.included is true"))?;
        require_sha256("manifest rom.sha256", sha)?;
        Ok(())
    }
}

impl BuildUpdateRef {
    /// Validate the manifest update block against the base title and AOT pack.
    fn validate(&self, base_title_id: &str, pack_sha256: &str) -> Result<()> {
        if !self.included {
            return Err(PackError::invalid(
                "manifest update.included must be true when the update block is present",
            ));
        }
        if self.file != UPDATE_ENTRY_FILE {
            return Err(PackError::invalid(format!(
                "manifest update.file must be {UPDATE_ENTRY_FILE:?} (got {:?})",
                self.file
            )));
        }
        let update_title = parse_title_id("manifest update.titleID", &self.title_id)?;
        if (update_title >> 32) & 0xFFFF_FFFF != UPDATE_TITLE_PREFIX {
            return Err(PackError::invalid(format!(
                "manifest update.titleID {} is not an update title (0004000E high word)",
                self.title_id
            )));
        }
        let base_title = parse_title_id("manifest titleID", base_title_id)?;
        ensure_same_base_game("manifest update.titleID", update_title, base_title, base_title_id)?;
        if self.version == 0 {
            return Err(PackError::invalid(
                "manifest update.version must be >= 1 (got 0)",
            ));
        }
        if self.content_count == 0 {
            return Err(PackError::invalid(
                "manifest update.contentCount must be >= 1",
            ));
        }
        if self.content_zero_bytes == 0 {
            return Err(PackError::invalid(
                "manifest update.contentZeroBytes must be > 0",
            ));
        }
        if self.bytes == 0 {
            return Err(PackError::invalid("manifest update.bytes must be > 0"));
        }
        require_sha256("manifest update.sha256", &self.sha256)?;
        require_sha256("manifest update.aotPackSha256", &self.aot_pack_sha256)?;
        if self.aot_pack_sha256 != pack_sha256 {
            return Err(PackError::invalid(format!(
                "manifest update.aotPackSha256 {} does not match pack.sha256 {}; the update data must be the update the GamePack was compiled from",
                self.aot_pack_sha256, pack_sha256
            )));
        }
        Ok(())
    }
}

impl BuildDlcRef {
    /// Validate one DLC entry against the base title.
    fn validate(&self, base_title_id: &str) -> Result<()> {
        let dlc_title = parse_title_id("manifest dlc.titleID", &self.title_id)?;
        if (dlc_title >> 32) & 0xFFFF_FFFF != DLC_TITLE_PREFIX {
            return Err(PackError::invalid(format!(
                "manifest dlc.titleID {} is not downloadable content (0004008C high word)",
                self.title_id
            )));
        }
        let base_title = parse_title_id("manifest titleID", base_title_id)?;
        ensure_same_base_game("manifest dlc.titleID", dlc_title, base_title, base_title_id)?;
        let expected_file = format!("{DLC_DIRECTORY}/{}.cia", self.title_id);
        if self.file != expected_file {
            return Err(PackError::invalid(format!(
                "manifest dlc.file must be {expected_file:?} (got {:?})",
                self.file
            )));
        }
        if self.content_count == 0 {
            return Err(PackError::invalid(
                "manifest dlc.contentCount must be >= 1",
            ));
        }
        if self.bytes == 0 {
            return Err(PackError::invalid("manifest dlc.bytes must be > 0"));
        }
        require_sha256("manifest dlc.sha256", &self.sha256)?;
        Ok(())
    }
}

/// Validate the DLC list: count, uniqueness and deterministic (sorted) order.
fn validate_dlc_refs(dlc: &[BuildDlcRef], base_title_id: &str) -> Result<()> {
    if dlc.is_empty() {
        return Ok(());
    }
    if dlc.len() > MAX_DLC_FILES {
        return Err(PackError::invalid(format!(
            "manifest lists {} DLC files; one package may carry at most {MAX_DLC_FILES}",
            dlc.len()
        )));
    }
    let mut previous: Option<&str> = None;
    for entry in dlc {
        entry.validate(base_title_id)?;
        if let Some(previous) = previous {
            if previous >= entry.title_id.as_str() {
                return Err(PackError::invalid(
                    "manifest dlc entries must be unique and sorted by titleID",
                ));
            }
        }
        previous = Some(entry.title_id.as_str());
    }
    Ok(())
}

/// Parse a canonical 16 upper-case hex title id.
///
/// Update (`0004000E…`) and DLC (`0004008C…`) title ids are not application
/// titles, so this deliberately cannot use `rom::canonical_title_id` (which
/// enforces the base-game `00040000` high word).
fn parse_title_id(field: &str, value: &str) -> Result<u64> {
    if value.len() != 16
        || !value.chars().all(|character| character.is_ascii_hexdigit())
        || value != value.to_uppercase()
    {
        return Err(PackError::invalid(format!(
            "{field} {value} must be 16 upper-case hex digits"
        )));
    }
    u64::from_str_radix(value, 16)
        .map_err(|_| PackError::invalid(format!("{field} {value} is not hexadecimal")))
}

/// Reject an update/DLC title whose low 32 bits do not belong to the base game.
fn ensure_same_base_game(
    field: &str,
    child_title: u64,
    base_title: u64,
    base_title_id: &str,
) -> Result<()> {
    if (child_title & 0xFFFF_FFFF) != (base_title & 0xFFFF_FFFF) {
        return Err(PackError::invalid(format!(
            "{field} {:016X} belongs to base title {:016X}, not {base_title_id}",
            child_title,
            (child_title & 0xFFFF_FFFF) | (base_title & 0xFFFF_FFFF_0000_0000)
        )));
    }
    Ok(())
}

/// File name of the GamePack inside a .32a (and inside packages/).
pub fn pack_file_name(title_id: &str) -> String {
    format!("{GAME_PACK_PREFIX}{title_id}.dylib")
}

/// File-name component for a game name: Windows/macOS-invalid characters become
/// '_', trailing dots/spaces are trimmed (Windows refuses them) and an empty name
/// falls back to "game". The component keeps readable non-ASCII names (CJK) and is
/// capped at 120 UTF-8 bytes so TITLE_ID-name.ext stays under the 255-byte limit.
pub fn sanitize_file_name(name: &str) -> String {
    fn is_invalid(character: char) -> bool {
        character.is_control() || matches!(character, '<' | '>' | ':' | '"' | '/' | '\\' | '|' | '?' | '*')
    }
    let mut cleaned = String::new();
    let mut bytes = 0usize;
    for character in name.trim().chars() {
        let mapped = if is_invalid(character) { '_' } else { character };
        let added = mapped.len_utf8();
        if bytes + added > 120 {
            break;
        }
        bytes += added;
        cleaned.push(mapped);
    }
    let cleaned = cleaned.trim_end_matches(['.', ' ']).to_string();
    if cleaned.is_empty() {
        "game".to_string()
    } else {
        cleaned
    }
}

/// File name of a .32a for one game: TITLE_ID-English display name.32a
/// (0.2.2-beta4; no build slug). The single-game IPA uses the same base name.
pub fn build_package_file_name(display_name: &str, title_id: &str) -> String {
    format!(
        "{}-{}.{}",
        title_id.trim().to_uppercase(),
        sanitize_file_name(display_name),
        BUILD_PACKAGE_EXTENSION
    )
}

/// Directory that holds the exported .32a files for an output root.
pub fn builds_root(root: &Path) -> PathBuf {
    root.join(BUILDS_DIRECTORY)
}

/// Convert a Unix timestamp (seconds) into YYYY-MM-DDTHH:MM:SSZ.
pub fn format_iso8601_utc(seconds_since_epoch: i64) -> String {
    let days = seconds_since_epoch.div_euclid(86_400);
    let seconds_of_day = seconds_since_epoch.rem_euclid(86_400);
    let (year, month, day) = civil_from_days(days);
    let hour = seconds_of_day / 3_600;
    let minute = (seconds_of_day % 3_600) / 60;
    let second = seconds_of_day % 60;
    format!("{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}Z")
}

/// Howard Hinnant civil_from_days: days since 1970-01-01 to (year, month, day).
fn civil_from_days(days: i64) -> (i64, u32, u32) {
    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let day_of_era = z - era * 146_097;
    let year_of_era =
        (day_of_era - day_of_era / 1_460 + day_of_era / 36_524 - day_of_era / 146_096) / 365;
    let year = year_of_era + era * 400;
    let day_of_year = day_of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
    let month_prime = (5 * day_of_year + 2) / 153;
    let day = day_of_year - (153 * month_prime + 2) / 5 + 1;
    let month = if month_prime < 10 {
        month_prime + 3
    } else {
        month_prime - 9
    };
    let year = if month <= 2 { year + 1 } else { year };
    (year, month as u32, day as u32)
}

/// Current UTC time as the manifest timestamp.
pub fn now_iso8601_utc() -> String {
    let seconds = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_secs() as i64)
        .unwrap_or(0);
    format_iso8601_utc(seconds)
}

/// Minimal structural facts about a thin arm64 Mach-O dylib.
///
/// PC-free packages must carry a signed arm64 `MH_DYLIB` (not an executable,
/// not a fat binary) with a `LC_CODE_SIGNATURE` load command. This module does
/// not verify the CMS/certificate — the device's code-signing subsystem and the
/// app/launcher do that; the builder only refuses a structurally wrong file.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MachoDylibInfo {
    pub cputype: u32,
    pub filetype: u32,
    pub has_code_signature: bool,
    pub code_signature_bytes: Option<u64>,
}

/// Inspect a thin arm64 Mach-O dylib at `path` without reading the whole file.
/// The file must be a 64-bit little-endian Mach-O, cputype ARM64, filetype
/// `MH_DYLIB` (6); `has_code_signature` reports a well-formed
/// `LC_CODE_SIGNATURE` whose range fits inside the file.
pub fn inspect_macho_arm64_dylib(path: &Path) -> Result<MachoDylibInfo> {
    let mut file = std::fs::File::open(path).map_err(|error| PackError::io(path, error))?;
    let total = file.metadata().map_err(|error| PackError::io(path, error))?.len();
    if total < 32 {
        return Err(PackError::invalid(format!(
            "{}: not a Mach-O dylib ({} bytes)",
            path.display(),
            total
        )));
    }
    let mut header = [0_u8; 32];
    file.read_exact(&mut header)
        .map_err(|error| PackError::io(path, error))?;
    inspect_macho_header(&header, total, || {
        // Read the load commands after the 32-byte header.
        let mut file = std::fs::File::open(path).map_err(|error| PackError::io(path, error))?;
        let mut rest = vec![0_u8; total.saturating_sub(32).min(4 * 1024 * 1024) as usize];
        use std::io::Seek;
        file.seek(std::io::SeekFrom::Start(32))
            .map_err(|error| PackError::io(path, error))?;
        file.read_exact(&mut rest)
            .map_err(|error| PackError::io(path, error))?;
        let sizeofcmds = u32::from_le_bytes([header[20], header[21], header[22], header[23]]) as usize;
        if sizeofcmds > rest.len() {
            return Err(PackError::invalid(format!(
                "{}: truncated Mach-O load commands (sizeofcmds {} > available {})",
                path.display(),
                sizeofcmds,
                rest.len()
            )));
        }
        Ok(rest[..sizeofcmds].to_vec())
    })
}

/// Inspect an in-memory header + load commands (used by tests and import where
/// the bytes are already available). `total_bytes` is the full file size for
/// the signature-range check.
pub fn inspect_macho_arm64_dylib_bytes(header_and_cmds: &[u8], total_bytes: u64) -> Result<MachoDylibInfo> {
    if header_and_cmds.len() < 32 {
        return Err(PackError::invalid("not a Mach-O dylib (short header)"));
    }
    let header = &header_and_cmds[..32];
    let sizeofcmds = u32::from_le_bytes([header[20], header[21], header[22], header[23]]) as usize;
    if header_and_cmds.len() < 32 + sizeofcmds {
        return Err(PackError::invalid("truncated Mach-O load commands"));
    }
    inspect_macho_header(header, total_bytes, || Ok(header_and_cmds[32..32 + sizeofcmds].to_vec()))
}

fn inspect_macho_header(
    header: &[u8],
    total_bytes: u64,
    read_cmds: impl FnOnce() -> Result<Vec<u8>>,
) -> Result<MachoDylibInfo> {
    if header[..4] != [0xCF, 0xFA, 0xED, 0xFE] {
        return Err(PackError::invalid(
            "not a 64-bit little-endian Mach-O dylib (bad magic; fat/32-bit binaries are not accepted for PC-free packs)",
        ));
    }
    let cputype = u32::from_le_bytes([header[4], header[5], header[6], header[7]]);
    let filetype = u32::from_le_bytes([header[12], header[13], header[14], header[15]]);
    let ncmds = u32::from_le_bytes([header[16], header[17], header[18], header[19]]) as usize;
    if cputype != 0x0100_000C {
        return Err(PackError::invalid(format!(
            "PC-free GamePack must be a thin arm64 Mach-O dylib (cputype 0x{cputype:08x}, expected 0x0100000c)"
        )));
    }
    if filetype != 6 {
        return Err(PackError::invalid(format!(
            "PC-free GamePack must be a Mach-O dylib (MH_DYLIB filetype 6, got filetype {filetype})"
        )));
    }
    let cmds = read_cmds()?;
    let mut offset = 0_usize;
    let mut code_signature_bytes = None;
    for _ in 0..ncmds {
        if offset + 8 > cmds.len() {
            return Err(PackError::invalid("truncated Mach-O load command header"));
        }
        let cmd = u32::from_le_bytes([cmds[offset], cmds[offset + 1], cmds[offset + 2], cmds[offset + 3]]);
        let cmdsize = u32::from_le_bytes([
            cmds[offset + 4],
            cmds[offset + 5],
            cmds[offset + 6],
            cmds[offset + 7],
        ]) as usize;
        if cmdsize < 8 || offset + cmdsize > cmds.len() {
            return Err(PackError::invalid("malformed Mach-O load command size"));
        }
        if cmd == 0x1D {
            if cmdsize < 16 {
                return Err(PackError::invalid("malformed LC_CODE_SIGNATURE load command"));
            }
            let dataoff = u32::from_le_bytes([
                cmds[offset + 8],
                cmds[offset + 9],
                cmds[offset + 10],
                cmds[offset + 11],
            ]) as u64;
            let datasize = u32::from_le_bytes([
                cmds[offset + 12],
                cmds[offset + 13],
                cmds[offset + 14],
                cmds[offset + 15],
            ]) as u64;
            if datasize < 12 {
                return Err(PackError::invalid("LC_CODE_SIGNATURE is empty or truncated"));
            }
            if dataoff.checked_add(datasize).map_or(true, |end| end > total_bytes) {
                return Err(PackError::invalid(format!(
                    "LC_CODE_SIGNATURE range ({dataoff}+{datasize}) is outside the {total_bytes}-byte file"
                )));
            }
            code_signature_bytes = Some(datasize);
        }
        offset += cmdsize;
    }
    Ok(MachoDylibInfo {
        cputype,
        filetype,
        has_code_signature: code_signature_bytes.is_some(),
        code_signature_bytes,
    })
}

/// One schema-v2 update payload to carry in a .32a, with the identity of the
/// update the exported GamePack was compiled from.
#[derive(Debug, Clone)]
pub struct ExportUpdate {
    /// Decrypted update CIA to carry.
    pub path: PathBuf,
    /// Identity the launcher recorded for the update the AOT build used; the CLI
    /// cross-checks it against the CIA it reads.
    pub aot: AotUpdateIdentity,
}

/// PC-free signing input for `builds export`: the launcher has already signed
/// the GamePack dylib with the installed app's identity/team and passes the
/// signed file plus the signing metadata here. The builder never signs and
/// never sees the private key.
#[derive(Debug, Clone)]
pub struct ExportSignature {
    /// Signed `GamePack-<TITLEID>.dylib` produced by the launcher (arm64
    /// MH_DYLIB with LC_CODE_SIGNATURE; CMS verified by launcher/device).
    pub signed_pack: PathBuf,
    /// Fixed `apple-development` (only development signatures are accepted).
    pub kind: String,
    /// 10-character Apple Developer Team ID.
    pub team_id: String,
    /// Lower-case hex SHA-256 of the leaf signing certificate DER.
    pub certificate_sha256: String,
    /// Optional hex serial of the leaf signing certificate.
    pub certificate_serial: Option<String>,
}

/// Options for exporting build packages.
#[derive(Debug, Clone)]
pub struct ExportOptions {
    /// Destination directory; default: the output root builds directory.
    pub output_dir: Option<PathBuf>,
    /// Host platform tag recorded in the manifest (windows/macos/linux).
    pub platform: String,
    /// App/shell version recorded in the manifest.
    pub app_version: String,
    /// Launcher version recorded under sourceLauncher.
    pub launcher_version: String,
    pub toolchain: BuildToolchain,
    pub build_options: BuildOptions,
    /// Extra directories searched for the user's ROM (beyond the package copy,
    /// the queue path and the default launcher-roms locations).
    pub rom_search_dirs: Vec<PathBuf>,
    /// Optional decrypted update CIA to carry (schema v2). Only valid together
    /// with the identity of the update the current GamePack was built from, and
    /// only for a single explicitly requested title.
    pub update: Option<ExportUpdate>,
    /// Optional decrypted DLC CIAs to carry (schema v2), data-only.
    pub dlc: Vec<PathBuf>,
    /// Fixed timestamp for tests.
    pub built_at: Option<String>,
    /// PC-free signing input (schema v3). When present exactly one explicit
    /// title is exported; when absent the export stays schema v1/v2.
    pub signature: Option<ExportSignature>,
    /// Manifest schema version for a signed export: `Some(3)` writes the
    /// legacy PC-free v3 block, `Some(4)` or `None` writes unified v4. Unsigned
    /// exports ignore this and stay schema v1/v2.
    pub schema_version: Option<u32>,
    /// Fixed v4 `signature.signedAt` timestamp for tests (default: now).
    pub signed_at: Option<String>,
}

impl Default for ExportOptions {
    fn default() -> Self {
        Self {
            output_dir: None,
            platform: std::env::consts::OS.to_string(),
            app_version: crate::VERSION.to_string(),
            launcher_version: crate::VERSION.to_string(),
            toolchain: BuildToolchain::default(),
            build_options: BuildOptions::default(),
            rom_search_dirs: Vec::new(),
            update: None,
            dlc: Vec::new(),
            built_at: None,
            signature: None,
            schema_version: None,
            signed_at: None,
        }
    }
}

impl ExportOptions {
    /// Whether this export carries a schema-v2 payload.
    fn has_payload(&self) -> bool {
        self.update.is_some() || !self.dlc.is_empty()
    }
}

/// One exported .32a.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ExportedBuild {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub display_name: String,
    pub path: String,
    pub bytes: u64,
    pub sha256: String,
    /// Manifest schema version written by this export (1, 2 or 3).
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    /// Whether the GamePack dylib is signed (PC-free, schema v3).
    pub signed: bool,
    /// Signing metadata when signed.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signature: Option<BuildSignatureRef>,
    /// Size of the unsigned GamePack before signing (signed exports only).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unsigned_pack_bytes: Option<u64>,
    /// SHA-256 of the unsigned GamePack before signing (signed exports only).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unsigned_pack_sha256: Option<String>,
    pub rom_included: bool,
    /// Whether a decrypted update CIA is carried (schema v2).
    pub update_included: bool,
    /// Raw update TMD version when carried.
    pub update_version: Option<u16>,
    /// Number of decrypted DLC CIAs carried.
    pub dlc_count: usize,
    /// Sum of the carried DLC CIA sizes.
    pub dlc_bytes: u64,
    pub pack_bytes: u64,
    pub pack_sha256: String,
    pub warnings: Vec<String>,
}

/// One title that could not be exported.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ExportError {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub error: String,
}

/// Result of one export run (explicit titles or every built package).
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ExportReport {
    pub output_dir: String,
    pub builds: Vec<ExportedBuild>,
    pub errors: Vec<ExportError>,
}

/// One imported .32a.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ImportedBuild {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub display_name: String,
    pub path: String,
    pub package_dir: String,
    pub pack_bytes: u64,
    pub pack_sha256: String,
    /// Manifest schema version (1, 2 or 3).
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    /// Whether the imported GamePack is signed (schema v3).
    pub signed: bool,
    /// Signing metadata when signed.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signature: Option<BuildSignatureRef>,
    pub rom_included: bool,
    /// Carried update metadata (schema v2), nil for a v1 package.
    pub update: Option<BuildUpdateRef>,
    /// Carried DLC metadata (schema v2), sorted by DLC title id.
    pub dlc: Vec<BuildDlcRef>,
    /// Sum of the carried DLC CIA sizes.
    pub dlc_bytes: u64,
    pub replaced: bool,
    pub warnings: Vec<String>,
}

/// One .32a listed by builds list.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildSummary {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub display_name: String,
    pub path: String,
    pub bytes: u64,
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    #[serde(rename = "aotVersion")]
    pub aot_version: u32,
    pub built_at: String,
    pub platform: String,
    pub app_version: String,
    pub rom_included: bool,
    /// Whether a decrypted update CIA is carried (schema v2).
    pub update_included: bool,
    /// Raw update TMD version when carried.
    pub update_version: Option<u16>,
    /// Number of decrypted DLC CIAs carried.
    pub dlc_count: usize,
    /// Sum of the carried DLC CIA sizes.
    pub dlc_bytes: u64,
    pub pack_bytes: u64,
    pub pack_sha256: String,
    /// Whether the package GamePack is signed (schema v3).
    pub signed: bool,
    /// Signing team when signed.
    #[serde(rename = "teamId", default, skip_serializing_if = "Option::is_none")]
    pub team_id: Option<String>,
    /// Leaf signing certificate SHA-256 when signed.
    #[serde(
        rename = "certificateSha256",
        default,
        skip_serializing_if = "Option::is_none"
    )]
    pub certificate_sha256: Option<String>,
}

/// Resolved user ROM ready to be bundled.
#[derive(Debug, Clone)]
struct ResolvedRom {
    source: PathBuf,
    file_name: String,
    bytes: u64,
    sha256: String,
}

/// One decrypted update CIA resolved for export (schema v2).
#[derive(Debug, Clone)]
struct ResolvedUpdate {
    source: PathBuf,
    manifest: BuildUpdateRef,
}

/// One decrypted DLC CIA resolved for export (schema v2).
#[derive(Debug, Clone)]
struct ResolvedDlc {
    source: PathBuf,
    manifest: BuildDlcRef,
}

fn path_string(path: &Path) -> String {
    path.display().to_string()
}

fn file_size(path: &Path) -> Result<u64> {
    std::fs::metadata(path)
        .map_err(|error| PackError::io(path, error))
        .map(|metadata| metadata.len())
}

fn hash_file(path: &Path) -> Result<builder_core::hash::HashResult> {
    sha256_file(path).map_err(|error| PackError::io(path, error))
}

fn remove_if_exists(path: &Path) -> Result<()> {
    match std::fs::remove_file(path) {
        Ok(()) => Ok(()),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(error) => Err(PackError::io(path, error)),
    }
}

/// Rename over an existing destination. Windows rename fails when the target
/// exists, so the destination is removed first (the source is already complete).
fn replace_file(source: &Path, destination: &Path) -> Result<()> {
    if destination.exists() {
        std::fs::remove_file(destination).map_err(|error| PackError::io(destination, error))?;
    }
    std::fs::rename(source, destination).map_err(|error| PackError::io(destination, error))
}

/// Run the export for a set of title IDs (or every built package when None).
pub fn export(
    root: &Path,
    title_ids: Option<&[String]>,
    options: &ExportOptions,
) -> Result<ExportReport> {
    options.build_options.validate()?;
    if let Some(version) = options.schema_version {
        if version != SIGNED_BUILD_SCHEMA_VERSION && version != UNIFIED_BUILD_SCHEMA_VERSION {
            return Err(PackError::invalid(format!(
                "--schema-version must be 3 or 4 (got {version})"
            )));
        }
        if options.signature.is_none() {
            return Err(PackError::invalid(
                "--schema-version applies to signed PC-free exports (--signed-pack); unsigned exports keep schemaVersion 1/2",
            ));
        }
    }
    let output_dir = options
        .output_dir
        .clone()
        .unwrap_or_else(|| builds_root(root));
    std::fs::create_dir_all(&output_dir).map_err(|error| PackError::io(&output_dir, error))?;
    let queue = Queue::load(root)?;

    let titles: Vec<String> = match title_ids {
        Some(titles) => titles
            .iter()
            .map(|title| rom::canonical_title_id(title))
            .collect::<Result<_>>()?,
        None => {
            let report = crate::ops::scan(root)?;
            let mut built: Vec<String> = report
                .packages
                .iter()
                .filter(|package| package.state == gameinfo::PackageState::Built)
                .map(|package| package.title_id.clone())
                .collect();
            built.sort();
            built
        }
    };

    if options.has_payload() && titles.len() != 1 {
        return Err(PackError::invalid(
            "--update/--aot-update/--dlc carry one title's data; export exactly one explicit --title-id with them (not --all and not several titles)",
        ));
    }
    if options.signature.is_some() && titles.len() != 1 {
        return Err(PackError::invalid(
            "--signed-pack/--signature-team/--signature-cert-sha256 describe one title's signed GamePack; export exactly one explicit --title-id with them (not --all and not several titles)",
        ));
    }

    let mut builds = Vec::new();
    let mut errors = Vec::new();
    for title in &titles {
        match export_one(root, &queue, title, options, &output_dir) {
            Ok(build) => builds.push(build),
            Err(error) => errors.push(ExportError {
                title_id: title.clone(),
                error: error.to_string(),
            }),
        }
    }
    Ok(ExportReport {
        output_dir: path_string(&output_dir),
        builds,
        errors,
    })
}

fn export_one(
    root: &Path,
    queue: &Queue,
    title_id: &str,
    options: &ExportOptions,
    output_dir: &Path,
) -> Result<ExportedBuild> {
    let title = rom::canonical_title_id(title_id)?;
    let package_dir = gameinfo::package_dir(root, &title);
    if !package_dir.is_dir() {
        return Err(PackError::invalid(format!(
            "no package for {title} in {}; import the ROM and build the GamePack first",
            gameinfo::packages_root(root).display()
        )));
    }
    let info = gameinfo::read_package(&package_dir)?;
    let verification = gameinfo::verify_package(&package_dir)?;
    if !verification.ok {
        return Err(PackError::invalid(format!(
            "{title}: the package is inconsistent and cannot be exported: {}",
            verification.issues.join("; ")
        )));
    }
    let pack_ref = info.pack.clone().ok_or_else(|| {
        PackError::invalid(format!(
            "{title}: the package has no GamePack yet; build it first"
        ))
    })?;
    if pack_ref.format != PackFormat::Macho {
        return Err(PackError::invalid(format!(
            "{title}: the recorded pack is a placeholder; build the real GamePack before exporting a .32a"
        )));
    }

    let pack_path = package_dir.join(GAME_PACK_FILE);
    let pack_hash = hash_file(&pack_path)?;
    if pack_hash.bytes != pack_ref.bytes || pack_hash.sha256 != pack_ref.sha256 {
        return Err(PackError::invalid(format!(
            "{title}: {} no longer matches GameInfo.json; re-record the pack",
            pack_path.display()
        )));
    }

    // PC-free signing (schema v3): the package keeps the unsigned GamePack so
    // every export can record the unsigned provenance; the launcher hands us the
    // signed dylib it produced with the installed app's identity/team. The
    // signed bytes become the entry and pack.bytes/sha256; the packaged
    // GameInfo.json is normalized to the same signed pack record so desktop
    // import and the device importer see one canonical pack hash.
    let unsigned_pack_bytes = pack_hash.bytes;
    let unsigned_pack_sha256 = pack_hash.sha256.clone();
    let mut pack_entry_path = pack_path.clone();
    let mut effective_pack_bytes = pack_ref.bytes;
    let mut effective_pack_sha256 = pack_ref.sha256.clone();
    let mut signature_ref: Option<BuildSignatureRef> = None;
    let signed_schema_v4 = options.schema_version != Some(SIGNED_BUILD_SCHEMA_VERSION);
    let signed_at = options
        .signed_at
        .clone()
        .unwrap_or_else(now_iso8601_utc);
    if let Some(signature) = &options.signature {
        let macho = inspect_macho_arm64_dylib(&signature.signed_pack).map_err(|error| {
            PackError::invalid(format!(
                "{title}: signed GamePack {}: {error}",
                signature.signed_pack.display()
            ))
        })?;
        if !macho.has_code_signature {
            return Err(PackError::invalid(format!(
                "{title}: signed GamePack {} has no LC_CODE_SIGNATURE; sign it with the installed app's identity/team before exporting a PC-free .32a",
                signature.signed_pack.display()
            )));
        }
        let signed_hash = hash_file(&signature.signed_pack)?;
        let reference = BuildSignatureRef {
            format: SIGNATURE_FORMAT.to_string(),
            kind: signature.kind.trim().to_string(),
            team_id: signature.team_id.trim().to_string(),
            certificate_sha256: signature.certificate_sha256.trim().to_ascii_lowercase(),
            certificate_serial: signature
                .certificate_serial
                .as_deref()
                .map(str::trim)
                .filter(|value| !value.is_empty())
                .map(str::to_string),
            unsigned_bytes: unsigned_pack_bytes,
            unsigned_sha256: unsigned_pack_sha256.clone(),
            signer: if signed_schema_v4 {
                Some(SIGNER_PC.to_string())
            } else {
                None
            },
            signed_at: if signed_schema_v4 {
                Some(signed_at.clone())
            } else {
                None
            },
        };
        reference.validate()?;
        if signed_schema_v4 {
            reference.validate_v4()?;
        }
        pack_entry_path = signature.signed_pack.clone();
        effective_pack_bytes = signed_hash.bytes;
        effective_pack_sha256 = signed_hash.sha256.clone();
        signature_ref = Some(reference);
    }

    let game_info_path = package_dir.join(GAME_INFO_FILE);
    let game_info_file_bytes =
        std::fs::read(&game_info_path).map_err(|error| PackError::io(&game_info_path, error))?;

    let mut warnings = Vec::new();
    let mut cover_bytes: Option<Vec<u8>> = None;
    if let Some(cover_path) = &info.cover_path {
        let cover = package_dir.join(cover_path);
        let bytes = std::fs::read(&cover).map_err(|error| PackError::io(&cover, error))?;
        if bytes.len() as u64 > MAX_COVER_BYTES {
            return Err(PackError::invalid(format!(
                "{title}: {} is {} bytes; the maximum accepted cover is {}",
                cover.display(),
                bytes.len(),
                MAX_COVER_BYTES
            )));
        }
        cover_bytes = Some(bytes);
    }
    let cover_sha256 = cover_bytes.as_ref().map(|bytes| sha256_hex(bytes));

    let queue_entry = queue.get(&title);
    let rom = resolve_rom(
        root,
        &package_dir,
        &info,
        queue_entry,
        &options.rom_search_dirs,
        &mut warnings,
    )?;
    // Schema-v2 payloads (decrypted update + data-only DLC). They are resolved
    // and validated before the manifest is built, so the manifest's identity
    // fields always describe files that were actually read and hashed.
    let update = resolve_export_update(&title, &effective_pack_sha256, options)?;
    let dlc = resolve_export_dlc(&title, options)?;
    let schema_version = if signature_ref.is_some() {
        if signed_schema_v4 {
            UNIFIED_BUILD_SCHEMA_VERSION
        } else {
            SIGNED_BUILD_SCHEMA_VERSION
        }
    } else if update.is_some() || !dlc.is_empty() {
        PAYLOAD_SCHEMA_VERSION
    } else {
        MIN_BUILD_SCHEMA_VERSION
    };

    // A .32a that bundles the ROM must carry a GameInfo.json whose ROM triplet
    // records it, otherwise the imported package would claim a bundled ROM the
    // manifest does not describe. The exported copy also drops the original local
    // ROM path (provenance without a machine-specific path) so the user-data file
    // does not leak the source folder.
    let mut export_info = info.clone();
    if let Some(resolved) = &rom {
        export_info.rom_file = Some(resolved.file_name.clone());
        export_info.rom_sha256 = Some(resolved.sha256.clone());
        export_info.rom_bytes = Some(resolved.bytes);
        export_info.rom = Some(match info.rom.clone().filter(|source| source.bytes == resolved.bytes) {
            Some(mut source) => {
                source.path = None;
                source
            }
            None => crate::gameinfo::RomSource {
                path: None,
                file_name: resolved.file_name.clone(),
                bytes: resolved.bytes,
            },
        });
    }
    if signature_ref.is_some() {
        export_info.pack = Some(gameinfo::PackFile {
            sha256: effective_pack_sha256.clone(),
            bytes: effective_pack_bytes,
            format: PackFormat::Macho,
        });
    }
    export_info.validate()?;
    let game_info_bytes = if export_info == info {
        game_info_file_bytes
    } else {
        export_info.to_json()?.into_bytes()
    };
    let game_info_sha256 = sha256_hex(&game_info_bytes);

    let built_at = options
        .built_at
        .clone()
        .unwrap_or_else(now_iso8601_utc);
    let provenance = if signature_ref.is_some() && schema_version == UNIFIED_BUILD_SCHEMA_VERSION {
        Some(BuildProvenance {
            schema_version: 1,
            origin: "pc".to_string(),
            job_id: None,
            draft_id: None,
            built_by: ProvenanceBuiltBy {
                name: "3ds2apple-launcher".to_string(),
                version: options.launcher_version.trim().to_string(),
                revision: None,
            },
            toolchain: Some(ProvenanceToolchain {
                recomp3ds: None,
                llvm: if options.toolchain.llvm.trim().is_empty() {
                    None
                } else {
                    Some(options.toolchain.llvm.trim().to_string())
                },
                linker: Some("ld64.lld".to_string()),
                wrapper: None,
                abi_version: Some(GAMEPACK_ABI_VERSION),
            }),
            build: ProvenanceBuild {
                opt_level: options.build_options.opt_level.clone(),
                lto: options.build_options.lto,
                fast_math: options.build_options.fast_math,
                threads: 1,
                chunked: false,
                resumed: false,
                link_mode: "archive".to_string(),
                worker_stack_mb: None,
            },
            source_rom: None,
            device_class: None,
            game_info_source: Some("pc".to_string()),
            duration_ms: None,
        })
    } else {
        None
    };
    let state = if schema_version == UNIFIED_BUILD_SCHEMA_VERSION {
        Some(STATE_SIGNED.to_string())
    } else {
        None
    };
    let manifest = BuildManifest {
        format: BUILD_FORMAT.to_string(),
        schema_version,
        state,
        title_id: title.clone(),
        display_name: info.display_name.clone(),
        product_code: info.product_code.clone(),
        aot_version: info.aot_version,
        app_version: options.app_version.trim().to_string(),
        built_at,
        platform: options.platform.trim().to_string(),
        toolchain: options.toolchain.clone(),
        build_options: options.build_options.clone(),
        pack: BuildPackRef {
            file: pack_file_name(&title),
            bytes: effective_pack_bytes,
            sha256: effective_pack_sha256.clone(),
            format: PACK_FORMAT_MACHO.to_string(),
            abi_version: GAMEPACK_ABI_VERSION,
        },
        signature: signature_ref.clone(),
        provenance,
        game_info_sha256,
        cover_sha256,
        rom: match &rom {
            Some(rom) => BuildRomRef {
                included: true,
                file: Some(rom.file_name.clone()),
                bytes: Some(rom.bytes),
                sha256: Some(rom.sha256.clone()),
            },
            None => default_absent_rom(),
        },
        update: update.as_ref().map(|resolved| resolved.manifest.clone()),
        dlc: dlc
            .iter()
            .map(|resolved| resolved.manifest.clone())
            .collect(),
        source_launcher: SourceLauncher {
            os: std::env::consts::OS.to_string(),
            version: options.launcher_version.trim().to_string(),
        },
    };
    manifest.validate()?;
    let manifest_json = manifest.to_json()?;

    // Refuse an archive the ZIP32 writer cannot store before creating the
    // temporary file: every entry and the estimated archive must stay <4 GiB.
    let dlc_bytes: u64 = dlc.iter().map(|resolved| resolved.manifest.bytes).sum();
    let update_bytes = update.as_ref().map_or(0, |resolved| resolved.manifest.bytes);
    let mut planned_entries: Vec<(&str, u64)> = vec![
        (MANIFEST_FILE, manifest_json.len() as u64),
        (manifest.pack.file.as_str(), effective_pack_bytes),
        (GAME_INFO_FILE, game_info_bytes.len() as u64),
    ];
    if let Some(bytes) = cover_bytes.as_ref() {
        planned_entries.push((COVER_FILE, bytes.len() as u64));
    }
    if let Some(rom) = &rom {
        planned_entries.push((rom.file_name.as_str(), rom.bytes));
    }
    if let Some(update) = &update {
        planned_entries.push((update.manifest.file.as_str(), update.manifest.bytes));
    }
    for resolved in &dlc {
        planned_entries.push((resolved.manifest.file.as_str(), resolved.manifest.bytes));
    }
    ensure_zip32_fits(&planned_entries)?;

    let file_name = build_package_file_name(&info.display_name, &title);
    let destination = output_dir.join(&file_name);
    let temporary = output_dir.join(format!(".{file_name}.tmp"));
    remove_if_exists(&temporary)?;

    let write_result = (|| -> Result<_> {
        write_build_package(
            &temporary,
            &manifest_json,
            &manifest,
            &pack_entry_path,
            &game_info_bytes,
            cover_bytes.as_deref(),
            rom.as_ref(),
            update.as_ref(),
            &dlc,
        )?;
        let package_hash = hash_file(&temporary)?;
        replace_file(&temporary, &destination)?;
        Ok(package_hash)
    })();
    let package_hash = match write_result {
        Ok(package_hash) => package_hash,
        Err(error) => {
            // A failed export must not leave a half-written temporary file behind.
            let _ = std::fs::remove_file(&temporary);
            return Err(error);
        }
    };

    if rom.is_none() {
        warnings.push(
            "no game data was found for this title (package copy, queue ROM path and launcher-roms were all checked); the .32a does not contain the ROM, so deploying it needs the original ROM".to_string(),
        );
    }
    Ok(ExportedBuild {
        title_id: title,
        display_name: info.display_name,
        path: path_string(&destination),
        bytes: package_hash.bytes,
        sha256: package_hash.sha256,
        schema_version,
        signed: signature_ref.is_some(),
        signature: signature_ref.clone(),
        unsigned_pack_bytes: signature_ref.as_ref().map(|_| unsigned_pack_bytes),
        unsigned_pack_sha256: signature_ref.as_ref().map(|_| unsigned_pack_sha256.clone()),
        rom_included: rom.is_some(),
        update_included: update.is_some(),
        update_version: update.as_ref().map(|resolved| resolved.manifest.version),
        dlc_count: dlc.len(),
        dlc_bytes,
        pack_bytes: effective_pack_bytes,
        pack_sha256: effective_pack_sha256,
        warnings: {
            if update.is_some() && update_bytes > 0 {
                warnings.push(format!(
                    "the .32a carries the decrypted update CIA ({} bytes); deploying it pushes that update together with the update-built GamePack",
                    update_bytes
                ));
            }
            if dlc_bytes > 0 {
                warnings.push(format!(
                    "the .32a carries {} decrypted DLC file(s) ({} bytes, data-only, never compiled)",
                    dlc.len(),
                    dlc_bytes
                ));
            }
            warnings
        },
    })
}

#[allow(clippy::too_many_arguments)]
fn write_build_package(
    destination: &Path,
    manifest_json: &str,
    manifest: &BuildManifest,
    pack_path: &Path,
    game_info_bytes: &[u8],
    cover_bytes: Option<&[u8]>,
    rom: Option<&ResolvedRom>,
    update: Option<&ResolvedUpdate>,
    dlc: &[ResolvedDlc],
) -> Result<()> {
    let file =
        std::fs::File::create(destination).map_err(|error| PackError::io(destination, error))?;
    let mut writer = ZipWriter::new(BufWriter::new(file));
    writer
        .add_data(MANIFEST_FILE, manifest_json.as_bytes())
        .map_err(|error| PackError::io(destination, error))?;
    let pack_file =
        std::fs::File::open(pack_path).map_err(|error| PackError::io(pack_path, error))?;
    writer
        .add_file(&manifest.pack.file, BufReader::new(pack_file))
        .map_err(|error| PackError::io(destination, error))?;
    writer
        .add_data(GAME_INFO_FILE, game_info_bytes)
        .map_err(|error| PackError::io(destination, error))?;
    if let (Some(expected), Some(bytes)) = (&manifest.cover_sha256, cover_bytes) {
        if sha256_hex(bytes) != *expected {
            return Err(PackError::invalid(
                "cover changed while the build package was being written",
            ));
        }
        writer
            .add_data(COVER_FILE, bytes)
            .map_err(|error| PackError::io(destination, error))?;
    }
    if let (Some(rom), Some(rom_ref)) = (rom, manifest.rom.included.then_some(&manifest.rom)) {
        let source =
            std::fs::File::open(&rom.source).map_err(|error| PackError::io(&rom.source, error))?;
        let file_name = rom_ref
            .file
            .as_deref()
            .ok_or_else(|| PackError::invalid("rom.file is missing from the manifest"))?;
        // The ROM is usually already compressed game data; level-1 deflate keeps
        // .32a export CPU low at a small size cost (measured: P0A-RESULTS.md).
        // Pack/metadata entries keep the historical level-6 default.
        writer
            .add_file_with(file_name, BufReader::new(source), PAYLOAD_ENTRY_COMPRESSION)
            .map_err(|error| PackError::io(destination, error))?;
    }
    // Schema-v2 payloads: decrypted update CIA then the sorted decrypted DLC
    // CIAs. They are opaque data; DLC is never compiled and the update's code
    // already lives in the AOT GamePack. The manifest hashed every byte before
    // this point, so the entries are written from the same files that were
    // validated.
    if let Some(update) = update {
        ensure_payload_unchanged(update.manifest.bytes, &update.source, &update.manifest.file)?;
        let source = std::fs::File::open(&update.source)
            .map_err(|error| PackError::io(&update.source, error))?;
        writer
            .add_file_with(
                &update.manifest.file,
                BufReader::new(source),
                PAYLOAD_ENTRY_COMPRESSION,
            )
            .map_err(|error| PackError::io(destination, error))?;
    }
    for resolved in dlc {
        ensure_payload_unchanged(
            resolved.manifest.bytes,
            &resolved.source,
            &resolved.manifest.file,
        )?;
        let source = std::fs::File::open(&resolved.source)
            .map_err(|error| PackError::io(&resolved.source, error))?;
        writer
            .add_file_with(
                &resolved.manifest.file,
                BufReader::new(source),
                PAYLOAD_ENTRY_COMPRESSION,
            )
            .map_err(|error| PackError::io(destination, error))?;
    }
    let buffered = writer
        .finish()
        .map_err(|error| PackError::io(destination, error))?;
    let mut inner = buffered
        .into_inner()
        .map_err(|error| PackError::io(destination, error.into()))?;
    inner
        .flush()
        .map_err(|error| PackError::io(destination, error))?;
    Ok(())
}

/// Refuse a payload that changed size between the manifest hash pass and the
/// write pass (a cheap guard; the bytes were already hashed once).
fn ensure_payload_unchanged(expected_bytes: u64, source: &Path, entry: &str) -> Result<()> {
    let actual = file_size(source)?;
    if actual != expected_bytes {
        return Err(PackError::invalid(format!(
            "{entry}: the source file changed while the build package was being written ({actual} bytes, expected {expected_bytes}); retry the export"
        )));
    }
    Ok(())
}

fn rom_candidate_for_extension(directory: &Path, title_id: &str, extension: &str) -> PathBuf {
    directory.join(format!("{title_id}.{extension}"))
}

fn is_expected_rom(path: &Path, title_id: &str) -> bool {
    match rom::detect_rom(path) {
        Ok(detected) => detected.title_id == title_id,
        Err(_) => false,
    }
}

fn hash_resolved_rom(source: &Path) -> Result<ResolvedRom> {
    let file_name = gameinfo::game_rom_file_name(source)?;
    let hash = hash_file(source)?;
    Ok(ResolvedRom {
        source: source.to_path_buf(),
        file_name,
        bytes: hash.bytes,
        sha256: hash.sha256,
    })
}

fn resolve_rom(
    root: &Path,
    package_dir: &Path,
    info: &GameInfo,
    queue_entry: Option<&QueueEntry>,
    extra_search_dirs: &[PathBuf],
    warnings: &mut Vec<String>,
) -> Result<Option<ResolvedRom>> {
    let title = info.title_id.as_str();
    // 1. The package's own bundled copy is authoritative when present.
    if let Some(file_name) = &info.rom_file {
        let bundled = package_dir.join(file_name);
        if bundled.is_file() {
            let hash = hash_file(&bundled)?;
            match (&info.rom_sha256, info.rom_bytes) {
                (Some(expected_sha), Some(expected_bytes)) => {
                    if hash.sha256 != *expected_sha || hash.bytes != expected_bytes {
                        return Err(PackError::invalid(format!(
                            "{title}: the bundled ROM {} no longer matches GameInfo.json; re-import it",
                            bundled.display()
                        )));
                    }
                }
                _ => {
                    return Err(PackError::invalid(format!(
                        "{title}: GameInfo.json records romFile but not romSha256/romBytes"
                    )));
                }
            }
            return Ok(Some(ResolvedRom {
                source: bundled,
                file_name: file_name.clone(),
                bytes: hash.bytes,
                sha256: hash.sha256,
            }));
        }
        warnings.push(format!(
            "{title}: the package's bundled ROM copy is missing ({}); looking for the original ROM",
            bundled.display()
        ));
    }
    // 2. The queue records the original ROM path the user imported.
    if let Some(entry) = queue_entry {
        if !entry.rom_path.trim().is_empty() {
            let candidate = PathBuf::from(&entry.rom_path);
            if candidate.is_file() {
                if is_expected_rom(&candidate, title) {
                    return Ok(Some(hash_resolved_rom(&candidate)?));
                }
                warnings.push(format!(
                    "{title}: the queued ROM {} does not belong to this title; skipping it",
                    candidate.display()
                ));
            }
        }
    }
    // 3. Launcher ROM staging directories (workspace/launcher-roms) and the
    //    explicit --rom-dir overrides.
    let mut directories: Vec<PathBuf> = Vec::new();
    directories.push(root.join("launcher-roms"));
    if let Some(parent) = root.parent() {
        directories.push(parent.join("launcher-roms"));
    }
    directories.extend(extra_search_dirs.iter().cloned());
    let mut seen = BTreeSet::new();
    for directory in directories {
        if !seen.insert(directory.clone()) {
            continue;
        }
        for extension in GAME_ROM_EXTENSIONS {
            let candidate = rom_candidate_for_extension(&directory, title, extension);
            if candidate.is_file() && is_expected_rom(&candidate, title) {
                return Ok(Some(hash_resolved_rom(&candidate)?));
            }
        }
    }
    Ok(None)
}

/// Resolve and validate the optional decrypted update payload for an export.
///
/// The launcher passes the identity it recorded for the update the current AOT
/// GamePack was built from; every field is cross-checked against the CIA the CLI
/// actually reads, so a package can never pair the update data with another
/// pack. Encryption, a base/update title mismatch and a base-game mismatch are
/// rejected by the shared inspectors before anything is written.
fn resolve_export_update(
    title_id: &str,
    pack_sha256: &str,
    options: &ExportOptions,
) -> Result<Option<ResolvedUpdate>> {
    let Some(export_update) = &options.update else {
        return Ok(None);
    };
    export_update.aot.validate()?;
    if !export_update.path.is_file() {
        return Err(PackError::invalid(format!(
            "the update CIA to carry does not exist: {}",
            export_update.path.display()
        )));
    }
    let info = crate::update::inspect(&export_update.path)?;
    if info.base_title_id != title_id {
        return Err(PackError::invalid(format!(
            "{}: the update belongs to base title {}, not {title_id}",
            export_update.path.display(),
            info.base_title_id
        )));
    }
    if info.update_title_id != export_update.aot.title_id {
        return Err(PackError::invalid(format!(
            "{}: the update titleID is {} but --aot-update records {}",
            export_update.path.display(),
            info.update_title_id,
            export_update.aot.title_id
        )));
    }
    if info.version != export_update.aot.version {
        return Err(PackError::invalid(format!(
            "{}: the update version is {} but --aot-update records {}",
            export_update.path.display(),
            info.version,
            export_update.aot.version
        )));
    }
    let hash = hash_file(&export_update.path)?;
    if hash.sha256 != export_update.aot.sha256 {
        return Err(PackError::invalid(format!(
            "{}: the update SHA-256 is {} but --aot-update records {}; the GamePack must have been built from this exact update",
            export_update.path.display(),
            hash.sha256,
            export_update.aot.sha256
        )));
    }
    Ok(Some(ResolvedUpdate {
        source: export_update.path.clone(),
        manifest: BuildUpdateRef {
            included: true,
            file: UPDATE_ENTRY_FILE.to_string(),
            title_id: info.update_title_id,
            version: info.version,
            content_count: info.contents.len() as u32,
            content_zero_bytes: info.content_zero_bytes,
            bytes: hash.bytes,
            sha256: hash.sha256,
            aot_pack_sha256: pack_sha256.to_string(),
        },
    }))
}

/// Resolve and validate the optional decrypted DLC payloads for an export.
///
/// DLC is data-only: it is inspected for the title family, decryption and
/// content table, hashed and stored; it never enters the AOT build. Entries are
/// sorted by DLC title id (the manifest is deterministic) and duplicates or more
/// than [MAX_DLC_FILES] files are refused.
fn resolve_export_dlc(title_id: &str, options: &ExportOptions) -> Result<Vec<ResolvedDlc>> {
    if options.dlc.len() > MAX_DLC_FILES {
        return Err(PackError::invalid(format!(
            "{} DLC files were requested; one .32a may carry at most {MAX_DLC_FILES}",
            options.dlc.len()
        )));
    }
    let mut resolved = Vec::with_capacity(options.dlc.len());
    for path in &options.dlc {
        if !path.is_file() {
            return Err(PackError::invalid(format!(
                "the DLC CIA to carry does not exist: {}",
                path.display()
            )));
        }
        let info = crate::dlc::inspect(path)?;
        if info.base_title_id != title_id {
            return Err(PackError::invalid(format!(
                "{}: the DLC belongs to base title {}, not {title_id}",
                path.display(),
                info.base_title_id
            )));
        }
        let hash = hash_file(path)?;
        resolved.push(ResolvedDlc {
            source: path.clone(),
            manifest: BuildDlcRef {
                file: format!("{DLC_DIRECTORY}/{}.cia", info.dlc_title_id),
                title_id: info.dlc_title_id,
                version: info.version,
                content_count: info.contents.len() as u32,
                bytes: hash.bytes,
                sha256: hash.sha256,
            },
        });
    }
    resolved.sort_by(|left, right| left.manifest.title_id.cmp(&right.manifest.title_id));
    for pair in resolved.windows(2) {
        if pair[0].manifest.title_id == pair[1].manifest.title_id {
            return Err(PackError::invalid(format!(
                "the DLC title {} was passed more than once",
                pair[0].manifest.title_id
            )));
        }
    }
    Ok(resolved)
}

/// Refuse a package that could not fit the ZIP32 container.
///
/// The .32a writer deliberately supports no ZIP64 (builder/core/src/zip.rs):
/// every entry and the whole archive must stay below 4 GiB. This runs before the
/// temporary file is created so an oversized export fails with an actionable
/// error instead of a late writer error. The estimate leaves a 0.1% + 1 MiB
/// margin for deflate expansion of incompressible payloads.
fn ensure_zip32_fits(entries: &[(&str, u64)]) -> Result<()> {
    for (name, bytes) in entries {
        if *bytes > ZIP32_MAX_BYTES {
            return Err(PackError::invalid(format!(
                "the .32a container is ZIP32 (no ZIP64 support): the entry {name} is {bytes} bytes and cannot be stored; export the package without update/DLC data or split the game data"
            )));
        }
    }
    let mut total: u64 = 0;
    for (_, bytes) in entries {
        total = total.checked_add(*bytes).ok_or_else(|| {
            PackError::invalid("the .32a payload sizes overflow the ZIP32 size range")
        })?;
    }
    let estimate = total
        .saturating_add(total / 1_000)
        .saturating_add(1024 * 1024);
    if estimate > ZIP32_MAX_BYTES {
        return Err(PackError::invalid(format!(
            "the .32a container is ZIP32 (no ZIP64 support) and cannot exceed 4 GiB; this package would need about {} bytes (payloads plus overhead). Export it without update/DLC data, or use the single-game IPA for this title",
            estimate
        )));
    }
    Ok(())
}

/// Options for `builds sign-draft` (F4b: PC signs an exported device draft).
#[derive(Debug, Clone)]
pub struct SignDraftOptions {
    /// Exported draft `.32a` (`state:"draft"`, origin=device, no signature).
    pub draft: PathBuf,
    /// Signed `GamePack-<TITLEID>.dylib` produced by `PcFreeSelfSigner.TrySelfSign`.
    pub signed_pack: PathBuf,
    /// 10-character Apple Developer Team ID of the target app.
    pub team_id: String,
    /// Lower-case hex SHA-256 of the leaf signing certificate DER.
    pub certificate_sha256: String,
    /// Optional hex serial of the leaf signing certificate.
    pub certificate_serial: Option<String>,
    /// Optional diagnostic bundle id; recorded only when provided (the builder
    /// does not parse CMS; the launcher verifier and the app enforce it).
    pub signature_identifier: Option<String>,
    /// Destination path for the signed v4 `.32a`.
    pub output: PathBuf,
    /// Fixed `signedAt` timestamp for tests (default: now).
    pub signed_at: Option<String>,
    /// Optional override for manifest `builtAt` (default: keep the draft value).
    pub built_at: Option<String>,
}

/// Result of `builds sign-draft`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SignedDraft {
    #[serde(rename = "titleID")]
    pub title_id: String,
    pub display_name: String,
    pub path: String,
    pub bytes: u64,
    pub sha256: String,
    #[serde(rename = "schemaVersion")]
    pub schema_version: u32,
    pub signed: bool,
    pub signer: String,
    #[serde(rename = "teamId")]
    pub team_id: String,
    #[serde(rename = "certificateSha256")]
    pub certificate_sha256: String,
    #[serde(rename = "draftId")]
    pub draft_id: String,
    #[serde(rename = "unsignedPackBytes")]
    pub unsigned_pack_bytes: u64,
    #[serde(rename = "unsignedPackSha256")]
    pub unsigned_pack_sha256: String,
    #[serde(rename = "signedPackBytes")]
    pub signed_pack_bytes: u64,
    #[serde(rename = "signedPackSha256")]
    pub signed_pack_sha256: String,
    #[serde(rename = "romIncluded")]
    pub rom_included: bool,
    pub warnings: Vec<String>,
}

/// State of a draft dylib's code-signature slot.
enum DraftSlot {
    /// No LC_CODE_SIGNATURE / __LINKEDIT draft slot: cannot be re-signed in place.
    Missing,
    /// Adhoc `-adhoc_codesign` draft: LC_CODE_SIGNATURE + __LINKEDIT and a
    /// superblob holding only the adhoc CodeDirectory (slot 0).
    AdhocDraft,
    /// Has a code-signature area, but it is a CMS/developer signature (or a
    /// superblob shape other than the adhoc draft slot): not a valid draft.
    AlreadySigned,
}

fn draft_signature_slot(bytes: &[u8]) -> DraftSlot {
    if bytes.len() < 32 || bytes[0..4] != [0xCF, 0xFA, 0xED, 0xFE] {
        return DraftSlot::Missing;
    }
    let cputype = u32::from_le_bytes(bytes[4..8].try_into().unwrap());
    let filetype = u32::from_le_bytes(bytes[12..16].try_into().unwrap());
    if cputype != 0x0100_000C || filetype != 6 {
        return DraftSlot::Missing;
    }
    let ncmds = u32::from_le_bytes(bytes[16..20].try_into().unwrap());
    let sizeofcmds = u32::from_le_bytes(bytes[20..24].try_into().unwrap());
    let end = 32usize.saturating_add(sizeofcmds as usize);
    if end > bytes.len() {
        return DraftSlot::Missing;
    }
    let mut offset = 32usize;
    let mut has_sig = false;
    let mut has_linkedit = false;
    let mut sig_range: Option<(usize, usize)> = None;
    for _ in 0..ncmds {
        if offset + 8 > end {
            return DraftSlot::Missing;
        }
        let cmd = u32::from_le_bytes(bytes[offset..offset + 4].try_into().unwrap());
        let cmdsize = u32::from_le_bytes(bytes[offset + 4..offset + 8].try_into().unwrap());
        if cmdsize < 8 || offset.saturating_add(cmdsize as usize) > end {
            return DraftSlot::Missing;
        }
        if cmd == 0x1D && cmdsize >= 16 {
            has_sig = true;
            let dataoff = u32::from_le_bytes(bytes[offset + 8..offset + 12].try_into().unwrap());
            let datasize = u32::from_le_bytes(bytes[offset + 12..offset + 16].try_into().unwrap());
            sig_range = Some((dataoff as usize, datasize as usize));
        }
        if cmd == 0x19 && cmdsize >= 72 && &bytes[offset + 8..offset + 24] == b"__LINKEDIT\0\0\0\0\0\0" {
            has_linkedit = true;
        }
        offset += cmdsize as usize;
    }
    if !has_sig || !has_linkedit {
        return DraftSlot::Missing;
    }
    let Some((dataoff, datasize)) = sig_range else {
        return DraftSlot::Missing;
    };
    if datasize < 20 || dataoff.checked_add(datasize).map_or(true, |end| end > bytes.len()) {
        return DraftSlot::AlreadySigned;
    }
    let superblob = &bytes[dataoff..dataoff + datasize];
    let magic = u32::from_be_bytes(superblob[0..4].try_into().unwrap());
    let count = u32::from_be_bytes(superblob[8..12].try_into().unwrap());
    if magic != 0xFADE_0CC0 || count != 1 {
        return DraftSlot::AlreadySigned;
    }
    let blob_type = u32::from_be_bytes(superblob[12..16].try_into().unwrap());
    if blob_type == 0 {
        DraftSlot::AdhocDraft
    } else {
        DraftSlot::AlreadySigned
    }
}

/// Sign a device draft `.32a` into a signed v4 `.32a` (F4b; builder/pack is the
/// single `.32a` writer). The draft must be `state:"draft"`/origin=device with
/// no signature and an adhoc draft dylib carrying a `LC_CODE_SIGNATURE` slot;
/// the signed dylib was produced by the launcher (`PcFreeSelfSigner.TrySelfSign`).
/// Provenance, GameInfo, cover, ROM, update and DLC entries are preserved; the
/// pack record is normalized to the signed bytes and `update.aotPackSha256` is
/// synchronized. Default output is pack-only unless the draft carried a ROM.
pub fn sign_draft(options: &SignDraftOptions) -> Result<SignedDraft> {
    let draft_path = &options.draft;
    if !draft_path.is_file() {
        return Err(PackError::invalid(format!(
            "the draft package does not exist: {}",
            draft_path.display()
        )));
    }
    let signed_at = options.signed_at.clone().unwrap_or_else(now_iso8601_utc);
    if !is_iso8601_utc(&signed_at) {
        return Err(PackError::invalid(format!(
            "signedAt must be an ISO-8601 UTC timestamp like 2026-01-31T12:34:56Z (got {signed_at:?})"
        )));
    }
    if let Some(identifier) = &options.signature_identifier {
        validate_printable_ascii("signatureIdentifier", identifier.trim(), 128)?;
        if identifier.trim().is_empty() {
            return Err(PackError::invalid("signatureIdentifier must not be empty when provided"));
        }
    }
    let file = std::fs::File::open(draft_path).map_err(|error| PackError::io(draft_path, error))?;
    let mut archive = ZipArchive::open(BufReader::new(file))
        .map_err(|error| PackError::io(draft_path, error))?;
    // manifest.json must be the first entry of the draft container.
    let manifest_index = archive.find(MANIFEST_FILE).ok_or_else(|| {
        PackError::invalid(format!("{} has no {MANIFEST_FILE}; it is not a device draft", draft_path.display()))
    })?;
    if archive.entries().first().map(|entry| entry.name.as_str()) != Some(MANIFEST_FILE) {
        return Err(PackError::invalid("draft-invalid: manifest.json must be the first entry of draft.32a"));
    }
    let manifest_bytes = archive
        .read_to_vec(manifest_index)
        .map_err(|error| PackError::io(draft_path, error))?;
    let manifest_text = String::from_utf8(manifest_bytes)
        .map_err(|_| PackError::invalid(format!("{MANIFEST_FILE} is not valid UTF-8")))?;
    let mut manifest = BuildManifest::from_json(&manifest_text, draft_path)?;
    if manifest.schema_version != UNIFIED_BUILD_SCHEMA_VERSION || manifest.state.as_deref() != Some(STATE_DRAFT) {
        return Err(PackError::invalid(
            "draft-invalid: builds sign-draft requires a schemaVersion 4 state=draft package; sign it with the app (F4a) or export a proper draft",
        ));
    }
    if manifest.signature.is_some() {
        return Err(PackError::invalid("draft-invalid: a draft must not carry a signature block"));
    }
    // Entry whitelist of the draft (manifest, pack, GameInfo, optional payloads).
    let mut allowed: BTreeSet<String> = BTreeSet::new();
    allowed.insert(MANIFEST_FILE.to_string());
    allowed.insert(manifest.pack.file.clone());
    allowed.insert(GAME_INFO_FILE.to_string());
    if manifest.cover_sha256.is_some() {
        allowed.insert(COVER_FILE.to_string());
    }
    if let Some(rom_file) = manifest.rom.file.as_deref() {
        allowed.insert(rom_file.to_string());
    }
    if let Some(update) = &manifest.update {
        allowed.insert(update.file.clone());
    }
    for dlc in &manifest.dlc {
        allowed.insert(dlc.file.clone());
    }
    let mut seen: BTreeSet<String> = BTreeSet::new();
    for entry in archive.entries() {
        if entry.is_directory() || !allowed.contains(&entry.name) {
            return Err(PackError::invalid(format!(
                "draft-invalid: {} contains unexpected or directory entry {:?}; refusing to sign an unknown layout",
                draft_path.display(),
                entry.name
            )));
        }
        if !seen.insert(entry.name.clone()) {
            return Err(PackError::invalid(format!(
                "draft-invalid: {} contains the entry {:?} more than once",
                draft_path.display(),
                entry.name
            )));
        }
    }
    for required in [MANIFEST_FILE, manifest.pack.file.as_str(), GAME_INFO_FILE] {
        if !seen.contains(required) {
            return Err(PackError::invalid(format!(
                "draft-invalid: {} is missing the required entry {required:?}",
                draft_path.display()
            )));
        }
    }
    // Draft pack: hash/size + LC_CODE_SIGNATURE/__LINKEDIT draft slot.
    let pack_index = archive.find(&manifest.pack.file).ok_or_else(|| {
        PackError::invalid("draft-invalid: the draft pack entry is missing")
    })?;
    let draft_pack_bytes = archive
        .read_to_vec(pack_index)
        .map_err(|error| PackError::io(draft_path, error))?;
    let draft_pack_sha = sha256_hex(&draft_pack_bytes);
    if draft_pack_bytes.len() as u64 != manifest.pack.bytes || draft_pack_sha != manifest.pack.sha256 {
        return Err(PackError::invalid(format!(
            "draft-invalid: the draft pack is {} bytes / {} but manifest.pack records {} bytes / {}",
            draft_pack_bytes.len(),
            draft_pack_sha,
            manifest.pack.bytes,
            manifest.pack.sha256
        )));
    }
    match draft_signature_slot(&draft_pack_bytes) {
        DraftSlot::AdhocDraft => {}
        DraftSlot::Missing => {
            return Err(PackError::invalid(
                "draft-unsigned-required: the draft pack has no LC_CODE_SIGNATURE / __LINKEDIT draft slot; it cannot be re-signed in place",
            ));
        }
        DraftSlot::AlreadySigned => {
            return Err(PackError::invalid(
                "draft-invalid: the draft pack already carries a CMS/developer signature or a non-adhoc code-signature superblob; drafts must be adhoc -adhoc_codesign only",
            ));
        }
    }
    // Signed pack: arm64 MH_DYLIB with LC_CODE_SIGNATURE; record bytes/sha.
    let signed_macho = inspect_macho_arm64_dylib(&options.signed_pack).map_err(|error| {
        PackError::invalid(format!("signed GamePack {}: {error}", options.signed_pack.display()))
    })?;
    if !signed_macho.has_code_signature {
        return Err(PackError::invalid(format!(
            "signature-mismatch: signed GamePack {} has no LC_CODE_SIGNATURE",
            options.signed_pack.display()
        )));
    }
    let signed_hash = hash_file(&options.signed_pack)?;
    // Build the v4 signed signature block; unsigned* must equal the draft pack.
    let signature = BuildSignatureRef {
        format: SIGNATURE_FORMAT.to_string(),
        kind: SIGNATURE_KIND_DEVELOPMENT.to_string(),
        team_id: options.team_id.trim().to_string(),
        certificate_sha256: options.certificate_sha256.trim().to_ascii_lowercase(),
        certificate_serial: options
            .certificate_serial
            .as_deref()
            .map(str::trim)
            .filter(|value| !value.is_empty())
            .map(str::to_string),
        unsigned_bytes: manifest.pack.bytes,
        unsigned_sha256: manifest.pack.sha256.clone(),
        signer: Some(SIGNER_PC.to_string()),
        signed_at: Some(signed_at),
    };
    signature.validate_v4()?;
    let draft_id = manifest.provenance.as_ref().and_then(|p| p.draft_id.clone()).unwrap_or_default();
    if draft_id != signature.unsigned_sha256 {
        return Err(PackError::invalid(
            "signature-mismatch: provenance.draftId does not equal the draft pack sha256",
        ));
    }
    let title = manifest.title_id.clone();
    let display_name = manifest.display_name.clone();
    if let Some(built_at) = &options.built_at {
        if !is_iso8601_utc(built_at) {
            return Err(PackError::invalid(format!(
                "builtAt must be an ISO-8601 UTC timestamp like 2026-01-31T12:34:56Z (got {built_at:?})"
            )));
        }
        manifest.built_at = built_at.clone();
    }
    manifest.state = Some(STATE_SIGNED.to_string());
    manifest.pack.bytes = signed_hash.bytes;
    manifest.pack.sha256 = signed_hash.sha256.clone();
    manifest.signature = Some(signature.clone());
    if let Some(update) = manifest.update.as_mut() {
        update.aot_pack_sha256 = signed_hash.sha256.clone();
    }
    // Normalize GameInfo.json pack record to the signed pack and re-hash.
    let game_info_index = archive.find(GAME_INFO_FILE).ok_or_else(|| {
        PackError::invalid("draft-invalid: the draft has no GameInfo.json")
    })?;
    let game_info_bytes = archive
        .read_to_vec(game_info_index)
        .map_err(|error| PackError::io(draft_path, error))?;
    if sha256_hex(&game_info_bytes) != manifest.game_info_sha256 {
        return Err(PackError::invalid("draft-invalid: GameInfo.json does not match manifest.gameInfoSha256"));
    }
    let game_info_text = std::str::from_utf8(&game_info_bytes)
        .map_err(|_| PackError::invalid("draft-invalid: GameInfo.json is not valid UTF-8"))?;
    let mut game_info = GameInfo::from_json(game_info_text, draft_path)?;
    if game_info.title_id != manifest.title_id {
        return Err(PackError::invalid(format!(
            "draft-invalid: GameInfo.json belongs to {} but manifest titleID is {}",
            game_info.title_id, manifest.title_id
        )));
    }
    let original_pack = game_info.pack.as_ref().ok_or_else(|| {
        PackError::invalid("draft-invalid: GameInfo.json has no pack record")
    })?;
    if original_pack.sha256 != signature.unsigned_sha256
        || original_pack.bytes != signature.unsigned_bytes
        || original_pack.format != PackFormat::Macho
    {
        return Err(PackError::invalid(format!(
            "draft-invalid: GameInfo.json pack record ({} bytes / {} / {:?}) does not match the draft manifest pack ({} bytes / {})",
            original_pack.bytes, original_pack.sha256, original_pack.format, signature.unsigned_bytes, signature.unsigned_sha256
        )));
    }
    // Normalize to the signed pack through the canonical GameInfo struct so the
    // rewritten JSON keeps the builder's field order and trailing newline.
    game_info.pack = Some(PackFile {
        sha256: signed_hash.sha256.clone(),
        bytes: signed_hash.bytes,
        format: PackFormat::Macho,
    });
    let new_game_info = game_info.to_json()?.into_bytes();
    let new_game_info_sha = sha256_hex(&new_game_info);
    manifest.game_info_sha256 = new_game_info_sha.clone();
    manifest.validate()?;
    let manifest_json = manifest.to_json()?;
    // Write the signed v4 archive atomically, preserving every other entry.
    let output = &options.output;
    if let Some(parent) = output.parent() {
        std::fs::create_dir_all(parent).map_err(|error| PackError::io(parent, error))?;
    }
    let temp_name = output
        .file_name()
        .map(|name| format!(".{}.tmp", name.to_string_lossy()))
        .unwrap_or_else(|| ".sign-draft.tmp".to_string());
    let temporary = output.with_file_name(temp_name);
    remove_if_exists(&temporary)?;
    let write_result = (|| -> Result<()> {
        let out_file = std::fs::File::create(&temporary)
            .map_err(|error| PackError::io(&temporary, error))?;
        let mut writer = ZipWriter::new(BufWriter::new(out_file));
        writer
            .add_data(MANIFEST_FILE, manifest_json.as_bytes())
            .map_err(|error| PackError::io(&temporary, error))?;
        let signed_file = std::fs::File::open(&options.signed_pack)
            .map_err(|error| PackError::io(&options.signed_pack, error))?;
        writer
            .add_file(&manifest.pack.file, BufReader::new(signed_file))
            .map_err(|error| PackError::io(&temporary, error))?;
        writer
            .add_data(GAME_INFO_FILE, &new_game_info)
            .map_err(|error| PackError::io(&temporary, error))?;
        // Copy every optional payload entry from the draft unchanged, in the
        // canonical export order. Payload entries are opaque data here; their
        // hashes were validated by BuildManifest::from_json above.
        let mut payload_names: Vec<String> = Vec::new();
        if manifest.cover_sha256.is_some() {
            payload_names.push(COVER_FILE.to_string());
        }
        if let Some(rom_file) = manifest.rom.file.clone() {
            payload_names.push(rom_file);
        }
        if let Some(update) = &manifest.update {
            payload_names.push(update.file.clone());
        }
        for dlc in &manifest.dlc {
            payload_names.push(dlc.file.clone());
        }
        for name in payload_names {
            let index = archive.find(&name).ok_or_else(|| {
                PackError::invalid(format!("draft-invalid: draft is missing payload entry {name:?}"))
            })?;
            let bytes = archive
                .read_to_vec(index)
                .map_err(|error| PackError::io(draft_path, error))?;
            writer
                .add_data(&name, &bytes)
                .map_err(|error| PackError::io(&temporary, error))?;
        }
        let buffered = writer
            .finish()
            .map_err(|error| PackError::io(&temporary, error))?;
        let mut inner = buffered
            .into_inner()
            .map_err(|error| PackError::io(&temporary, error.into()))?;
        inner.flush().map_err(|error| PackError::io(&temporary, error))?;
        Ok(())
    })();
    if let Err(error) = write_result {
        let _ = std::fs::remove_file(&temporary);
        return Err(error);
    }
    let package_hash = hash_file(&temporary)?;
    replace_file(&temporary, output)?;
    let mut warnings = Vec::new();
    if manifest.rom.included == false {
        warnings.push("the signed package is pack-only; the device must already have the game data under Games/<TITLEID>/".to_string());
    }
    Ok(SignedDraft {
        title_id: title,
        display_name,
        path: path_string(output),
        bytes: package_hash.bytes,
        sha256: package_hash.sha256,
        schema_version: UNIFIED_BUILD_SCHEMA_VERSION,
        signed: true,
        signer: SIGNER_PC.to_string(),
        team_id: signature.team_id.clone(),
        certificate_sha256: signature.certificate_sha256.clone(),
        draft_id,
        unsigned_pack_bytes: signature.unsigned_bytes,
        unsigned_pack_sha256: signature.unsigned_sha256.clone(),
        signed_pack_bytes: signed_hash.bytes,
        signed_pack_sha256: signed_hash.sha256,
        rom_included: manifest.rom.included,
    warnings,
    })
}


/// Options for importing a .32a.
#[derive(Debug, Clone, Default)]
pub struct ImportOptions {
    /// Replace an existing package for the same title ID (unrelated files stay).
    pub replace: bool,
}

/// Import one .32a file into the packages directory of an output root.
pub fn import(root: &Path, package_path: &Path, options: &ImportOptions) -> Result<ImportedBuild> {
    if !package_path.is_file() {
        return Err(PackError::invalid(format!(
            "the build package does not exist: {}",
            package_path.display()
        )));
    }
    if package_path
        .extension()
        .map(|extension| !extension.eq_ignore_ascii_case(BUILD_PACKAGE_EXTENSION))
        .unwrap_or(true)
    {
        return Err(PackError::invalid(format!(
            "{} does not look like a .32a build package",
            package_path.display()
        )));
    }
    let file =
        std::fs::File::open(package_path).map_err(|error| PackError::io(package_path, error))?;
    let mut archive = ZipArchive::open(BufReader::new(file))
        .map_err(|error| PackError::io(package_path, error))?;

    // --- read and validate the manifest -----------------------------------
    let manifest_index = archive.find(MANIFEST_FILE).ok_or_else(|| {
        PackError::invalid(format!(
            "{} has no {MANIFEST_FILE}; it is not a 3ds2apple build package",
            package_path.display()
        ))
    })?;
    {
        let entry = archive
            .entry(manifest_index)
            .ok_or_else(|| PackError::invalid("manifest index is out of range"))?;
        if entry.is_directory() {
            return Err(PackError::invalid(format!(
                "{MANIFEST_FILE} must be a file entry"
            )));
        }
        if entry.uncompressed_size > MAX_MANIFEST_BYTES {
            return Err(PackError::invalid(format!(
                "{MANIFEST_FILE} is {} bytes; the maximum accepted manifest is {}",
                entry.uncompressed_size, MAX_MANIFEST_BYTES
            )));
        }
    }
    let manifest_bytes = archive
        .read_to_vec(manifest_index)
        .map_err(|error| PackError::io(package_path, error))?;
    let manifest_text = String::from_utf8(manifest_bytes)
        .map_err(|_| PackError::invalid(format!("{MANIFEST_FILE} is not valid UTF-8")))?;
    let manifest = BuildManifest::from_json(&manifest_text, package_path)?;
    if manifest.state.as_deref() == Some(STATE_DRAFT) {
        return Err(PackError::invalid(
            "draft-not-signed: this is a device draft (.32a state=draft); sign it with the app (F4a) or via PC (F4b) before importing",
        ));
    }
    let title = manifest.title_id.clone();

    // --- structural validation: only the expected root files ---------------
    let pack_name = manifest.pack.file.clone();
    let mut allowed: BTreeSet<&str> = BTreeSet::new();
    allowed.insert(MANIFEST_FILE);
    allowed.insert(pack_name.as_str());
    allowed.insert(GAME_INFO_FILE);
    if manifest.cover_sha256.is_some() {
        allowed.insert(COVER_FILE);
    }
    if let Some(rom_file) = manifest.rom.file.as_deref() {
        allowed.insert(rom_file);
    }
    if let Some(update) = &manifest.update {
        allowed.insert(update.file.as_str());
    }
    for dlc in &manifest.dlc {
        allowed.insert(dlc.file.as_str());
    }
    let mut seen: BTreeSet<String> = BTreeSet::new();
    for entry in archive.entries() {
        if entry.is_directory() {
            continue;
        }
        if !allowed.contains(entry.name.as_str()) {
            return Err(PackError::invalid(format!(
                "{} contains unexpected entry {:?}; refusing to import an unknown .32a layout",
                package_path.display(),
                entry.name
            )));
        }
        if !seen.insert(entry.name.clone()) {
            return Err(PackError::invalid(format!(
                "{} contains the entry {:?} more than once",
                package_path.display(),
                entry.name
            )));
        }
    }
    let mut required: Vec<&str> = vec![MANIFEST_FILE, pack_name.as_str(), GAME_INFO_FILE];
    if let Some(update) = &manifest.update {
        required.push(update.file.as_str());
    }
    for dlc in &manifest.dlc {
        required.push(dlc.file.as_str());
    }
    for required in required {
        if !seen.contains(required) {
            return Err(PackError::invalid(format!(
                "{} is missing the required entry {required:?}",
                package_path.display()
            )));
        }
    }

    let package_dir = gameinfo::package_dir(root, &title);
    let replaced = package_dir.exists();
    if replaced && !options.replace {
        return Err(PackError::invalid(format!(
            "a package for {title} already exists at {}; pass --replace to overwrite its build files (user data such as pushed ROMs is kept)",
            package_dir.display()
        )));
    }

    // --- stage validated files next to the package --------------------------
    let packages_root = gameinfo::packages_root(root);
    std::fs::create_dir_all(&packages_root).map_err(|error| PackError::io(&packages_root, error))?;
    let staging = packages_root.join(format!(".import-{title}"));
    if staging.exists() {
        std::fs::remove_dir_all(&staging).map_err(|error| PackError::io(&staging, error))?;
    }
    std::fs::create_dir_all(&staging).map_err(|error| PackError::io(&staging, error))?;
    let staged = match import_into_staging(&mut archive, package_path, &manifest, &staging) {
        Ok(staged) => staged,
        Err(error) => {
            let _ = std::fs::remove_dir_all(&staging);
            return Err(error);
        }
    };

    // --- publish: transactional swap of the files this package manages ------
    // The previous managed files (pack/GameInfo/cover/ROM plus update.cia and
    // dlc/, which this importer owns) are moved aside first; the new files are
    // moved in with GameInfo.json last. Any failure - including the queue save -
    // restores the previous state, so an interrupted import never leaves a
    // half-new package behind. Unrelated user files in the package directory are
    // not touched.
    let backup = packages_root.join(format!(".import-{title}.bak"));
    let swap = match swap_in_staged_package(&staging, &package_dir, &backup, &staged) {
        Ok(swap) => swap,
        Err(error) => {
            let _ = std::fs::remove_dir_all(&staging);
            return Err(error);
        }
    };
    let mut warnings = staged.warnings.clone();

    // --- queue/state: a built package the launchers can deploy --------------
    let queue_result = (|| -> Result<()> {
        let mut queue = Queue::load(root)?;
        let existing_rom_path = queue
            .get(&title)
            .map(|entry| entry.rom_path.clone())
            .filter(|path| !path.trim().is_empty());
        let rom_path = match (&staged.rom_file, existing_rom_path) {
            (Some(rom_file), _) => package_dir
                .join(rom_file)
                .display()
                .to_string(),
            (None, existing) => existing.unwrap_or_default(),
        };
        queue.upsert(QueueEntry {
            title_id: title.clone(),
            rom_path,
            display_name: manifest.display_name.clone(),
            product_code: manifest.product_code.clone(),
            slug: plan::slug_for(&manifest.display_name, &title),
            aot_version: manifest.aot_version,
            state: QueueState::Built,
            error: None,
        });
        queue.save(root)
    })();
    if let Err(error) = queue_result {
        rollback_package_swap(&swap);
        let _ = std::fs::remove_dir_all(&staging);
        return Err(error);
    }
    commit_package_swap(&swap);
    let _ = std::fs::remove_dir_all(&staging);

    if staged.rom_file.is_none() {
        warnings.push(
            "the imported build package does not contain game data; deploying it needs the original ROM".to_string(),
        );
    }
    if staged.update_file.is_some() {
        warnings.push(
            "the imported build package carries the decrypted update CIA; place it in the launcher workspace updates directory before deploying".to_string(),
        );
    }
    if !staged.dlc_files.is_empty() {
        warnings.push(format!(
            "the imported build package carries {} decrypted DLC file(s), data-only; place them in the launcher workspace dlc directory before deploying",
            staged.dlc_files.len()
        ));
    }
    if replaced {
        warnings.push(format!(
            "replaced the existing package metadata for {title}; unrelated files in the package directory were kept"
        ));
    }
    Ok(ImportedBuild {
        title_id: title,
        display_name: manifest.display_name.clone(),
        path: path_string(package_path),
        package_dir: path_string(&package_dir),
        pack_bytes: manifest.pack.bytes,
        pack_sha256: manifest.pack.sha256.clone(),
        schema_version: manifest.schema_version,
        signed: manifest.signature.is_some(),
        signature: manifest.signature.clone(),
        rom_included: staged.rom_file.is_some(),
        update: manifest.update.clone(),
        dlc: manifest.dlc.clone(),
        dlc_bytes: manifest.dlc.iter().map(|dlc| dlc.bytes).sum(),
        replaced,
        warnings,
    })
}

struct StagedImport {
    cover_file: Option<String>,
    rom_file: Option<String>,
    update_file: Option<String>,
    /// Entry names relative to the package directory, e.g. `dlc/<TITLE>.cia`.
    dlc_files: Vec<String>,
    warnings: Vec<String>,
}

/// A package swap that is completed but not committed yet: the previous managed
/// files live in `backup`, the new files are in the package directory.
struct PackageSwap {
    backup: PathBuf,
    package_dir: PathBuf,
    package_existed: bool,
    placed: Vec<PathBuf>,
    /// Relative names of the previous managed files/directories in `backup`.
    backed_up: Vec<PathBuf>,
    created_dirs: Vec<PathBuf>,
}

/// Move the staged files into the package directory, moving the previous managed
/// files aside first. `GameInfo.json` is moved last (the manifest marks a
/// complete push, the same rule as the launcher's device push). Returns the swap
/// so the caller can commit it after the queue state is saved, or roll it back.
fn swap_in_staged_package(
    staging: &Path,
    package_dir: &Path,
    backup: &Path,
    staged: &StagedImport,
) -> Result<PackageSwap> {
    let mut files: Vec<(String, PathBuf)> =
        vec![(GAME_PACK_FILE.to_string(), staging.join(GAME_PACK_FILE))];
    if let Some(cover) = &staged.cover_file {
        files.push((cover.clone(), staging.join(cover)));
    }
    if let Some(rom) = &staged.rom_file {
        files.push((rom.clone(), staging.join(rom)));
    }
    if let Some(update) = &staged.update_file {
        files.push((update.clone(), staging.join(update)));
    }
    for dlc in &staged.dlc_files {
        files.push((dlc.clone(), staging.join(dlc)));
    }
    // The manifest goes last: a package can never look complete while some of
    // its payloads are still the previous ones.
    files.push((GAME_INFO_FILE.to_string(), staging.join(GAME_INFO_FILE)));

    // update.cia and dlc/ are managed by this importer even when the new package
    // does not carry them, so a v2 package replaced by a v1 package does not keep
    // stale schema-2 payloads in the package directory.
    let mut destinations: Vec<String> = files.iter().map(|(name, _)| name.clone()).collect();
    for always in [UPDATE_ENTRY_FILE, DLC_DIRECTORY] {
        if !destinations.iter().any(|name| name == always) {
            destinations.push(always.to_string());
        }
    }
    destinations.sort();
    destinations.dedup();

    // A previous import that crashed between "backup the old files" and
    // "commit" leaves .import-<TITLE>.bak behind; restore it before starting a
    // new swap so a crashed run can never wedge the package directory.
    recover_interrupted_swap(package_dir, backup)?;
    std::fs::create_dir_all(backup).map_err(|error| PackError::io(backup, error))?;

    let package_existed = package_dir.exists();
    if let Err(error) = std::fs::create_dir_all(package_dir) {
        // Nothing was moved yet: drop the empty backup directory and report.
        let _ = std::fs::remove_dir_all(backup);
        return Err(PackError::io(package_dir, error));
    }

    let mut swap = PackageSwap {
        backup: backup.to_path_buf(),
        package_dir: package_dir.to_path_buf(),
        package_existed,
        placed: Vec::new(),
        backed_up: Vec::new(),
        created_dirs: Vec::new(),
    };

    // 1) Move every existing managed destination into the backup directory.
    for destination in &destinations {
        let path = package_dir.join(destination);
        if !path.exists() {
            continue;
        }
        let backup_target = backup.join(destination);
        if let Some(parent) = backup_target.parent() {
            if let Err(error) = std::fs::create_dir_all(parent) {
                rollback_package_swap(&swap);
                return Err(PackError::io(parent, error));
            }
        }
        if let Err(error) = std::fs::rename(&path, &backup_target) {
            rollback_package_swap(&swap);
            return Err(PackError::io(&path, error));
        }
        swap.backed_up.push(PathBuf::from(destination));
    }

    // 2) Move the validated new files in (GameInfo.json is last).
    for (destination, source) in files {
        let target = package_dir.join(&destination);
        if let Some(parent) = target.parent() {
            if !parent.exists() {
                if let Err(error) = std::fs::create_dir_all(parent) {
                    rollback_package_swap(&swap);
                    return Err(PackError::io(parent, error));
                }
                swap.created_dirs.push(parent.to_path_buf());
            }
        }
        if let Err(error) = std::fs::rename(&source, &target) {
            rollback_package_swap(&swap);
            return Err(PackError::io(&target, error));
        }
        swap.placed.push(target);
    }
    Ok(swap)
}

/// Restore the package directory to the state before [`swap_in_staged_package`].
fn rollback_package_swap(swap: &PackageSwap) {
    let package_dir = &swap.package_dir;
    for placed in swap.placed.iter().rev() {
        if placed.is_file() {
            let _ = std::fs::remove_file(placed);
        }
    }
    for directory in swap.created_dirs.iter().rev() {
        // Only removes an empty directory; user files are never removed.
        let _ = std::fs::remove_dir(directory);
    }
    for relative in swap.backed_up.iter().rev() {
        let source = swap.backup.join(relative);
        let target = package_dir.join(relative);
        if let Some(parent) = target.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        let _ = std::fs::rename(&source, &target);
    }
    if !swap.package_existed {
        let _ = std::fs::remove_dir(package_dir);
    }
    let _ = std::fs::remove_dir_all(&swap.backup);
}

/// Drop the backup of a committed swap.
fn commit_package_swap(swap: &PackageSwap) {
    let _ = std::fs::remove_dir_all(&swap.backup);
}

/// Restore the files of a previous, interrupted package swap.
///
/// The swap moves the previous managed files into `.import-<TITLE>.bak` before
/// moving the new ones in. A process crash in that window leaves the backup
/// directory behind; this restores its files over the package directory (the new
/// import then backs them up again normally) so an interrupted import can never
/// leave a package without its GameInfo/pack.
fn recover_interrupted_swap(package_dir: &Path, backup: &Path) -> Result<()> {
    if !backup.exists() {
        return Ok(());
    }
    restore_directory(backup, backup, package_dir)?;
    let _ = std::fs::remove_dir_all(backup);
    Ok(())
}

/// Move every file under `source` to `target_root` (relative paths preserved),
/// replacing a file or managed directory that is already there.
fn restore_directory(source: &Path, directory: &Path, target_root: &Path) -> Result<()> {
    let entries = std::fs::read_dir(directory).map_err(|error| PackError::io(directory, error))?;
    for entry in entries {
        let entry = entry.map_err(|error| PackError::io(directory, error))?;
        let path = entry.path();
        let relative = path
            .strip_prefix(source)
            .map_err(|_| PackError::invalid("backup path escapes the import backup directory"))?
            .to_path_buf();
        let target = target_root.join(&relative);
        if path.is_dir() {
            restore_directory(source, &path, target_root)?;
            std::fs::remove_dir(&path).map_err(|error| PackError::io(&path, error))?;
        } else {
            if target.exists() {
                if target.is_dir() {
                    std::fs::remove_dir_all(&target)
                        .map_err(|error| PackError::io(&target, error))?;
                } else {
                    std::fs::remove_file(&target).map_err(|error| PackError::io(&target, error))?;
                }
            }
            if let Some(parent) = target.parent() {
                std::fs::create_dir_all(parent).map_err(|error| PackError::io(parent, error))?;
            }
            std::fs::rename(&path, &target).map_err(|error| PackError::io(&target, error))?;
        }
    }
    Ok(())
}

fn copy_archive_entry(
    archive: &mut ZipArchive<BufReader<std::fs::File>>,
    name: &str,
    destination: &Path,
) -> Result<builder_core::hash::HashResult> {
    let index = archive.find(name).ok_or_else(|| {
        PackError::invalid(format!("the build package is missing the entry {name:?}"))
    })?;
    let file =
        std::fs::File::create(destination).map_err(|error| PackError::io(destination, error))?;
    let mut buffered = BufWriter::new(file);
    let mut hashing = HashingWriter::new(&mut buffered);
    archive
        .copy_to(index, &mut hashing)
        .map_err(|error| PackError::io(destination, error))?;
    hashing
        .flush()
        .map_err(|error| PackError::io(destination, error))?;
    let sha256 = hashing.finish();
    buffered
        .flush()
        .map_err(|error| PackError::io(destination, error))?;
    let bytes = file_size(destination)?;
    Ok(builder_core::hash::HashResult { sha256, bytes })
}

fn import_into_staging(
    archive: &mut ZipArchive<BufReader<std::fs::File>>,
    package_path: &Path,
    manifest: &BuildManifest,
    staging: &Path,
) -> Result<StagedImport> {
    let title = &manifest.title_id;
    let mut warnings = Vec::new();

    // --- GamePack: hash + size + Mach-O magic ------------------------------
    let pack_stage = staging.join(GAME_PACK_FILE);
    let pack_hash = copy_archive_entry(archive, &manifest.pack.file, &pack_stage)?;
    if pack_hash.bytes != manifest.pack.bytes || pack_hash.sha256 != manifest.pack.sha256 {
        return Err(PackError::invalid(format!(
            "{title}: the GamePack inside {} is {} bytes / {} but manifest.json records {} bytes / {}",
            package_path.display(),
            pack_hash.bytes,
            pack_hash.sha256,
            manifest.pack.bytes,
            manifest.pack.sha256
        )));
    }
    let mut prefix = [0_u8; 8];
    {
        use std::io::Read;
        let mut file =
            std::fs::File::open(&pack_stage).map_err(|error| PackError::io(&pack_stage, error))?;
        let read = file
            .read(&mut prefix)
            .map_err(|error| PackError::io(&pack_stage, error))?;
        if read < 4 || !gameinfo::looks_like_macho(&prefix[..read]) {
            return Err(PackError::invalid(format!(
                "{title}: the GamePack inside the build package is not a Mach-O dylib"
            )));
        }
    }
    // Schema v3 (PC-free signed package): the entry must be a thin arm64
    // MH_DYLIB with LC_CODE_SIGNATURE. Cryptographic verification (CMS
    // certificate/team) is done by the launcher export and by the device
    // importer; the desktop importer refuses structurally unsigned files.
    if manifest.schema_version >= SIGNED_BUILD_SCHEMA_VERSION {
        let macho = inspect_macho_arm64_dylib(&pack_stage).map_err(|error| {
            PackError::invalid(format!("{title}: signed GamePack: {error}"))
        })?;
        if !macho.has_code_signature {
            return Err(PackError::invalid(format!(
                "{title}: the signed GamePack inside the build package has no LC_CODE_SIGNATURE"
            )));
        }
    }

    // --- GameInfo.json -----------------------------------------------------
    let game_info_index = archive
        .find(GAME_INFO_FILE)
        .ok_or_else(|| PackError::invalid(format!("the build package has no {GAME_INFO_FILE}")))?;
    let game_info_bytes = archive
        .read_to_vec(game_info_index)
        .map_err(|error| PackError::io(package_path, error))?;
    if sha256_hex(&game_info_bytes) != manifest.game_info_sha256 {
        return Err(PackError::invalid(format!(
            "{title}: {GAME_INFO_FILE} inside the build package does not match manifest.gameInfoSha256"
        )));
    }
    let game_info_text = String::from_utf8(game_info_bytes.clone())
        .map_err(|_| PackError::invalid(format!("{title}: {GAME_INFO_FILE} is not valid UTF-8")))?;
    let game_info = GameInfo::from_json(&game_info_text, package_path)?;
    if game_info.title_id != manifest.title_id {
        return Err(PackError::invalid(format!(
            "{title}: {GAME_INFO_FILE} belongs to {}",
            game_info.title_id
        )));
    }
    let game_info_pack = game_info.pack.clone().ok_or_else(|| {
        PackError::invalid(format!(
            "{title}: {GAME_INFO_FILE} has no pack record; the .32a is corrupt"
        ))
    })?;
    if game_info_pack.sha256 != manifest.pack.sha256
        || game_info_pack.bytes != manifest.pack.bytes
        || game_info_pack.format != PackFormat::Macho
    {
        return Err(PackError::invalid(format!(
            "{title}: {GAME_INFO_FILE} pack record does not match manifest.json"
        )));
    }

    // --- optional cover ----------------------------------------------------
    let cover_file = match &manifest.cover_sha256 {
        Some(expected_sha) => {
            let staged = staging.join(COVER_FILE);
            let hash = copy_archive_entry(archive, COVER_FILE, &staged)?;
            if &hash.sha256 != expected_sha {
                return Err(PackError::invalid(format!(
                    "{title}: {COVER_FILE} inside the build package does not match manifest.coverSha256"
                )));
            }
            if game_info.cover_path.as_deref() != Some(COVER_FILE) {
                return Err(PackError::invalid(format!(
                    "{title}: manifest.json includes a cover but {GAME_INFO_FILE} does not record coverPath {COVER_FILE}"
                )));
            }
            Some(COVER_FILE.to_string())
        }
        None => {
            if game_info.cover_path.is_some() {
                return Err(PackError::invalid(format!(
                    "{title}: {GAME_INFO_FILE} records a cover but manifest.json has no coverSha256"
                )));
            }
            None
        }
    };

    // --- optional bundled ROM ----------------------------------------------
    let rom_file = match (&manifest.rom.included, manifest.rom.file.as_deref()) {
        (true, Some(rom_name)) => {
            let expected_sha = manifest.rom.sha256.as_deref().unwrap_or_default();
            let expected_bytes = manifest.rom.bytes.unwrap_or(0);
            let staged = staging.join(rom_name);
            let hash = copy_archive_entry(archive, rom_name, &staged)?;
            if hash.bytes != expected_bytes || hash.sha256 != expected_sha {
                return Err(PackError::invalid(format!(
                    "{title}: {rom_name} inside the build package does not match manifest.rom"
                )));
            }
            let detected = rom::detect_rom(&staged)?;
            if detected.title_id != manifest.title_id {
                return Err(PackError::invalid(format!(
                    "{title}: the bundled ROM belongs to {}",
                    detected.title_id
                )));
            }
            match (
                game_info.rom_file.as_deref(),
                game_info.rom_sha256.as_deref(),
                game_info.rom_bytes,
            ) {
                (Some(file), Some(sha), Some(bytes))
                    if file == rom_name && sha == expected_sha && bytes == expected_bytes => {}
                _ => {
                    return Err(PackError::invalid(format!(
                        "{title}: {GAME_INFO_FILE} ROM record does not match manifest.rom"
                    )));
                }
            }
            Some(rom_name.to_string())
        }
        (false, _) => {
            if game_info.rom_file.is_some() {
                return Err(PackError::invalid(format!(
                    "{title}: {GAME_INFO_FILE} records a bundled ROM but manifest.json says rom.included is false"
                )));
            }
            warnings.push(format!(
                "{title}: the build package has no bundled ROM; deploying it needs the original ROM"
            ));
            None
        }
        (true, None) => {
            return Err(PackError::invalid(format!(
                "{title}: manifest.json says rom.included is true but lists no rom.file"
            )));
        }
    };

    // --- optional decrypted update CIA (schema v2) --------------------------
    let update_file = match &manifest.update {
        Some(update) => {
            let staged = staging.join(&update.file);
            let hash = copy_archive_entry(archive, &update.file, &staged)?;
            if hash.bytes != update.bytes || hash.sha256 != update.sha256 {
                return Err(PackError::invalid(format!(
                    "{title}: {} inside the build package does not match manifest.update ({} bytes / {}, expected {} bytes / {})",
                    update.file, hash.bytes, hash.sha256, update.bytes, update.sha256
                )));
            }
            let inspected = crate::update::inspect(&staged)?;
            if inspected.base_title_id != *title {
                return Err(PackError::invalid(format!(
                    "{title}: the carried update belongs to base title {}",
                    inspected.base_title_id
                )));
            }
            if inspected.update_title_id != update.title_id
                || inspected.version != update.version
                || inspected.contents.len() as u32 != update.content_count
                || inspected.content_zero_bytes != update.content_zero_bytes
            {
                return Err(PackError::invalid(format!(
                    "{title}: the carried update CIA does not match manifest.update (titleID/version/content table)"
                )));
            }
            if inspected.encrypted {
                return Err(PackError::invalid(format!(
                    "{title}: the carried update CIA is encrypted; only decrypted updates are accepted"
                )));
            }
            Some(update.file.clone())
        }
        None => None,
    };

    // --- optional decrypted DLC CIAs (schema v2, data-only) -----------------
    let mut dlc_files = Vec::with_capacity(manifest.dlc.len());
    for dlc in &manifest.dlc {
        let destination = staging.join(&dlc.file);
        if let Some(parent) = destination.parent() {
            std::fs::create_dir_all(parent).map_err(|error| PackError::io(parent, error))?;
        }
        let hash = copy_archive_entry(archive, &dlc.file, &destination)?;
        if hash.bytes != dlc.bytes || hash.sha256 != dlc.sha256 {
            return Err(PackError::invalid(format!(
                "{title}: {} inside the build package does not match manifest.dlc ({} bytes / {}, expected {} bytes / {})",
                dlc.file, hash.bytes, hash.sha256, dlc.bytes, dlc.sha256
            )));
        }
        let inspected = crate::dlc::inspect(&destination)?;
        if inspected.base_title_id != *title || inspected.dlc_title_id != dlc.title_id {
            return Err(PackError::invalid(format!(
                "{title}: the carried DLC {} belongs to base title {} / DLC {}",
                dlc.file, inspected.base_title_id, inspected.dlc_title_id
            )));
        }
        if inspected.version != dlc.version
            || inspected.contents.len() as u32 != dlc.content_count
        {
            return Err(PackError::invalid(format!(
                "{title}: the carried DLC {} does not match manifest.dlc (version/content count)",
                dlc.file
            )));
        }
        if inspected.encrypted {
            return Err(PackError::invalid(format!(
                "{title}: the carried DLC {} is encrypted; only decrypted DLC is accepted",
                dlc.file
            )));
        }
        dlc_files.push(dlc.file.clone());
    }

    // The launcher may have written the update identity into the packaged
    // GameInfo.json when it built the update GamePack; when that record exists it
    // must agree with manifest.update, otherwise the package would contain two
    // different update identities.
    validate_game_info_update_record(&game_info_bytes, manifest)?;

    // --- GameInfo.json (staged last) ---------------------------------------
    std::fs::write(staging.join(GAME_INFO_FILE), &game_info_bytes)
        .map_err(|error| PackError::io(staging.join(GAME_INFO_FILE), error))?;
    Ok(StagedImport {
        cover_file,
        rom_file,
        update_file,
        dlc_files,
        warnings,
    })
}

/// Cross-check the optional `update` block the launcher wrote into the packaged
/// GameInfo.json (kept at the JSON level so the Rust GameInfo schema stays v1).
///
/// A record that exists but disagrees with the manifest is refused: the manifest
/// is the authoritative identity and two disagreeing sources must never be
/// imported. A GameInfo.update record without a manifest update entry is also
/// refused (the imported package would claim an update-built pack with no data).
fn validate_game_info_update_record(game_info_bytes: &[u8], manifest: &BuildManifest) -> Result<()> {
    let value: serde_json::Value = serde_json::from_slice(game_info_bytes).map_err(|error| {
        PackError::invalid(format!("{GAME_INFO_FILE} is not valid JSON: {error}"))
    })?;
    let Some(record) = value.get("update") else {
        return Ok(());
    };
    if record.is_null() {
        return Ok(());
    }
    let record = record.as_object().ok_or_else(|| {
        PackError::invalid(format!(
            "{GAME_INFO_FILE} update record is not a JSON object"
        ))
    })?;
    let Some(update) = &manifest.update else {
        return Err(PackError::invalid(format!(
            "{GAME_INFO_FILE} records an update but manifest.json has no update entry; the build package is inconsistent"
        )));
    };
    let recorded_title = record.get("titleID").and_then(|value| value.as_str());
    if let Some(recorded_title) = recorded_title {
        if !recorded_title.eq_ignore_ascii_case(&update.title_id) {
            return Err(PackError::invalid(format!(
                "{GAME_INFO_FILE} update titleID {recorded_title} does not match manifest.update {}",
                update.title_id
            )));
        }
    }
    if let Some(recorded_version) = record.get("version").and_then(|value| value.as_u64()) {
        if recorded_version != u64::from(update.version) {
            return Err(PackError::invalid(format!(
                "{GAME_INFO_FILE} update version {recorded_version} does not match manifest.update {}",
                update.version
            )));
        }
    }
    if let Some(recorded_bytes) = record.get("bytes").and_then(|value| value.as_u64()) {
        if recorded_bytes != update.bytes {
            return Err(PackError::invalid(format!(
                "{GAME_INFO_FILE} update bytes {recorded_bytes} do not match manifest.update {}",
                update.bytes
            )));
        }
    }
    if let Some(recorded_sha) = record.get("sha256").and_then(|value| value.as_str()) {
        if !recorded_sha.eq_ignore_ascii_case(&update.sha256) {
            return Err(PackError::invalid(format!(
                "{GAME_INFO_FILE} update sha256 {recorded_sha} does not match manifest.update {}",
                update.sha256
            )));
        }
    }
    Ok(())
}

/// List every .32a in the builds directory with its manifest metadata.
pub fn list(root: &Path) -> Result<(Vec<BuildSummary>, Vec<(PathBuf, String)>)> {
    let directory = builds_root(root);
    let entries = match std::fs::read_dir(&directory) {
        Ok(entries) => entries,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            return Ok((Vec::new(), Vec::new()))
        }
        Err(error) => return Err(PackError::io(&directory, error)),
    };
    let mut paths: Vec<PathBuf> = Vec::new();
    for entry in entries {
        let entry = entry.map_err(|error| PackError::io(&directory, error))?;
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        let is_build = path
            .extension()
            .map(|extension| extension.eq_ignore_ascii_case(BUILD_PACKAGE_EXTENSION))
            .unwrap_or(false);
        if is_build {
            paths.push(path);
        }
    }
    paths.sort();
    let mut summaries = Vec::new();
    let mut errors = Vec::new();
    for path in paths {
        match summarize_build(&path) {
            Ok(summary) => summaries.push(summary),
            Err(error) => errors.push((path, error.to_string())),
        }
    }
    Ok((summaries, errors))
}

fn summarize_build(path: &Path) -> Result<BuildSummary> {
    let bytes = file_size(path)?;
    let file = std::fs::File::open(path).map_err(|error| PackError::io(path, error))?;
    let mut archive =
        ZipArchive::open(BufReader::new(file)).map_err(|error| PackError::io(path, error))?;
    let index = archive
        .find(MANIFEST_FILE)
        .ok_or_else(|| PackError::invalid(format!("{} has no {MANIFEST_FILE}", path.display())))?;
    {
        let entry = archive
            .entry(index)
            .ok_or_else(|| PackError::invalid("manifest index is out of range"))?;
        if entry.uncompressed_size > MAX_MANIFEST_BYTES {
            return Err(PackError::invalid(format!(
                "{} has an oversized {MANIFEST_FILE}",
                path.display()
            )));
        }
    }
    let manifest_bytes = archive
        .read_to_vec(index)
        .map_err(|error| PackError::io(path, error))?;
    let text = String::from_utf8(manifest_bytes)
        .map_err(|_| PackError::invalid(format!("{} has a non-UTF-8 manifest", path.display())))?;
    let manifest = BuildManifest::from_json(&text, path)?;
    Ok(BuildSummary {
        title_id: manifest.title_id.clone(),
        display_name: manifest.display_name.clone(),
        path: path_string(path),
        bytes,
        schema_version: manifest.schema_version,
        aot_version: manifest.aot_version,
        built_at: manifest.built_at.clone(),
        platform: manifest.platform.clone(),
        app_version: manifest.app_version.clone(),
        rom_included: manifest.rom.included,
        update_included: manifest.update.is_some(),
        update_version: manifest.update.as_ref().map(|update| update.version),
        dlc_count: manifest.dlc.len(),
        dlc_bytes: manifest.dlc.iter().map(|dlc| dlc.bytes).sum(),
        pack_bytes: manifest.pack.bytes,
        pack_sha256: manifest.pack.sha256.clone(),
        signed: manifest.signature.is_some(),
        team_id: manifest.signature.as_ref().map(|signature| signature.team_id.clone()),
        certificate_sha256: manifest
            .signature
            .as_ref()
            .map(|signature| signature.certificate_sha256.clone()),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::gameinfo::CoverSource;
    use crate::rom::test_support::{synthetic_cia, synthetic_ncsd, write_rom};
    use tempfile::tempdir;

    const TITLE_ID: &str = "0004000000055E00";

    fn fake_macho() -> Vec<u8> {
        let mut bytes: Vec<u8> = (0..4096).map(|index| (index * 7) as u8).collect();
        bytes[..4].copy_from_slice(&[0xCF, 0xFA, 0xED, 0xFE]);
        bytes
    }

    fn make_package(root: &Path, with_rom: bool, with_cover: bool) -> PathBuf {
        std::fs::create_dir_all(root).unwrap();
        let rom_path = root.join("ExampleGame.cci");
        write_rom(
            &rom_path,
            &synthetic_ncsd(0x0004_0000_0005_5E00, "CTR-T-EXMP", 8),
        );
        let rom = rom::detect_rom(&rom_path).unwrap();
        let mut info = GameInfo::new(&rom, "Example Game", "CTR-T-EXMP", 1).unwrap();
        let package_dir = gameinfo::package_dir(root, TITLE_ID);
        std::fs::create_dir_all(&package_dir).unwrap();
        if with_cover {
            std::fs::write(package_dir.join(COVER_FILE), b"fake-png-cover-bytes").unwrap();
            info.cover_path = Some(COVER_FILE.to_string());
            info.cover_source = Some(CoverSource::Smdh);
        }
        info.write(&package_dir).unwrap();
        let fake_pack = root.join("fake-GamePack.dylib");
        std::fs::write(&fake_pack, fake_macho()).unwrap();
        gameinfo::install_pack(&package_dir, &fake_pack).unwrap();
        if with_rom {
            gameinfo::install_rom(&package_dir, &rom_path).unwrap();
        }
        package_dir
    }

    fn base_options() -> ExportOptions {
        ExportOptions {
            app_version: "0.2.2".to_string(),
            launcher_version: "test-launcher/0.2.2".to_string(),
            toolchain: BuildToolchain {
                clang: "23.1.7".to_string(),
                llvm: "23.1.7".to_string(),
            },
            built_at: Some("2026-01-02T03:04:05Z".to_string()),
            ..Default::default()
        }
    }

    fn sample_manifest() -> BuildManifest {
        BuildManifest {
            format: BUILD_FORMAT.to_string(),
            schema_version: MIN_BUILD_SCHEMA_VERSION,
            state: None,
            title_id: TITLE_ID.to_string(),
            display_name: "Example Game".to_string(),
            product_code: "CTR-T-EXMP".to_string(),
            aot_version: 1,
            app_version: "0.2.2".to_string(),
            built_at: "2026-01-02T03:04:05Z".to_string(),
            platform: "windows".to_string(),
            toolchain: BuildToolchain {
                clang: "23.1.7".to_string(),
                llvm: "23.1.7".to_string(),
            },
            build_options: BuildOptions::default(),
            pack: BuildPackRef {
                file: pack_file_name(TITLE_ID),
                bytes: 4096,
                sha256: "a".repeat(64),
                format: PACK_FORMAT_MACHO.to_string(),
                abi_version: GAMEPACK_ABI_VERSION,
            },
            signature: None,
            provenance: None,
            game_info_sha256: "b".repeat(64),
            cover_sha256: None,
            rom: default_absent_rom(),
            update: None,
            dlc: Vec::new(),
            source_launcher: SourceLauncher {
                os: "windows".to_string(),
                version: "0.2.2".to_string(),
            },
        }
    }

    fn rewrite_zip(
        source: &Path,
        destination: &Path,
        mutate: impl Fn(&str, Vec<u8>) -> Vec<u8>,
    ) {
        let file = std::fs::File::open(source).unwrap();
        let mut archive = ZipArchive::open(BufReader::new(file)).unwrap();
        let names: Vec<String> = archive
            .entries()
            .iter()
            .map(|entry| entry.name.clone())
            .collect();
        let output = std::fs::File::create(destination).unwrap();
        let mut writer = ZipWriter::new(BufWriter::new(output));
        for name in names {
            let index = archive.find(&name).unwrap();
            let bytes = archive.read_to_vec(index).unwrap();
            let bytes = mutate(&name, bytes);
            writer.add_data(&name, &bytes).unwrap();
        }
        let mut buffered = writer.finish().unwrap();
        buffered.flush().unwrap();
    }

    #[test]
    fn timestamps_and_names_are_canonical() {
        assert_eq!(format_iso8601_utc(0), "1970-01-01T00:00:00Z");
        assert_eq!(format_iso8601_utc(1_700_000_000), "2023-11-14T22:13:20Z");
        assert!(is_iso8601_utc("2026-01-02T03:04:05Z"));
        assert!(!is_iso8601_utc("2026-01-02 03:04:05"));
        assert!(!is_iso8601_utc("2026-01-02T03:04:05"));
        assert_eq!(
            build_package_file_name("Example Game", TITLE_ID),
            "0004000000055E00-Example Game.32a"
        );
        assert_eq!(
            sanitize_file_name("Example/Game: Demo?*"),
            "Example_Game_ Demo__"
        );
        assert_eq!(sanitize_file_name("  "), "game");
        assert_eq!(
            pack_file_name(TITLE_ID),
            "GamePack-0004000000055E00.dylib"
        );
        assert_eq!(BuildOptions::default().cache_marker(), "opt=O2;lto=0;fastmath=0");
    }

    #[test]
    fn manifest_validation_rejects_bad_fields() {
        let manifest = sample_manifest();
        manifest.validate().unwrap();
        let json = manifest.to_json().unwrap();
        let parsed: serde_json::Value = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed["format"], BUILD_FORMAT);
        assert_eq!(parsed["schemaVersion"], 1);
        assert_eq!(parsed["titleID"], TITLE_ID);
        assert_eq!(parsed["pack"]["abiVersion"], 1);
        assert_eq!(parsed["buildOptions"]["optLevel"], "O2");
        assert!(parsed["rom"]["included"].as_bool().unwrap() == false);

        let mut bad = sample_manifest();
        bad.format = "other".to_string();
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.schema_version = BUILD_SCHEMA_VERSION + 1;
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.title_id = "0004000000055e00".to_string();
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.pack.bytes = 0;
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.pack.sha256 = "A".repeat(64);
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.build_options.opt_level = "O4".to_string();
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.built_at = "yesterday".to_string();
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.rom.included = true;
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.display_name = String::new();
        assert!(bad.validate().is_err());
        let mut bad = sample_manifest();
        bad.pack.abi_version = GAMEPACK_ABI_VERSION + 1;
        assert!(bad.validate().is_err());
        let parsed = BuildManifest::from_json(&json, Path::new("manifest.json")).unwrap();
        assert_eq!(parsed, manifest);
    }

    #[test]
    fn export_and_import_round_trip() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root1");
        make_package(&root, true, true);
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &base_options()).unwrap();
        assert!(report.errors.is_empty(), "{:?}", report.errors);
        assert_eq!(report.builds.len(), 1);
        let build = &report.builds[0];
        assert!(build.rom_included);
        assert!(Path::new(&build.path).is_file());
        assert!(build.path.ends_with("0004000000055E00-Example Game.32a"));
        assert_eq!(build.title_id, TITLE_ID);
        assert!(report.output_dir.ends_with("builds"));

        let (summaries, errors) = list(&root).unwrap();
        assert!(errors.is_empty());
        assert_eq!(summaries.len(), 1);
        assert_eq!(summaries[0].title_id, TITLE_ID);
        assert!(summaries[0].rom_included);
        // No payloads: the package stays schema v1 so older launchers can read it.
        assert_eq!(summaries[0].schema_version, MIN_BUILD_SCHEMA_VERSION);
        assert!(!summaries[0].update_included);
        assert_eq!(summaries[0].update_version, None);
        assert_eq!(summaries[0].dlc_count, 0);
        assert_eq!(summaries[0].built_at, "2026-01-02T03:04:05Z");
        assert_eq!(summaries[0].app_version, "0.2.2");
        assert_eq!(summaries[0].pack_bytes, build.pack_bytes);

        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let imported = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        assert_eq!(imported.title_id, TITLE_ID);
        assert_eq!(imported.display_name, "Example Game");
        assert!(imported.rom_included);
        assert!(!imported.replaced);
        let package_dir = gameinfo::package_dir(&root2, TITLE_ID);
        assert!(package_dir.join(GAME_PACK_FILE).is_file());
        assert!(package_dir.join(GAME_INFO_FILE).is_file());
        assert!(package_dir.join("GameRom.cci").is_file());
        assert!(package_dir.join(COVER_FILE).is_file());
        let verification = gameinfo::verify_package(&package_dir).unwrap();
        assert!(verification.ok, "{:?}", verification.issues);
        let written = GameInfo::read(&package_dir).unwrap();
        assert_eq!(written.title_id, TITLE_ID);
        assert!(written.rom_file.is_some());
        assert_eq!(written.cover_path.as_deref(), Some(COVER_FILE));
        let queue = Queue::load(&root2).unwrap();
        assert_eq!(queue.get(TITLE_ID).unwrap().state, QueueState::Built);
        assert_eq!(
            queue.get(TITLE_ID).unwrap().slug,
            "example-game-00055e00"
        );
    }

    #[test]
    fn export_without_rom_succeeds_with_a_warning() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, false, false);
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &base_options()).unwrap();
        assert!(report.errors.is_empty());
        let build = &report.builds[0];
        assert!(!build.rom_included);
        assert!(!build.warnings.is_empty());

        let (summaries, errors) = list(&root).unwrap();
        assert!(errors.is_empty());
        assert!(!summaries[0].rom_included);

        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let imported = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        assert!(!imported.rom_included);
        assert!(imported
            .warnings
            .iter()
            .any(|warning| warning.contains("does not contain game data")));
    }

    #[test]
    fn export_uses_the_queue_rom_path_when_the_package_has_no_copy() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, false, false);
        let rom_path = root.join("ExampleGame.cci");
        let mut queue = Queue::default();
        queue.upsert(QueueEntry {
            title_id: TITLE_ID.to_string(),
            rom_path: rom_path.display().to_string(),
            display_name: "Example Game".to_string(),
            product_code: "CTR-T-EXMP".to_string(),
            slug: "example-game-00055e00".to_string(),
            aot_version: 1,
            state: QueueState::Built,
            error: None,
        });
        queue.save(&root).unwrap();
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &base_options()).unwrap();
        assert!(report.errors.is_empty());
        assert!(report.builds[0].rom_included);
    }

    #[test]
    fn import_requires_replace_and_keeps_user_data() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &base_options())
            .unwrap()
            .builds
            .remove(0);
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        let package_dir = gameinfo::package_dir(&root2, TITLE_ID);
        let user_file = package_dir.join("user-notes.txt");
        std::fs::write(&user_file, b"keep me").unwrap();

        let error = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap_err();
        assert!(error.to_string().contains("--replace"), "{error}");

        let replaced = import(
            &root2,
            Path::new(&build.path),
            &ImportOptions { replace: true },
        )
        .unwrap();
        assert!(replaced.replaced);
        assert!(user_file.is_file());
        assert_eq!(std::fs::read(&user_file).unwrap(), b"keep me");
    }

    #[test]
    fn import_rejects_tampered_pack_bytes() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &base_options())
            .unwrap()
            .builds
            .remove(0);
        let tampered = temp.path().join("tampered.32a");
        let pack_name = pack_file_name(TITLE_ID);
        rewrite_zip(Path::new(&build.path), &tampered, |name, mut bytes| {
            if name == pack_name {
                bytes[16] ^= 0xFF;
            }
            bytes
        });
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let error = import(&root2, &tampered, &ImportOptions::default()).unwrap_err();
        let message = error.to_string();
        assert!(
            message.contains("GamePack") || message.contains("manifest"),
            "{message}"
        );
        assert!(!gameinfo::package_dir(&root2, TITLE_ID).join(GAME_INFO_FILE).is_file());
    }

    #[test]
    fn import_rejects_newer_manifest_schema() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &base_options())
            .unwrap()
            .builds
            .remove(0);
        let newer = temp.path().join("newer.32a");
        rewrite_zip(Path::new(&build.path), &newer, |name, bytes| {
            if name == MANIFEST_FILE {
                let mut value: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
                value["schemaVersion"] = serde_json::Value::from(3);
                return serde_json::to_vec_pretty(&value).unwrap();
            }
            bytes
        });
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let error = import(&root2, &newer, &ImportOptions::default()).unwrap_err();
        assert!(error.to_string().contains("schemaVersion"), "{error}");
    }

    #[test]
    fn import_rejects_unknown_entries() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &base_options())
            .unwrap()
            .builds
            .remove(0);
        let smuggled = temp.path().join("smuggled.32a");
        let file = std::fs::File::open(&build.path).unwrap();
        let mut archive = ZipArchive::open(BufReader::new(file)).unwrap();
        let names: Vec<String> = archive
            .entries()
            .iter()
            .map(|entry| entry.name.clone())
            .collect();
        let output = std::fs::File::create(&smuggled).unwrap();
        let mut writer = ZipWriter::new(BufWriter::new(output));
        for name in names {
            let index = archive.find(&name).unwrap();
            let bytes = archive.read_to_vec(index).unwrap();
            writer.add_data(&name, &bytes).unwrap();
        }
        writer.add_data("evil.txt", b"smuggled").unwrap();
        let mut buffered = writer.finish().unwrap();
        buffered.flush().unwrap();
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let error = import(&root2, &smuggled, &ImportOptions::default()).unwrap_err();
        assert!(error.to_string().contains("unexpected entry"), "{error}");
    }

    #[test]
    fn list_reports_corrupt_entries_without_failing() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        std::fs::create_dir_all(builds_root(&root)).unwrap();
        std::fs::write(builds_root(&root).join("broken.32a"), b"not a zip").unwrap();
        let (summaries, errors) = list(&root).unwrap();
        assert!(summaries.is_empty());
        assert_eq!(errors.len(), 1);
        assert!(list(&temp.path().join("missing-root"))
            .unwrap()
            .0
            .is_empty());
    }

    // --- schema v2 payload tests (P1-a) ------------------------------------

    const UPDATE_TITLE: u64 = 0x0004_000E_0005_5E00;
    const DLC_TITLE: u64 = 0x0004_008C_0005_5E00;
    /// A DLC title that belongs to another base game (low 32 bits differ).
    const OTHER_DLC_TITLE: u64 = 0x0004_008C_0011_C500;
    /// A second update title that belongs to another base game.
    const OTHER_UPDATE_TITLE: u64 = 0x0004_000E_0011_C500;

    /// Synthetic decrypted update CIA with a chosen TMD version.
    fn test_update_cia(title: u64, version: u16, encrypted: bool) -> Vec<u8> {
        let mut bytes = synthetic_cia(
            title,
            "CTR-T-EXMP",
            None,
            if encrypted { 1 } else { 0 },
            1,
            title,
        );
        // synthetic_cia puts the TMD at align64(0x2020) and uses a 0x140-byte
        // signature; the raw title version lives at signature + 0x9C.
        let tmd_offset = {
            let value = crate::rom::CIA_HEADER_SIZE as u64;
            (value + 0x3F) & !0x3F
        };
        let version_offset = (tmd_offset + 0x140 + 0x9C) as usize;
        bytes[version_offset..version_offset + 2].copy_from_slice(&version.to_be_bytes());
        bytes
    }

    fn test_dlc_cia(title: u64, encrypted: bool) -> Vec<u8> {
        synthetic_cia(
            title,
            "CTR-T-EXMP",
            None,
            if encrypted { 1 } else { 0 },
            0,
            title,
        )
    }

    fn write_payload_files(directory: &Path) -> (PathBuf, PathBuf) {
        let update = directory.join("update.cia");
        write_rom(&update, &test_update_cia(UPDATE_TITLE, 4224, false));
        let dlc = directory.join("dlc.cia");
        write_rom(&dlc, &test_dlc_cia(DLC_TITLE, false));
        (update, dlc)
    }

    fn options_with_payload(update: &Path, dlc: &[PathBuf]) -> ExportOptions {
        let mut options = base_options();
        let inspected = crate::update::inspect(update).unwrap();
        let hash = hash_file(update).unwrap();
        options.update = Some(ExportUpdate {
            path: update.to_path_buf(),
            aot: AotUpdateIdentity {
                title_id: inspected.update_title_id,
                version: inspected.version,
                sha256: hash.sha256,
            },
        });
        options.dlc = dlc.to_vec();
        options
    }

    /// Run an export that must fail for its single title and return the error.
    fn export_error(root: &Path, options: &ExportOptions) -> String {
        let report = export(root, Some(&[TITLE_ID.to_string()]), options).unwrap();
        assert!(report.builds.is_empty(), "{:?}", report.builds);
        assert_eq!(report.errors.len(), 1, "{:?}", report.errors);
        report.errors[0].error.clone()
    }

    fn package_manifest(path: &Path) -> BuildManifest {
        let bytes = read_package_entry(path, MANIFEST_FILE);
        let text = String::from_utf8(bytes).unwrap();
        BuildManifest::from_json(&text, path).unwrap()
    }

    fn read_package_entry(path: &Path, name: &str) -> Vec<u8> {
        let file = std::fs::File::open(path).unwrap();
        let mut archive = ZipArchive::open(BufReader::new(file)).unwrap();
        let index = archive
            .find(name)
            .unwrap_or_else(|| panic!("missing {name} in {}", path.display()));
        archive.read_to_vec(index).unwrap()
    }

    fn valid_update_ref(pack_sha256: &str) -> BuildUpdateRef {
        BuildUpdateRef {
            included: true,
            file: UPDATE_ENTRY_FILE.to_string(),
            title_id: format!("{UPDATE_TITLE:016X}"),
            version: 1,
            content_count: 1,
            content_zero_bytes: 512,
            bytes: 1024,
            sha256: "c".repeat(64),
            aot_pack_sha256: pack_sha256.to_string(),
        }
    }

    fn valid_dlc_ref(title: u64) -> BuildDlcRef {
        BuildDlcRef {
            file: format!("{DLC_DIRECTORY}/{title:016X}.cia"),
            title_id: format!("{title:016X}"),
            version: 0,
            content_count: 1,
            bytes: 1024,
            sha256: "e".repeat(64),
        }
    }

    #[test]
    fn export_and_import_round_trip_with_update_and_dlc() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let (update_path, dlc_path) = write_payload_files(temp.path());
        let options = options_with_payload(&update_path, std::slice::from_ref(&dlc_path));
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &options).unwrap();
        assert!(report.errors.is_empty(), "{:?}", report.errors);
        let build = &report.builds[0];
        assert!(build.update_included);
        assert_eq!(build.update_version, Some(4224));
        assert_eq!(build.dlc_count, 1);
        assert!(build.dlc_bytes > 0);
        assert!(
            build.warnings.iter().any(|warning| warning.contains("update CIA")),
            "{:?}",
            build.warnings
        );

        let manifest = package_manifest(Path::new(&build.path));
        assert_eq!(manifest.schema_version, PAYLOAD_SCHEMA_VERSION);
        let update_ref = manifest.update.as_ref().expect("update block");
        assert_eq!(update_ref.file, UPDATE_ENTRY_FILE);
        assert_eq!(update_ref.title_id, format!("{UPDATE_TITLE:016X}"));
        assert_eq!(update_ref.version, 4224);
        assert_eq!(update_ref.aot_pack_sha256, manifest.pack.sha256);
        assert_eq!(manifest.dlc.len(), 1);
        assert_eq!(manifest.dlc[0].file, format!("dlc/{DLC_TITLE:016X}.cia"));
        assert!(!read_package_entry(Path::new(&build.path), UPDATE_ENTRY_FILE).is_empty());
        assert!(!read_package_entry(Path::new(&build.path), &manifest.dlc[0].file).is_empty());

        let (summaries, errors) = list(&root).unwrap();
        assert!(errors.is_empty());
        assert_eq!(summaries[0].schema_version, PAYLOAD_SCHEMA_VERSION);
        assert!(summaries[0].update_included);
        assert_eq!(summaries[0].update_version, Some(4224));
        assert_eq!(summaries[0].dlc_count, 1);
        assert!(summaries[0].dlc_bytes > 0);

        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let imported = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        assert!(imported.update.is_some());
        assert_eq!(imported.dlc.len(), 1);
        assert!(imported.dlc_bytes > 0);
        let package_dir = gameinfo::package_dir(&root2, TITLE_ID);
        assert!(package_dir.join(UPDATE_ENTRY_FILE).is_file());
        assert!(package_dir.join(&imported.dlc[0].file).is_file());
        let verification = gameinfo::verify_package(&package_dir).unwrap();
        assert!(verification.ok, "{:?}", verification.issues);

        // Re-exporting the v1 form and re-importing with --replace removes the
        // managed schema-2 payloads instead of leaving stale update/DLC files.
        let v1 = export(&root, Some(&[TITLE_ID.to_string()]), &base_options()).unwrap();
        assert_eq!(
            package_manifest(Path::new(&v1.builds[0].path)).schema_version,
            MIN_BUILD_SCHEMA_VERSION
        );
        import(
            &root2,
            Path::new(&v1.builds[0].path),
            &ImportOptions { replace: true },
        )
        .unwrap();
        assert!(!package_dir.join(UPDATE_ENTRY_FILE).exists());
        assert!(!package_dir.join(DLC_DIRECTORY).exists());
    }

    #[test]
    fn legacy_v1_manifest_without_payload_fields_is_accepted() {
        // A v1 manifest written before schema 2 existed: no update/dlc fields,
        // default toolchain/buildOptions/rom/sourceLauncher blocks. It must keep
        // parsing and keep serializing as v1 (so old launchers stay compatible).
        let legacy = r#"{
  "format": "3ds2apple-build",
  "schemaVersion": 1,
  "titleID": "0004000000055E00",
  "displayName": "Example Game",
  "productCode": "CTR-T-EXMP",
  "aotVersion": 1,
  "appVersion": "0.6.0",
  "builtAt": "2026-01-02T03:04:05Z",
  "platform": "linux",
  "pack": {
    "file": "GamePack-0004000000055E00.dylib",
    "bytes": 4096,
    "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "format": "gamepack-macho",
    "abiVersion": 1
  },
  "gameInfoSha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
}"#;
        let manifest =
            BuildManifest::from_json(legacy, Path::new("manifest.json")).expect("v1 manifest parses");
        assert_eq!(manifest.schema_version, MIN_BUILD_SCHEMA_VERSION);
        assert!(manifest.update.is_none());
        assert!(manifest.dlc.is_empty());
        assert_eq!(manifest.build_options, BuildOptions::default());
        let json = manifest.to_json().unwrap();
        assert!(!json.contains("\"update\""), "v1 must not gain an update block: {json}");
        assert!(!json.contains("\"dlc\""), "v1 must not gain a dlc block: {json}");
        assert!(json.contains("\"schemaVersion\": 1"), "{json}");
    }

    #[test]
    fn export_rejects_payload_mismatches() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let (update_path, dlc_path) = write_payload_files(temp.path());

        // Encrypted update: rejected by update::inspect before writing.
        let encrypted_update = temp.path().join("encrypted-update.cia");
        write_rom(&encrypted_update, &test_update_cia(UPDATE_TITLE, 4224, true));
        let mut options = options_with_payload(&update_path, &[]);
        options.update = Some(ExportUpdate {
            path: encrypted_update,
            aot: AotUpdateIdentity {
                title_id: format!("{UPDATE_TITLE:016X}"),
                version: 4224,
                sha256: "c".repeat(64),
            },
        });
        let error = export_error(&root, &options);
        assert!(error.contains("encrypted"), "{error}");

        // AOT identity SHA-256 mismatch.
        let mut options = options_with_payload(&update_path, &[]);
        options.update.as_mut().unwrap().aot.sha256 = "d".repeat(64);
        let error = export_error(&root, &options);
        assert!(error.contains("SHA-256"), "{error}");

        // AOT identity version mismatch.
        let mut options = options_with_payload(&update_path, &[]);
        options.update.as_mut().unwrap().aot.version = 9999;
        let error = export_error(&root, &options);
        assert!(error.contains("version"), "{error}");

        // Update belonging to another base game.
        let other_update = temp.path().join("other-update.cia");
        write_rom(&other_update, &test_update_cia(OTHER_UPDATE_TITLE, 4224, false));
        let mut options = options_with_payload(&other_update, &[]);
        options.update.as_mut().unwrap().aot.title_id = format!("{OTHER_UPDATE_TITLE:016X}");
        let error = export_error(&root, &options);
        assert!(error.contains("base title") || error.contains("not 0004000000"), "{error}");

        // Encrypted DLC.
        let encrypted_dlc = temp.path().join("encrypted-dlc.cia");
        write_rom(&encrypted_dlc, &test_dlc_cia(DLC_TITLE, true));
        let options = options_with_payload(&update_path, &[encrypted_dlc]);
        let error = export_error(&root, &options);
        assert!(error.contains("encrypted"), "{error}");

        // DLC belonging to another base game.
        let other_dlc = temp.path().join("other-dlc.cia");
        write_rom(&other_dlc, &test_dlc_cia(OTHER_DLC_TITLE, false));
        let options = options_with_payload(&update_path, &[other_dlc]);
        let error = export_error(&root, &options);
        assert!(error.contains("base title"), "{error}");

        // A base/title CIA cannot be smuggled in through --dlc or --update.
        let options = options_with_payload(&update_path, std::slice::from_ref(&update_path));
        let error = export_error(&root, &options);
        assert!(error.contains("not DLC"), "{error}");
        let mut options = base_options();
        options.update = Some(ExportUpdate {
            path: dlc_path.clone(),
            aot: AotUpdateIdentity {
                title_id: format!("{UPDATE_TITLE:016X}"),
                version: 1,
                sha256: "c".repeat(64),
            },
        });
        let error = export_error(&root, &options);
        assert!(
            error.contains("not a game update") || error.contains("not an update"),
            "{error}"
        );
    }

    #[test]
    fn schema_v2_manifest_payload_rules() {
        let mut v2 = sample_manifest();
        v2.schema_version = PAYLOAD_SCHEMA_VERSION;
        // A v2 manifest without payloads is invalid (the writer must stay v1).
        assert!(v2.clone().validate().is_err());

        v2.update = Some(valid_update_ref(&v2.pack.sha256));
        v2.validate().unwrap();
        let json = v2.to_json().unwrap();
        assert!(json.contains("\"schemaVersion\": 2"));
        assert!(json.contains("\"aotPackSha256\""));
        assert!(json.contains("\"contentCount\""));
        assert!(json.contains("\"contentZeroBytes\""));
        assert!(!json.contains("content_count"), "{json}");
        assert!(!json.contains("content_zero_bytes"), "{json}");

        // A v1 manifest must not carry the schema-2 payload block.
        let mut v1 = sample_manifest();
        v1.update = Some(valid_update_ref(&v1.pack.sha256));
        assert!(v1.validate().is_err());

        // The update identity must be the pack the package carries.
        let mut bad = v2.clone();
        bad.update.as_mut().unwrap().aot_pack_sha256 = "d".repeat(64);
        assert!(bad.validate().is_err());

        // The update title must be an update title of the same base game.
        let mut bad = v2.clone();
        bad.update.as_mut().unwrap().title_id = TITLE_ID.to_string();
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.update.as_mut().unwrap().title_id = format!("{OTHER_UPDATE_TITLE:016X}");
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.update.as_mut().unwrap().version = 0;
        assert!(bad.validate().is_err());

        // DLC rules: file name, title family, base game, sorted uniqueness.
        let mut with_dlc = v2.clone();
        with_dlc.dlc = vec![valid_dlc_ref(DLC_TITLE)];
        with_dlc.validate().unwrap();
        let mut bad = v2.clone();
        let mut wrong = valid_dlc_ref(DLC_TITLE);
        wrong.file = format!("{DLC_DIRECTORY}/{OTHER_DLC_TITLE:016X}.cia");
        bad.dlc = vec![wrong];
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.dlc = vec![valid_dlc_ref(u64::from_str_radix(TITLE_ID, 16).unwrap())];
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.dlc = vec![valid_dlc_ref(OTHER_DLC_TITLE)];
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.dlc = vec![valid_dlc_ref(DLC_TITLE), valid_dlc_ref(DLC_TITLE)];
        assert!(bad.validate().is_err());
        let mut bad = v2.clone();
        bad.dlc = (0..=MAX_DLC_FILES as u64)
            .map(|index| valid_dlc_ref(0x0004_008C_0000_0000 + index))
            .collect();
        assert!(bad.validate().is_err());
    }

    #[test]
    fn zip32_preflight_rejects_oversized_packages() {
        assert!(ensure_zip32_fits(&[("GamePack.dylib", 1024)]).is_ok());
        let error = ensure_zip32_fits(&[("GameRom.cia", ZIP32_MAX_BYTES + 1)]).unwrap_err();
        assert!(error.to_string().contains("ZIP32"), "{error}");
        let error = ensure_zip32_fits(&[
            ("GameRom.cia", ZIP32_MAX_BYTES / 2),
            ("update.cia", ZIP32_MAX_BYTES / 2),
        ])
        .unwrap_err();
        assert!(error.to_string().contains("4 GiB"), "{error}");
    }

    #[test]
    fn import_rejects_tampered_payload_entries() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let (update_path, dlc_path) = write_payload_files(temp.path());
        let options = options_with_payload(&update_path, std::slice::from_ref(&dlc_path));
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &options)
            .unwrap()
            .builds
            .remove(0);
        let manifest = package_manifest(Path::new(&build.path));
        let dlc_entry = manifest.dlc[0].file.clone();

        let tampered_update = temp.path().join("tampered-update.32a");
        rewrite_zip(Path::new(&build.path), &tampered_update, |name, mut bytes| {
            if name == UPDATE_ENTRY_FILE {
                let offset = descramble_offset(&bytes);
                bytes[offset] ^= 0xFF;
            }
            bytes
        });
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let error = import(&root2, &tampered_update, &ImportOptions::default()).unwrap_err();
        assert!(
            error.to_string().contains("manifest.update"),
            "{error}"
        );
        assert!(!gameinfo::package_dir(&root2, TITLE_ID).join(GAME_INFO_FILE).is_file());

        let tampered_dlc = temp.path().join("tampered-dlc.32a");
        rewrite_zip(Path::new(&build.path), &tampered_dlc, move |name, mut bytes| {
            if name == dlc_entry {
                let offset = descramble_offset(&bytes);
                bytes[offset] ^= 0xFF;
            }
            bytes
        });
        let error = import(&root2, &tampered_dlc, &ImportOptions::default()).unwrap_err();
        assert!(error.to_string().contains("manifest.dlc"), "{error}");
    }

    /// Pick an offset inside the read-and-hashed payload bytes of a CIA fixture:
    /// the CIA header and the TMD/bitmap live before this offset, so flipping one
    /// byte here changes the SHA-256 without invalidating the container/TMD.
    fn descramble_offset(bytes: &[u8]) -> usize {
        assert!(bytes.len() > 0x100, "synthetic CIA is too small");
        bytes.len() - 8
    }

    #[test]
    fn import_rejects_game_info_update_record_mismatch() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let (update_path, _dlc_path) = write_payload_files(temp.path());
        let options = options_with_payload(&update_path, &[]);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &options)
            .unwrap()
            .builds
            .remove(0);

        // The launcher writes an update record into GameInfo.json after an update
        // AOT build; a disagreeing record inside the .32a must be refused. The
        // record is injected into the archive (an export re-serializes the Rust
        // GameInfo, which is why the manifest is the authoritative identity).
        let injected = |sha256: &str| -> PathBuf {
            let current = read_package_entry(Path::new(&build.path), GAME_INFO_FILE);
            let mut value: serde_json::Value = serde_json::from_slice(&current).unwrap();
            value["update"] = serde_json::json!({
                "file": "update.cia",
                "titleID": format!("{UPDATE_TITLE:016X}"),
                "version": 4224,
                "bytes": std::fs::metadata(&update_path).unwrap().len(),
                "sha256": sha256,
            });
            let game_info = serde_json::to_vec_pretty(&value).unwrap();
            let game_info_sha = sha256_hex(&game_info);
            let destination = temp.path().join(format!("injected-{sha256}.32a"));
            rewrite_zip(Path::new(&build.path), &destination, move |name, bytes| {
                if name == GAME_INFO_FILE {
                    return game_info.clone();
                }
                if name == MANIFEST_FILE {
                    let mut manifest: serde_json::Value =
                        serde_json::from_slice(&bytes).unwrap();
                    manifest["gameInfoSha256"] =
                        serde_json::Value::from(game_info_sha.clone());
                    return serde_json::to_vec_pretty(&manifest).unwrap();
                }
                bytes
            });
            destination
        };
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let mismatched = injected(&"f".repeat(64));
        let error = import(&root2, &mismatched, &ImportOptions::default()).unwrap_err();
        assert!(error.to_string().contains("GameInfo.json update"), "{error}");

        // A matching record is accepted (the launcher's own write is valid).
        let matching_sha = sha256_hex(&read_package_entry(Path::new(&build.path), UPDATE_ENTRY_FILE));
        let matching = injected(&matching_sha);
        import(&root2, &matching, &ImportOptions::default()).unwrap();
    }

    #[test]
    fn interrupted_swap_backup_is_recovered_on_the_next_import() {
        let temp = tempdir().unwrap();
        // A valid package elsewhere to produce the .32a that will be imported.
        let source_root = temp.path().join("source");
        make_package(&source_root, true, false);
        let build = export(&source_root, Some(&[TITLE_ID.to_string()]), &base_options())
            .unwrap()
            .builds
            .remove(0);

        let root = temp.path().join("root");
        make_package(&root, true, false);
        let package_dir = gameinfo::package_dir(&root, TITLE_ID);
        let packages_root = gameinfo::packages_root(&root);
        let backup = packages_root.join(format!(".import-{TITLE_ID}.bak"));
        std::fs::create_dir_all(&backup).unwrap();
        // Simulate a crash in the middle of the swap: the previous managed files
        // (pack + GameInfo) already sit in the backup, the package has only a
        // half-written new entry.
        for name in [GAME_PACK_FILE, GAME_INFO_FILE] {
            std::fs::rename(package_dir.join(name), backup.join(name)).unwrap();
        }
        std::fs::create_dir_all(package_dir.join(DLC_DIRECTORY)).unwrap();
        std::fs::write(package_dir.join(DLC_DIRECTORY).join("stale.cia"), b"new").unwrap();
        std::fs::create_dir_all(backup.join(DLC_DIRECTORY)).unwrap();
        std::fs::write(backup.join(DLC_DIRECTORY).join("old.cia"), b"old").unwrap();
        std::fs::write(package_dir.join("half-new.txt"), b"partial").unwrap();

        let imported = import(&root, Path::new(&build.path), &ImportOptions { replace: true }).unwrap();
        assert_eq!(imported.title_id, TITLE_ID);
        assert!(!backup.exists(), "the recovered backup must be removed");
        assert!(package_dir.join(GAME_INFO_FILE).is_file());
        assert!(!package_dir.join(DLC_DIRECTORY).exists());
        assert_eq!(std::fs::read(package_dir.join("half-new.txt")).unwrap(), b"partial");
        let verification = gameinfo::verify_package(&package_dir).unwrap();
        assert!(verification.ok, "{:?}", verification.issues);
    }

    #[test]
    fn failed_replace_import_keeps_the_existing_package() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let (update_path, _) = write_payload_files(temp.path());
        let options = options_with_payload(&update_path, &[]);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &options)
            .unwrap()
            .builds
            .remove(0);
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        let package_dir = gameinfo::package_dir(&root2, TITLE_ID);
        let update_before = std::fs::read(package_dir.join(UPDATE_ENTRY_FILE)).unwrap();
        let info_before = std::fs::read(package_dir.join(GAME_INFO_FILE)).unwrap();
        std::fs::write(package_dir.join("user-notes.txt"), b"keep me").unwrap();

        let tampered = temp.path().join("tampered.32a");
        rewrite_zip(Path::new(&build.path), &tampered, |name, mut bytes| {
            if name == UPDATE_ENTRY_FILE {
                let offset = descramble_offset(&bytes);
                bytes[offset] ^= 0xFF;
            }
            bytes
        });
        let error = import(&root2, &tampered, &ImportOptions { replace: true }).unwrap_err();
        assert!(error.to_string().contains("manifest.update"), "{error}");
        assert_eq!(std::fs::read(package_dir.join(UPDATE_ENTRY_FILE)).unwrap(), update_before);
        assert_eq!(std::fs::read(package_dir.join(GAME_INFO_FILE)).unwrap(), info_before);
        assert_eq!(
            std::fs::read(package_dir.join("user-notes.txt")).unwrap(),
            b"keep me"
        );
    }

    /// Synthetic thin arm64 Mach-O dylib with an optional LC_CODE_SIGNATURE.
    /// Not a runnable pack; enough for the builder's structural checks.
    fn synthetic_arm64_dylib(cputype: u32, filetype: u32, code_signature: bool) -> Vec<u8> {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&[0xCF, 0xFA, 0xED, 0xFE]);
        bytes.extend_from_slice(&cputype.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&filetype.to_le_bytes());
        let ncmds = if code_signature { 1_u32 } else { 0 };
        let sizeofcmds = if code_signature { 16_u32 } else { 0 };
        bytes.extend_from_slice(&ncmds.to_le_bytes());
        bytes.extend_from_slice(&sizeofcmds.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        if code_signature {
            let dataoff = 32_u32 + 16_u32;
            bytes.extend_from_slice(&0x1D_u32.to_le_bytes());
            bytes.extend_from_slice(&16_u32.to_le_bytes());
            bytes.extend_from_slice(&dataoff.to_le_bytes());
            bytes.extend_from_slice(&16_u32.to_le_bytes());
            bytes.extend_from_slice(&[0xAB; 16]);
        }
        bytes
    }

    fn valid_signature() -> BuildSignatureRef {
        BuildSignatureRef {
            format: SIGNATURE_FORMAT.to_string(),
            kind: SIGNATURE_KIND_DEVELOPMENT.to_string(),
            team_id: "Y9G6H5HXCS".to_string(),
            certificate_sha256: "d".repeat(64),
            certificate_serial: Some("0592F58DF52EC6ABA953E280FDA9DFEE".to_string()),
            unsigned_bytes: 4096,
            unsigned_sha256: "a".repeat(64),
            signer: None,
            signed_at: None,
        }
    }

    fn signed_options(signed_pack: &Path) -> ExportOptions {
        let mut options = base_options();
        options.signature = Some(ExportSignature {
            signed_pack: signed_pack.to_path_buf(),
            kind: SIGNATURE_KIND_DEVELOPMENT.to_string(),
            team_id: "Y9G6H5HXCS".to_string(),
            certificate_sha256: "d".repeat(64),
            certificate_serial: Some("0592F58DF52EC6ABA953E280FDA9DFEE".to_string()),
        });
        options
    }

    #[test]
    fn signed_pack_export_and_import_round_trip_schema_v3() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let signed_path = temp.path().join("GamePack-signed.dylib");
        let signed_bytes = synthetic_arm64_dylib(0x0100_000C, 6, true);
        std::fs::write(&signed_path, &signed_bytes).unwrap();
        let signed_sha = sha256_hex(&signed_bytes);
        let mut options = signed_options(&signed_path);
        options.schema_version = Some(SIGNED_BUILD_SCHEMA_VERSION);
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &options).unwrap();
        assert!(report.errors.is_empty(), "{:?}", report.errors);
        let build = &report.builds[0];
        assert_eq!(build.schema_version, SIGNED_BUILD_SCHEMA_VERSION);
        assert!(build.signed);
        assert_eq!(build.pack_bytes, signed_bytes.len() as u64);
        assert_eq!(build.pack_sha256, signed_sha);
        assert_eq!(build.unsigned_pack_bytes, Some(4096));
        let signature = build.signature.as_ref().expect("signature metadata");
        assert_eq!(signature.team_id, "Y9G6H5HXCS");
        assert_eq!(signature.certificate_sha256, "d".repeat(64));
        assert_eq!(signature.unsigned_sha256, sha256_hex(&fake_macho()));

        let manifest = package_manifest(Path::new(&build.path));
        assert_eq!(manifest.schema_version, 3);
        assert_eq!(manifest.pack.bytes, signed_bytes.len() as u64);
        assert_eq!(manifest.pack.sha256, signed_sha);
        assert_eq!(manifest.signature.as_ref().unwrap(), signature);
        // The packaged GameInfo.json is normalized to the signed pack record.
        let info_bytes = read_package_entry(Path::new(&build.path), GAME_INFO_FILE);
        assert_eq!(sha256_hex(&info_bytes), manifest.game_info_sha256);
        let info = GameInfo::from_json(std::str::from_utf8(&info_bytes).unwrap(), Path::new("GameInfo.json")).unwrap();
        let info_pack = info.pack.unwrap();
        assert_eq!(info_pack.bytes, signed_bytes.len() as u64);
        assert_eq!(info_pack.sha256, signed_sha);
        // The entry bytes equal the signed dylib.
        assert_eq!(read_package_entry(Path::new(&build.path), &manifest.pack.file), signed_bytes);

        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let imported = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        assert_eq!(imported.schema_version, 3);
        assert!(imported.signed);
        assert_eq!(imported.signature.as_ref().unwrap(), signature);
        let imported_pack = std::fs::read(gameinfo::package_dir(&root2, TITLE_ID).join(GAME_PACK_FILE)).unwrap();
        assert_eq!(imported_pack, signed_bytes);
        assert!(gameinfo::verify_package(&gameinfo::package_dir(&root2, TITLE_ID)).unwrap().ok);

        let (summaries, errors) = list(&root).unwrap();
        assert!(errors.is_empty());
        assert_eq!(summaries[0].schema_version, 3);
        assert!(summaries[0].signed);
        assert_eq!(summaries[0].team_id.as_deref(), Some("Y9G6H5HXCS"));
        assert_eq!(summaries[0].certificate_sha256.as_deref(), Some("d".repeat(64).as_str()));
    }

    #[test]
    fn signed_export_rejects_unsigned_or_wrong_arch_pack() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, false, false);
        let unsigned_path = temp.path().join("unsigned.dylib");
        std::fs::write(&unsigned_path, fake_macho()).unwrap();
        let error = export_error(&root, &signed_options(&unsigned_path));
        assert!(error.contains("not a 64-bit little-endian Mach-O") || error.contains("arm64"), "{error}");

        let no_codesig_path = temp.path().join("no-codesig.dylib");
        std::fs::write(&no_codesig_path, synthetic_arm64_dylib(0x0100_000C, 6, false)).unwrap();
        let error = export_error(&root, &signed_options(&no_codesig_path));
        assert!(error.contains("LC_CODE_SIGNATURE"), "{error}");

        let wrong_arch_path = temp.path().join("x86_64.dylib");
        std::fs::write(&wrong_arch_path, synthetic_arm64_dylib(0x0100_0007, 6, true)).unwrap();
        let error = export_error(&root, &signed_options(&wrong_arch_path));
        assert!(error.contains("arm64"), "{error}");

        let executable_path = temp.path().join("exe.dylib");
        std::fs::write(&executable_path, synthetic_arm64_dylib(0x0100_000C, 2, true)).unwrap();
        let error = export_error(&root, &signed_options(&executable_path));
        assert!(error.contains("MH_DYLIB"), "{error}");
    }

    #[test]
    fn schema_v3_signature_rules_and_json_shape() {
        let mut v3 = sample_manifest();
        v3.schema_version = 3;
        assert!(v3.clone().validate().is_err(), "v3 without signature must fail");
        v3.signature = Some(valid_signature());
        v3.validate().unwrap();
        let json = v3.to_json().unwrap();
        assert!(json.contains("\"schemaVersion\": 3"), "{json}");
        assert!(json.contains("\"signature\""), "{json}");
        assert!(json.contains("\"certificateSha256\""), "{json}");
        assert!(json.contains("\"unsignedBytes\""), "{json}");
        assert!(json.contains("\"teamId\": \"Y9G6H5HXCS\""), "{json}");
        assert!(!json.contains("certificate_sha256"), "{json}");
        assert!(!json.contains("unsigned_bytes"), "{json}");

        let mut bad = v3.clone();
        bad.signature.as_mut().unwrap().kind = "ad-hoc".to_string();
        assert!(bad.validate().is_err());
        let mut bad = v3.clone();
        bad.signature.as_mut().unwrap().team_id = "short".to_string();
        assert!(bad.validate().is_err());
        let mut bad = v3.clone();
        bad.signature.as_mut().unwrap().certificate_sha256 = "D".repeat(64);
        assert!(bad.validate().is_err());
        let mut bad = v3.clone();
        bad.signature.as_mut().unwrap().unsigned_bytes = 0;
        assert!(bad.validate().is_err());
        let mut bad = v3.clone();
        bad.signature.as_mut().unwrap().certificate_serial = Some("xyz".to_string());
        assert!(bad.validate().is_err());

        // v2 and v1 must not carry the v3 signature block.
        let mut v2 = sample_manifest();
        v2.schema_version = PAYLOAD_SCHEMA_VERSION;
        v2.update = Some(valid_update_ref(&v2.pack.sha256));
        v2.signature = Some(valid_signature());
        assert!(v2.validate().is_err());
        let mut v1 = sample_manifest();
        v1.signature = Some(valid_signature());
        assert!(v1.validate().is_err());
    }

    #[test]
    fn importing_v3_with_tampered_signature_metadata_is_refused() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, false, false);
        let signed_path = temp.path().join("GamePack-signed.dylib");
        std::fs::write(&signed_path, synthetic_arm64_dylib(0x0100_000C, 6, true)).unwrap();
        let options = signed_options(&signed_path);
        let build = export(&root, Some(&[TITLE_ID.to_string()]), &options).unwrap().builds.remove(0);
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();

        let tampered = temp.path().join("tampered-signature.32a");
        rewrite_zip(Path::new(&build.path), &tampered, |name, bytes| {
            if name != MANIFEST_FILE {
                return bytes;
            }
            let mut value: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
            value["signature"]["kind"] = serde_json::Value::from("ad-hoc");
            serde_json::to_vec_pretty(&value).unwrap()
        });
        let error = import(&root2, &tampered, &ImportOptions { replace: true }).unwrap_err();
        assert!(error.to_string().contains("signature.kind"), "{error}");
        assert!(root2.join("packages").join(TITLE_ID).join(GAME_PACK_FILE).is_file());
    }

    #[test]
    fn signed_export_records_update_binding_to_signed_pack() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, true, false);
        let signed_path = temp.path().join("GamePack-signed.dylib");
        std::fs::write(&signed_path, synthetic_arm64_dylib(0x0100_000C, 6, true)).unwrap();
        let signed_sha = sha256_hex(&std::fs::read(&signed_path).unwrap());
        let (update_path, _) = write_payload_files(temp.path());
        let mut options = signed_options(&signed_path);
        options.schema_version = Some(SIGNED_BUILD_SCHEMA_VERSION);
        // The update identity still names the update CIA; aotPackSha256 is
        // filled by the builder from the signed pack hash.
        let inspected = crate::update::inspect(&update_path).unwrap();
        let update_hash = hash_file(&update_path).unwrap();
        options.update = Some(ExportUpdate {
            path: update_path,
            aot: AotUpdateIdentity {
                title_id: inspected.update_title_id,
                version: inspected.version,
                sha256: update_hash.sha256,
            },
        });
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &options).unwrap();
        assert!(report.errors.is_empty(), "{:?}", report.errors);
        let manifest = package_manifest(Path::new(&report.builds[0].path));
        assert_eq!(manifest.schema_version, 3);
        assert_eq!(manifest.update.as_ref().unwrap().aot_pack_sha256, signed_sha);
        assert_eq!(manifest.pack.sha256, signed_sha);
    }

    fn synthetic_draft_dylib() -> Vec<u8> {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&[0xCF, 0xFA, 0xED, 0xFE]);
        bytes.extend_from_slice(&0x0100_000C_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&6_u32.to_le_bytes());
        bytes.extend_from_slice(&2_u32.to_le_bytes());
        let sizeofcmds = 72_u32 + 16_u32;
        bytes.extend_from_slice(&sizeofcmds.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        let header_len = 32_u32 + sizeofcmds;
        // LC_SEGMENT_64 __LINKEDIT (72 bytes)
        bytes.extend_from_slice(&0x19_u32.to_le_bytes());
        bytes.extend_from_slice(&72_u32.to_le_bytes());
        let mut segname = [0_u8; 16];
        segname[..10].copy_from_slice(b"__LINKEDIT");
        bytes.extend_from_slice(&segname);
        bytes.extend_from_slice(&(header_len as u64).to_le_bytes());
        bytes.extend_from_slice(&0_u64.to_le_bytes());
        bytes.extend_from_slice(&(header_len as u64).to_le_bytes());
        bytes.extend_from_slice(&0_u64.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        bytes.extend_from_slice(&0_u32.to_le_bytes());
        // LC_CODE_SIGNATURE (16 bytes) + adhoc draft superblob (32 bytes).
        bytes.extend_from_slice(&0x1D_u32.to_le_bytes());
        bytes.extend_from_slice(&16_u32.to_le_bytes());
        bytes.extend_from_slice(&header_len.to_le_bytes());
        bytes.extend_from_slice(&32_u32.to_le_bytes());
        // superblob: magic 0xFADE0CC0, length 32, count 1, index[0] = {type 0, offset 20}
        bytes.extend_from_slice(&0xFADE_0CC0_u32.to_be_bytes());
        bytes.extend_from_slice(&32_u32.to_be_bytes());
        bytes.extend_from_slice(&1_u32.to_be_bytes());
        bytes.extend_from_slice(&0_u32.to_be_bytes());
        bytes.extend_from_slice(&20_u32.to_be_bytes());
        // adhoc CodeDirectory blob: magic 0xFADE0C02, length 12, version 0x20400
        bytes.extend_from_slice(&0xFADE_0C02_u32.to_be_bytes());
        bytes.extend_from_slice(&12_u32.to_be_bytes());
        bytes.extend_from_slice(&0x0002_0400_u32.to_be_bytes());
        bytes
    }

    fn pc_provenance() -> BuildProvenance {
        BuildProvenance {
            schema_version: 1,
            origin: "pc".to_string(),
            job_id: None,
            draft_id: None,
            built_by: ProvenanceBuiltBy {
                name: "3ds2apple-launcher".to_string(),
                version: "test-launcher".to_string(),
                revision: None,
            },
            toolchain: Some(ProvenanceToolchain {
                recomp3ds: None,
                llvm: Some("23.1.7".to_string()),
                linker: Some("ld64.lld".to_string()),
                wrapper: None,
                abi_version: Some(GAMEPACK_ABI_VERSION),
            }),
            build: ProvenanceBuild {
                opt_level: "O2".to_string(),
                lto: false,
                fast_math: false,
                threads: 1,
                chunked: false,
                resumed: false,
                link_mode: "archive".to_string(),
                worker_stack_mb: None,
            },
            source_rom: None,
            device_class: None,
            game_info_source: Some("pc".to_string()),
            duration_ms: None,
        }
    }

    fn device_provenance(draft_sha: &str) -> BuildProvenance {
        BuildProvenance {
            schema_version: 1,
            origin: "device".to_string(),
            job_id: Some("a1b2c3d4e5f60718".to_string()),
            draft_id: Some(draft_sha.to_string()),
            built_by: ProvenanceBuiltBy {
                name: "s2a-device-engine".to_string(),
                version: "0.7.0-v2".to_string(),
                revision: Some("fixture".to_string()),
            },
            toolchain: Some(ProvenanceToolchain {
                recomp3ds: Some("3dsrecomp d143f2c".to_string()),
                llvm: Some("22.1.8".to_string()),
                linker: Some("ld64.lld 22.1.8".to_string()),
                wrapper: Some("ioscc 22.1.8".to_string()),
                abi_version: Some(1),
            }),
            build: ProvenanceBuild {
                opt_level: "O2".to_string(),
                lto: false,
                fast_math: false,
                threads: 1,
                chunked: false,
                resumed: false,
                link_mode: "direct-objects".to_string(),
                worker_stack_mb: None,
            },
            source_rom: Some(ProvenanceSourceRom {
                title_id: TITLE_ID.to_string(),
                bytes: 16384,
                sha256: "c".repeat(64),
            }),
            device_class: Some("iPhone10,3/iOS16.7.16".to_string()),
            game_info_source: Some("fixture".to_string()),
            duration_ms: None,
        }
    }

    fn v4_signed_manifest() -> BuildManifest {
        let mut manifest = sample_manifest();
        manifest.schema_version = UNIFIED_BUILD_SCHEMA_VERSION;
        manifest.state = Some(STATE_SIGNED.to_string());
        manifest.provenance = Some(pc_provenance());
        manifest.source_launcher = SourceLauncher {
            os: "linux".to_string(),
            version: "test-launcher".to_string(),
        };
        let mut signature = valid_signature();
        signature.signer = Some(SIGNER_PC.to_string());
        signature.signed_at = Some("2026-12-30T02:20:00Z".to_string());
        manifest.signature = Some(signature);
        manifest
    }

    fn v4_draft_manifest(pack_sha: &str) -> BuildManifest {
        let mut manifest = sample_manifest();
        manifest.schema_version = UNIFIED_BUILD_SCHEMA_VERSION;
        manifest.state = Some(STATE_DRAFT.to_string());
        manifest.platform = "ios-device".to_string();
        manifest.toolchain.llvm = "22.1.8".to_string();
        manifest.pack.sha256 = pack_sha.to_string();
        manifest.provenance = Some(device_provenance(pack_sha));
        manifest.source_launcher = SourceLauncher::default();
        manifest
    }

    fn write_draft_package(temp: &Path, root: &Path) -> (PathBuf, Vec<u8>, Vec<u8>) {
        make_package(root, false, false);
        let package_dir = gameinfo::package_dir(root, TITLE_ID);
        let draft_pack = synthetic_draft_dylib();
        let pack_path = temp.join("draft-pack.dylib");
        std::fs::write(&pack_path, &draft_pack).unwrap();
        gameinfo::install_pack(&package_dir, &pack_path).unwrap();
        let game_info_bytes = std::fs::read(package_dir.join(GAME_INFO_FILE)).unwrap();
        let info = GameInfo::from_json(
            std::str::from_utf8(&game_info_bytes).unwrap(),
            Path::new("GameInfo.json"),
        )
        .unwrap();
        let draft_sha = sha256_hex(&draft_pack);
        let mut manifest = v4_draft_manifest(&draft_sha);
        manifest.display_name = info.display_name.clone();
        manifest.product_code = info.product_code.clone();
        manifest.aot_version = info.aot_version;
        manifest.pack.bytes = draft_pack.len() as u64;
        manifest.game_info_sha256 = sha256_hex(&game_info_bytes);
        manifest.validate().unwrap();
        let manifest_json = manifest.to_json().unwrap();
        let draft_zip = temp.join("draft.32a");
        let file = std::fs::File::create(&draft_zip).unwrap();
        let mut writer = ZipWriter::new(BufWriter::new(file));
        writer.add_data(MANIFEST_FILE, manifest_json.as_bytes()).unwrap();
        writer.add_data(&manifest.pack.file, &draft_pack).unwrap();
        writer.add_data(GAME_INFO_FILE, &game_info_bytes).unwrap();
        let mut buffered = writer.finish().unwrap();
        buffered.flush().unwrap();
        (draft_zip, draft_pack, game_info_bytes)
    }

    #[test]
    fn v4_pc_signed_export_defaults_to_v4_and_imports() {
        let temp = tempdir().unwrap();
        let root = temp.path().join("root");
        make_package(&root, false, false);
        let signed_path = temp.path().join("GamePack-signed.dylib");
        let signed_bytes = synthetic_arm64_dylib(0x0100_000C, 6, true);
        std::fs::write(&signed_path, &signed_bytes).unwrap();
        let signed_sha = sha256_hex(&signed_bytes);
        let options = signed_options(&signed_path);
        let report = export(&root, Some(&[TITLE_ID.to_string()]), &options).unwrap();
        assert!(report.errors.is_empty(), "{:?}", report.errors);
        let build = &report.builds[0];
        assert_eq!(build.schema_version, UNIFIED_BUILD_SCHEMA_VERSION);
        assert!(build.signed);
        let manifest = package_manifest(Path::new(&build.path));
        assert_eq!(manifest.schema_version, 4);
        assert_eq!(manifest.state.as_deref(), Some("signed"));
        let provenance = manifest.provenance.as_ref().expect("v4 provenance");
        assert_eq!(provenance.origin, "pc");
        assert_eq!(provenance.built_by.name, "3ds2apple-launcher");
        assert!(provenance.job_id.is_none() && provenance.draft_id.is_none());
        let signature = manifest.signature.as_ref().expect("signature");
        assert_eq!(signature.signer.as_deref(), Some("pc"));
        assert!(signature.signed_at.is_some());
        assert_eq!(signature.unsigned_sha256, sha256_hex(&fake_macho()));
        assert_eq!(manifest.pack.sha256, signed_sha);
        // The written manifest must not use the old .draft.dylib or a pack.unsignedSha field.
        let raw = read_package_entry(Path::new(&build.path), MANIFEST_FILE);
        let text = String::from_utf8(raw).unwrap();
        assert!(text.contains("\"state\": \"signed\""), "{text}");
        assert!(!text.contains("draft.dylib"), "{text}");
        assert!(!text.contains("pack.unsignedSha"), "{text}");
        // Round-trip through the desktop importer.
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let imported = import(&root2, Path::new(&build.path), &ImportOptions::default()).unwrap();
        assert_eq!(imported.schema_version, 4);
        assert!(imported.signed);
        let (summaries, _) = list(&root).unwrap();
        assert_eq!(summaries[0].schema_version, 4);
        assert!(summaries[0].signed);
        // --schema-version rejects unsupported values and unsigned exports.
        let mut bad = signed_options(&signed_path);
        bad.schema_version = Some(2);
        assert!(export(&root, Some(&[TITLE_ID.to_string()]), &bad).is_err());
        let mut unsigned = base_options();
        unsigned.schema_version = Some(4);
        assert!(export(&root, Some(&[TITLE_ID.to_string()]), &unsigned).is_err());
    }

    #[test]
    fn v4_manifest_matrix_and_illegal_combinations() {
        let signed = v4_signed_manifest();
        signed.validate().unwrap();
        let json = signed.to_json().unwrap();
        assert!(json.contains("\"state\": \"signed\""), "{json}");
        assert!(json.contains("\"provenance\""), "{json}");
        assert!(json.contains("\"signer\": \"pc\""), "{json}");
        assert!(json.contains("\"signedAt\""), "{json}");
        // Missing state/provenance/signature.
        let mut bad = signed.clone();
        bad.state = None;
        assert!(bad.validate().is_err());
        let mut bad = signed.clone();
        bad.provenance = None;
        assert!(bad.validate().is_err());
        let mut bad = signed.clone();
        bad.signature = None;
        assert!(bad.validate().is_err());
        // draft + signature is illegal.
        let draft = v4_draft_manifest(&signed.pack.sha256);
        draft.validate().unwrap();
        let mut bad = draft.clone();
        bad.signature = Some(valid_signature());
        assert!(bad.validate().is_err());
        // draft + origin=pc is illegal.
        let mut bad = draft.clone();
        bad.provenance.as_mut().unwrap().origin = "pc".to_string();
        assert!(bad.validate().is_err());
        // draft id must equal pack.sha256.
        let mut bad = draft.clone();
        bad.provenance.as_mut().unwrap().draft_id = Some("e".repeat(64));
        assert!(bad.validate().is_err());
        // device requires platform ios-device.
        let mut bad = draft.clone();
        bad.platform = "linux".to_string();
        assert!(bad.validate().is_err());
        // v4 signed origin=pc + signer=device is illegal.
        let mut bad = signed.clone();
        bad.signature.as_mut().unwrap().signer = Some(SIGNER_DEVICE.to_string());
        assert!(bad.validate().is_err());
        // invalid signer / signedAt / team.
        let mut bad = signed.clone();
        bad.signature.as_mut().unwrap().signer = Some("other".to_string());
        assert!(bad.validate().is_err());
        let mut bad = signed.clone();
        bad.signature.as_mut().unwrap().signed_at = Some("yesterday".to_string());
        assert!(bad.validate().is_err());
        let mut bad = signed.clone();
        bad.provenance.as_mut().unwrap().job_id = Some("a".repeat(16));
        assert!(bad.validate().is_err());
        let mut bad = signed.clone();
        bad.provenance.as_mut().unwrap().source_rom = Some(ProvenanceSourceRom {
            title_id: TITLE_ID.to_string(),
            bytes: 16384,
            sha256: "c".repeat(64),
        });
        assert!(bad.validate().is_err());
        // device provenance: missing jobId/draftId/sourceRom, launcher builtBy, bad toolchain consistency.
        let base_draft = v4_draft_manifest(&"a".repeat(64));
        for mutate in [0_u8, 1, 2, 3] {
            let mut bad = base_draft.clone();
            let prov = bad.provenance.as_mut().unwrap();
            match mutate {
                0 => prov.job_id = None,
                1 => prov.draft_id = None,
                2 => prov.source_rom = None,
                _ => prov.built_by.name = "3ds2apple-launcher".to_string(),
            }
            assert!(bad.validate().is_err(), "mutation {mutate} must fail");
        }
        let mut bad = base_draft.clone();
        bad.provenance.as_mut().unwrap().source_rom.as_mut().unwrap().title_id = "0004000000055E01".to_string();
        assert!(bad.validate().is_err());
        let mut bad = base_draft.clone();
        bad.provenance.as_mut().unwrap().build.threads = 0;
        assert!(bad.validate().is_err());
        let mut bad = base_draft.clone();
        bad.toolchain.llvm = "23.1.7".to_string();
        assert!(bad.validate().is_err());
        let mut bad = base_draft.clone();
        bad.build_options.lto = true;
        assert!(bad.validate().is_err());
        // v3 and older must not carry v4 fields.
        let mut bad = sample_manifest();
        bad.state = Some("signed".to_string());
        assert!(bad.validate().is_err());
        // Unknown fields are ignored on read.
        let mut value: serde_json::Value = serde_json::from_str(&signed.to_json().unwrap()).unwrap();
        value["unknownField"] = serde_json::Value::from(1);
        let text = serde_json::to_string_pretty(&value).unwrap();
        let parsed = BuildManifest::from_json(&text, Path::new("manifest.json")).unwrap();
        assert_eq!(parsed.state.as_deref(), Some("signed"));
    }

    #[test]
    fn sign_draft_round_trip_tiny_and_negative_cases() {
        let temp = tempdir().unwrap();
        let draft_root = temp.path().join("draft-root");
        let (draft_zip, draft_pack, _info) = write_draft_package(temp.path(), &draft_root);
        let draft_sha = sha256_hex(&draft_pack);
        let signed_path = temp.path().join("GamePack-signed.dylib");
        let signed_bytes = synthetic_arm64_dylib(0x0100_000C, 6, true);
        std::fs::write(&signed_path, &signed_bytes).unwrap();
        let signed_sha = sha256_hex(&signed_bytes);
        let output = temp.path().join("signed-v4.32a");
        let result = sign_draft(&SignDraftOptions {
            draft: draft_zip.clone(),
            signed_pack: signed_path.clone(),
            team_id: "Y9G6H5HXCS".to_string(),
            certificate_sha256: "d".repeat(64),
            certificate_serial: Some("0592F58D".to_string()),
            signature_identifier: Some("com.kratos.wda.xctrunner".to_string()),
            output: output.clone(),
            signed_at: Some("2026-12-30T02:35:00Z".to_string()),
            built_at: None,
        })
        .unwrap();
        assert_eq!(result.schema_version, 4);
        assert_eq!(result.signer, "pc");
        assert_eq!(result.draft_id, draft_sha);
        assert_eq!(result.unsigned_pack_sha256, draft_sha);
        assert_eq!(result.signed_pack_sha256, signed_sha);
        let manifest = package_manifest(&output);
        assert_eq!(manifest.state.as_deref(), Some("signed"));
        let provenance = manifest.provenance.as_ref().unwrap();
        assert_eq!(provenance.origin, "device");
        assert_eq!(provenance.draft_id.as_deref(), Some(draft_sha.as_str()));
        assert_eq!(provenance.job_id.as_deref(), Some("a1b2c3d4e5f60718"));
        assert_eq!(manifest.pack.file, pack_file_name(TITLE_ID));
        assert_eq!(manifest.pack.sha256, signed_sha);
        let signature = manifest.signature.as_ref().unwrap();
        assert_eq!(signature.signer.as_deref(), Some("pc"));
        assert_eq!(signature.unsigned_sha256, draft_sha);
        assert_eq!(signature.unsigned_bytes, draft_pack.len() as u64);
        assert_eq!(signature.signed_at.as_deref(), Some("2026-12-30T02:35:00Z"));
        // GameInfo pack record is normalized to the signed pack.
        let info_bytes = read_package_entry(&output, GAME_INFO_FILE);
        assert_eq!(sha256_hex(&info_bytes), manifest.game_info_sha256);
        let info = GameInfo::from_json(std::str::from_utf8(&info_bytes).unwrap(), Path::new("GameInfo.json")).unwrap();
        let info_pack = info.pack.unwrap();
        assert_eq!(info_pack.sha256, signed_sha);
        assert_eq!(info_pack.bytes, signed_bytes.len() as u64);
        assert_eq!(read_package_entry(&output, &manifest.pack.file), signed_bytes);
        // The draft itself must be refused by the importer; the signed v4 imports.
        let root2 = temp.path().join("root2");
        std::fs::create_dir_all(&root2).unwrap();
        let draft_error = import(&root2, &draft_zip, &ImportOptions::default()).unwrap_err();
        assert!(draft_error.to_string().contains("draft-not-signed"), "{draft_error}");
        let imported = import(&root2, &output, &ImportOptions::default()).unwrap();
        assert_eq!(imported.schema_version, 4);
        assert!(imported.signed);
        assert!(gameinfo::verify_package(&gameinfo::package_dir(&root2, TITLE_ID)).unwrap().ok);
        // A signed pack must carry LC_CODE_SIGNATURE.
        let unsigned_path = temp.path().join("unsigned.dylib");
        std::fs::write(&unsigned_path, synthetic_arm64_dylib(0x0100_000C, 6, false)).unwrap();
        let error = sign_draft(&SignDraftOptions {
            draft: draft_zip.clone(),
            signed_pack: unsigned_path,
            team_id: "Y9G6H5HXCS".to_string(),
            certificate_sha256: "d".repeat(64),
            certificate_serial: None,
            signature_identifier: None,
            output: temp.path().join("bad.32a"),
            signed_at: None,
            built_at: None,
        })
        .unwrap_err();
        assert!(error.to_string().contains("LC_CODE_SIGNATURE"), "{error}");
        // A draft pack without the code-signature slot is refused.
        let bad_draft = temp.path().join("bad-draft.32a");
        let draft_manifest = package_manifest(&draft_zip);
        let info_bytes = read_package_entry(&draft_zip, GAME_INFO_FILE);
        let fake_pack = fake_macho();
        let mut bad_manifest = v4_draft_manifest(&sha256_hex(&fake_pack));
        bad_manifest.display_name = draft_manifest.display_name.clone();
        bad_manifest.product_code = draft_manifest.product_code.clone();
        bad_manifest.aot_version = draft_manifest.aot_version;
        bad_manifest.pack.bytes = fake_pack.len() as u64;
        bad_manifest.game_info_sha256 = sha256_hex(&info_bytes);
        bad_manifest.validate().unwrap();
        let file = std::fs::File::create(&bad_draft).unwrap();
        let mut writer = ZipWriter::new(BufWriter::new(file));
        writer.add_data(MANIFEST_FILE, bad_manifest.to_json().unwrap().as_bytes()).unwrap();
        writer.add_data(&bad_manifest.pack.file, &fake_pack).unwrap();
        writer.add_data(GAME_INFO_FILE, &info_bytes).unwrap();
        let mut buffered = writer.finish().unwrap();
        buffered.flush().unwrap();
        let error = sign_draft(&SignDraftOptions {
            draft: bad_draft,
            signed_pack: signed_path,
            team_id: "Y9G6H5HXCS".to_string(),
            certificate_sha256: "d".repeat(64),
            certificate_serial: None,
            signature_identifier: None,
            output: temp.path().join("bad2.32a"),
            signed_at: None,
            built_at: None,
        })
        .unwrap_err();
        assert!(error.to_string().contains("LC_CODE_SIGNATURE"), "{error}");
    }

}
