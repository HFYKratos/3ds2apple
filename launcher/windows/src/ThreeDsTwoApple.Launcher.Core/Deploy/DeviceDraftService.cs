using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.Device;
using ThreeDsTwoApple.Launcher.Core.LauncherState;
using ThreeDsTwoApple.Launcher.Core.Models;
using ThreeDsTwoApple.Launcher.Core.Tools;
using ThreeDsTwoApple.Launcher.Core.Util;

namespace ThreeDsTwoApple.Launcher.Core.Deploy;

/// <summary>Target app recorded in the Export Here receipt.</summary>
public sealed record ExportTargetApp(string TeamId, string BundleId);

/// <summary>
/// Export Here receipt (<c>Documents/Export Here/&lt;TID&gt;/receipt.json</c>):
/// the commit marker written last by the app; no secrets, no absolute paths.
/// </summary>
public sealed record ExportReceipt(
    string Format,
    int SchemaVersion,
    string Status,
    string TitleId,
    string DraftId,
    string UnsignedFile,
    long UnsignedBytes,
    string UnsignedSha256,
    string DraftFile,
    long DraftBytes,
    string DraftSha256,
    ExportTargetApp TargetApp,
    bool RomIncluded,
    string? ExportedAt);

/// <summary>One validated draft pulled from <c>Documents/Export Here/&lt;TID&gt;/</c>.</summary>
public sealed record PulledDraft(
    string TitleId,
    string LocalDirectory,
    string DraftPath,
    string ManifestPath,
    string ReceiptPath,
    ExportReceipt Receipt,
    string DraftPackPath,
    byte[] DraftPack,
    string DraftPackSha256,
    long DraftPackBytes);

/// <summary>One signed v4 .32a produced by F4b (PC signs a device draft).</summary>
public sealed record F4bSignOutcome(
    string TitleId,
    string SignedPath,
    long Bytes,
    string Sha256,
    string DraftId,
    string TeamId,
    string CertificateSha256,
    bool Signed);

/// <summary>
/// 0.7.0 v2 F4b: pull device drafts from Export Here, gate the target app
/// identity, re-sign the adhoc draft with PcFreeSelfSigner.TrySelfSign, write a
/// signed v4 .32a through the builder/pack CLI (single .32a writer), push it to
/// Import Here and clean Export Here only after the matching signed pack was
/// imported. No PC p12, no password, no private-key export: the identity comes
/// from PcFreeIdentityLocator (existing PC-free identity).
/// </summary>
public sealed class DeviceDraftService
{
    public const string ExportHereRoot = "Documents/Export Here";
    public const string ImportHerePath = "Documents/Import Here";
    public const string GamePacksRoot = "Documents/GamePacks";
    public const string ReceiptFileName = "receipt.json";
    public const string ManifestFileName = "manifest.json";
    public const string DraftFileName = "draft.32a";
    public const string ReceiptFormat = "3ds2apple-export-receipt";
    public const int ReceiptSchemaVersion = 1;
    public static readonly TimeSpan DefaultPackCliTimeout = TimeSpan.FromMinutes(10);

    private readonly DevPushClient _devpush;
    private readonly IProcessRunner _runner;
    private readonly string _packCliPath;
    private readonly Action<string>? _log;
    private readonly Func<byte[], string, string, byte[], string, DateTimeOffset, (byte[]? Signed, string? Error)> _selfSign;

    public DeviceDraftService(
        DevPushClient devpush,
        IProcessRunner runner,
        string packCliPath,
        Action<string>? log = null,
        Func<byte[], string, string, byte[], string, DateTimeOffset, (byte[]? Signed, string? Error)>? selfSign = null)
    {
        _devpush = devpush ?? throw new ArgumentNullException(nameof(devpush));
        _runner = runner ?? throw new ArgumentNullException(nameof(runner));
        _packCliPath = packCliPath ?? throw new ArgumentNullException(nameof(packCliPath));
        _log = log;
        _selfSign = selfSign ?? ((input, bundleId, teamId, leafDer, keyPem, signingTime) =>
        {
            var ok = PcFreeSelfSigner.TrySelfSign(input, bundleId, teamId, leafDer, keyPem, signingTime, out var signed, out var error);
            return ok ? (signed, null) : (null, error);
        });
    }

    private static bool IsHex(string? value, int minLength, int maxLength)
    {
        if (value is null || value.Length < minLength || value.Length > maxLength) return false;
        foreach (var character in value)
        {
            if (!((character >= '0' && character <= '9') || (character >= 'a' && character <= 'f'))) return false;
        }
        return true;
    }

    private static bool IsTitleId(string? value) =>
        value is not null && value.Length == 16 && value.All(c => (c >= '0' && c <= '9') || (c >= 'A' && c <= 'F'));

    private static bool IsTeamId(string? value) =>
        value is not null && value.Length == 10 && value.All(c => (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'));

    private static bool IsSafeBundleId(string? value)
    {
        if (string.IsNullOrWhiteSpace(value) || value.Length > 155) return false;
        foreach (var c in value)
        {
            if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c is '.' or '-' or '_')) return false;
        }
        return true;
    }

    private static bool IsSafeTitleDirectory(string name) => IsTitleId(name);

    /// <summary>Parse and validate receipt.json; returns null and an error token/message when invalid.</summary>
    public static ExportReceipt? ParseReceipt(string? text, out string? error)
    {
        error = null;
        using var document = Json.TryParse(text);
        if (document is null || document.RootElement.ValueKind != JsonValueKind.Object)
        {
            error = "f4b-not-eligible: receipt.json is not valid JSON";
            return null;
        }
        var root = document.RootElement;
        var format = Json.String(root, "format");
        var schema = root.TryGetProperty("schemaVersion", out var schemaValue) && schemaValue.TryGetInt32(out var parsedSchema) ? parsedSchema : (int?)null;
        var status = Json.String(root, "status");
        if (format != ReceiptFormat || schema != ReceiptSchemaVersion || status != "ready")
        {
            error = "f4b-not-eligible: receipt format/schemaVersion/status is not 3ds2apple-export-receipt v1 ready";
            return null;
        }
        var titleId = Json.String(root, "titleID");
        if (!IsTitleId(titleId) || !(root.TryGetProperty("unsigned", out var unsignedElement) && unsignedElement.ValueKind == JsonValueKind.Object))
        {
            error = "f4b-not-eligible: receipt titleID or unsigned block is invalid";
            return null;
        }
        var draftId = Json.String(root, "draftId");
        var unsignedFile = Json.String(unsignedElement, "file");
        var unsignedSha = Json.String(unsignedElement, "sha256");
        var unsignedBytes = Json.Long(unsignedElement, "bytes") ?? 0;
        var draftFile = Json.String(root, "draftFile");
        var draftBytes = Json.Long(root, "draftBytes") ?? 0;
        var draftSha = Json.String(root, "draftSha256");
        if (!IsHex(draftId, 64, 64) || unsignedFile != "GamePack-" + titleId + ".dylib" || unsignedBytes <= 0 || !IsHex(unsignedSha, 64, 64) || draftFile != "draft.32a" || draftBytes <= 0 || !IsHex(draftSha, 64, 64))
        {
            error = "f4b-not-eligible: receipt draftId/unsigned/draft fields are invalid or inconsistent";
            return null;
        }
        if (draftId != unsignedSha)
        {
            error = "f4b-not-eligible: receipt draftId must equal unsigned.sha256";
            return null;
        }
        if (!(root.TryGetProperty("targetApp", out var targetElement) && targetElement.ValueKind == JsonValueKind.Object))
        {
            error = "f4b-not-eligible: receipt has no targetApp";
            return null;
        }
        var teamId = Json.String(targetElement, "teamId");
        var bundleId = Json.String(targetElement, "bundleId");
        if (!IsTeamId(teamId) || !IsSafeBundleId(bundleId))
        {
            error = "f4b-not-eligible: receipt targetApp.teamId/bundleId is invalid";
            return null;
        }
        var romIncluded = Json.Bool(root, "romIncluded") ?? false;
        var exportedAt = Json.String(root, "exportedAt");
        return new ExportReceipt(ReceiptFormat, ReceiptSchemaVersion, status!, titleId!, draftId!, unsignedFile!, unsignedBytes, unsignedSha!, draftFile!, draftBytes, draftSha!, new ExportTargetApp(teamId!, bundleId!), romIncluded, exportedAt);
    }

    /// <summary>
    /// Validate the draft manifest against the receipt. Returns null when valid;
    /// otherwise a token-prefixed message (f4b-not-eligible / draft-invalid).
    /// </summary>
    public static string? ValidateDraftManifest(string? manifestText, ExportReceipt receipt)
    {
        using var document = Json.TryParse(manifestText);
        if (document is null || document.RootElement.ValueKind != JsonValueKind.Object)
        {
            return "draft-invalid: manifest.json is not valid JSON";
        }
        var root = document.RootElement;
        if (Json.String(root, "format") != "3ds2apple-build" || (root.TryGetProperty("schemaVersion", out var schemaValue) && schemaValue.TryGetInt32(out var schema) ? schema : 0) != 4)
        {
            return "draft-invalid: manifest must be format 3ds2apple-build schemaVersion 4";
        }
        if (Json.String(root, "state") != "draft")
        {
            return "f4b-not-eligible: Export Here manifest state must be draft (signed packages are not drafts)";
        }
        if (Json.String(root, "platform") != "ios-device")
        {
            return "draft-invalid: draft platform must be ios-device";
        }
        if (!(root.TryGetProperty("provenance", out var provenance) && provenance.ValueKind == JsonValueKind.Object))
        {
            return "invalid-provenance: draft manifest has no provenance";
        }
        if ((provenance.TryGetProperty("schemaVersion", out var ps) && ps.TryGetInt32(out var provSchema) ? provSchema : 0) != 1 || Json.String(provenance, "origin") != "device")
        {
            return "invalid-provenance: draft provenance must be schemaVersion 1 origin device";
        }
        if (Json.String(provenance, "jobId") is not { } jobId || !IsHex(jobId, 16, 64))
        {
            return "invalid-provenance: draft provenance.jobId is missing or not lower-case hex";
        }
        if (Json.String(provenance, "draftId") != receipt.DraftId)
        {
            return "f4b-not-eligible: provenance.draftId does not match receipt.draftId";
        }
        if (!(provenance.TryGetProperty("sourceRom", out var sourceRom) && sourceRom.ValueKind == JsonValueKind.Object))
        {
            return "invalid-provenance: draft provenance.sourceRom is required for origin=device";
        }
        if (Json.String(sourceRom, "titleID") != receipt.TitleId || (Json.Long(sourceRom, "bytes") ?? 0) <= 0 || !IsHex(Json.String(sourceRom, "sha256"), 64, 64))
        {
            return "invalid-provenance: draft provenance.sourceRom is invalid or mismatched";
        }
        if (Json.String(root, "titleID") != receipt.TitleId)
        {
            return "f4b-not-eligible: manifest titleID does not match the Export Here directory";
        }
        if (!(root.TryGetProperty("pack", out var pack) && pack.ValueKind == JsonValueKind.Object))
        {
            return "draft-invalid: manifest has no pack record";
        }
        if (Json.String(pack, "file") != receipt.UnsignedFile || (Json.Long(pack, "bytes") ?? -1) != receipt.UnsignedBytes || Json.String(pack, "sha256") != receipt.UnsignedSha256 || Json.String(pack, "format") != "gamepack-macho")
        {
            return "f4b-not-eligible: manifest pack does not match receipt unsigned";
        }
        if (root.TryGetProperty("signature", out var signature) && signature.ValueKind is not JsonValueKind.Null and not JsonValueKind.Undefined)
        {
            return "draft-invalid: a state=draft manifest must not carry a signature block";
        }
        if ((root.TryGetProperty("rom", out var rom) && rom.ValueKind == JsonValueKind.Object && (Json.Bool(rom, "included") ?? false)) != receipt.RomIncluded)
        {
            return "f4b-not-eligible: manifest rom.included does not match receipt.romIncluded";
        }
        return null;
    }

    /// <summary>List title directories under Documents/Export Here (only canonical 16-hex TIDs).</summary>
    public async Task<IReadOnlyList<string>> ListDraftTitlesAsync(string bundleId, string? udid = null, CancellationToken cancellationToken = default)
    {
        try
        {
            var entries = await _devpush.ListAsync(bundleId, ExportHereRoot, "app", udid, cancellationToken).ConfigureAwait(false);
            return entries.Where(entry => entry.IsDir && IsSafeTitleDirectory(entry.Name)).Select(entry => entry.Name).OrderBy(name => name, StringComparer.Ordinal).ToList();
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
            return Array.Empty<string>();
        }
    }

    /// <summary>
    /// Pull and validate one Export Here slot into the local workspace. Every
    /// check runs before any device state is touched; Export Here is never
    /// modified here. Error messages start with f4b-not-eligible/draft-invalid.
    /// </summary>
    public async Task<PulledDraft> PullAsync(string bundleId, string titleId, string localRootDirectory, string? udid = null, CancellationToken cancellationToken = default)
    {
        if (!IsTitleId(titleId)) throw new InvalidOperationException("f4b-not-eligible: titleID must be 16 upper-case hex");
        var remoteDir = ExportHereRoot + "/" + titleId;
        var localDir = Path.Combine(localRootDirectory, "device-drafts", titleId);
        Directory.CreateDirectory(localDir);
        var receiptPath = Path.Combine(localDir, ReceiptFileName);
        var manifestPath = Path.Combine(localDir, ManifestFileName);
        var draftPath = Path.Combine(localDir, DraftFileName);
        await _devpush.GetAsync(bundleId, remoteDir + "/" + ReceiptFileName, receiptPath, "app", udid, null, cancellationToken).ConfigureAwait(false);
        var receiptText = await File.ReadAllTextAsync(receiptPath, cancellationToken).ConfigureAwait(false);
        var receipt = ParseReceipt(receiptText, out var receiptError) ?? throw new InvalidOperationException(receiptError);
        await _devpush.GetAsync(bundleId, remoteDir + "/" + ManifestFileName, manifestPath, "app", udid, null, cancellationToken).ConfigureAwait(false);
        var manifestText = await File.ReadAllTextAsync(manifestPath, cancellationToken).ConfigureAwait(false);
        var manifestError = ValidateDraftManifest(manifestText, receipt);
        if (manifestError is not null) throw new InvalidOperationException(manifestError);
        await _devpush.GetAsync(bundleId, remoteDir + "/" + DraftFileName, draftPath, "app", udid, null, cancellationToken).ConfigureAwait(false);
        var draftBytes = await File.ReadAllBytesAsync(draftPath, cancellationToken).ConfigureAwait(false);
        if (draftBytes.LongLength != receipt.DraftBytes || Sha256Hex(draftBytes) != receipt.DraftSha256)
        {
            throw new InvalidOperationException("f4b-not-eligible: draft.32a bytes/sha256 does not match receipt.draftBytes/draftSha256");
        }
        byte[] draftPack;
        byte[] insideManifest;
        try
        {
            using var archive = System.IO.Compression.ZipFile.OpenRead(draftPath);
            var packEntry = archive.GetEntry(receipt.UnsignedFile) ?? throw new InvalidOperationException("draft-invalid: draft.32a has no " + receipt.UnsignedFile);
            using (var stream = packEntry.Open())
            using (var memory = new MemoryStream())
            {
                await stream.CopyToAsync(memory, cancellationToken).ConfigureAwait(false);
                draftPack = memory.ToArray();
            }
            var manifestEntry = archive.GetEntry(ManifestFileName) ?? throw new InvalidOperationException("draft-invalid: draft.32a has no manifest.json");
            using (var stream = manifestEntry.Open())
            using (var memory = new MemoryStream())
            {
                await stream.CopyToAsync(memory, cancellationToken).ConfigureAwait(false);
                insideManifest = memory.ToArray();
            }
        }
        catch (System.IO.InvalidDataException exception)
        {
            throw new InvalidOperationException("draft-invalid: draft.32a is not a valid ZIP: " + exception.Message);
        }
        if (!insideManifest.AsSpan().SequenceEqual(File.ReadAllBytes(manifestPath)))
        {
            throw new InvalidOperationException("draft-invalid: sidecar manifest.json is not a byte-exact copy of the manifest inside draft.32a");
        }
        if (draftPack.LongLength != receipt.UnsignedBytes || Sha256Hex(draftPack) != receipt.UnsignedSha256)
        {
            throw new InvalidOperationException("draft-invalid: draft pack bytes/sha do not match receipt.unsigned");
        }
        var draftPackPath = Path.Combine(localDir, "draft-pack.dylib");
        await File.WriteAllBytesAsync(draftPackPath, draftPack, cancellationToken).ConfigureAwait(false);
        _log?.Invoke("device draft: pulled " + titleId + " (draft " + receipt.DraftId[..12] + "..., " + draftPack.LongLength + " bytes)");
        return new PulledDraft(titleId, localDir, draftPath, manifestPath, receiptPath, receipt, draftPackPath, draftPack, receipt.UnsignedSha256, draftPack.LongLength);
    }

    /// <summary>True when the receipt targetApp matches the selected PC-free identity.</summary>
    public static bool IsTargetIdentityMatch(ExportReceipt receipt, PcFreeSigningIdentity identity) =>
        identity.TeamId == receipt.TargetApp.TeamId && identity.BundleId == receipt.TargetApp.BundleId;

    /// <summary>
    /// Resolve the target app identity from the existing PC-free identity
    /// (PcFreeIdentityLocator) and require it to match receipt.targetApp.
    /// Production and WDA/test contexts are never mixed.
    /// </summary>
    public static PcFreeSigningIdentity ResolveTargetIdentity(LauncherWorkspace workspace, ExportReceipt receipt, out string? error)
    {
        error = null;
        if (!PcFreeIdentityLocator.TryLocate(workspace, out var identity, out var locateError) || identity is null)
        {
            error = "identity-mismatch: no PC-free identity is available" + (string.IsNullOrWhiteSpace(locateError) ? string.Empty : " (" + locateError + ")");
            return null!;
        }
        if (!IsTargetIdentityMatch(receipt, identity))
        {
            error = "f4b-not-eligible: selected identity (" + identity.BundleId + "/" + identity.TeamId + ") does not match receipt targetApp (" + receipt.TargetApp.BundleId + "/" + receipt.TargetApp.TeamId + ")";
            return null!;
        }
        error = null;
        return identity;
    }

    /// <summary>
    /// Re-sign the draft pack in place (TrySelfSign) and write the signed v4
    /// .32a through the builder/pack CLI. No p12/password is used; the identity
    /// PEM is read only for the self-sign call and never logged.
    /// </summary>
    public async Task<F4bSignOutcome> SignDraftAsync(
        PulledDraft pulled,
        PcFreeSigningIdentity identity,
        string outputPath,
        DateTimeOffset? signingTime = null,
        CancellationToken cancellationToken = default)
    {
        if (!IsTargetIdentityMatch(pulled.Receipt, identity))
        {
            throw new InvalidOperationException("f4b-not-eligible: identity " + identity.BundleId + "/" + identity.TeamId + " does not match receipt targetApp " + pulled.Receipt.TargetApp.BundleId + "/" + pulled.Receipt.TargetApp.TeamId);
        }
        if (identity.LeafCertificateDer is null || identity.LeafCertificateDer.Length == 0 || string.IsNullOrWhiteSpace(identity.IdentityPemPath))
        {
            throw new InvalidOperationException("identity-mismatch: the selected identity has no leaf certificate or key for signing");
        }
        var keyPem = await File.ReadAllTextAsync(identity.IdentityPemPath, cancellationToken).ConfigureAwait(false);
        var now = signingTime ?? DateTimeOffset.UtcNow;
        var (signed, signError) = _selfSign(pulled.DraftPack, pulled.Receipt.TargetApp.BundleId, identity.TeamId, identity.LeafCertificateDer, keyPem, now);
        if (signed is null || signed.Length == 0)
        {
            throw new InvalidOperationException("sign-failed: TrySelfSign failed: " + (signError ?? "unknown error"));
        }
        var workDir = pulled.LocalDirectory;
        var signedDylib = Path.Combine(workDir, "signed-pack.dylib");
        await File.WriteAllBytesAsync(signedDylib, signed, cancellationToken).ConfigureAwait(false);
        var args = new List<string>
        {
            "builds", "sign-draft", pulled.DraftPath,
            "--signed-pack", signedDylib,
            "--signature-team", identity.TeamId,
            "--signature-cert-sha256", identity.CertificateSha256,
            "--signature-identifier", pulled.Receipt.TargetApp.BundleId,
            "--output", outputPath,
            "--signed-at", now.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ"),
            "--json",
        };
        if (!string.IsNullOrWhiteSpace(identity.CertificateSha256) && pulled.Receipt.TargetApp.BundleId.Length > 0)
        {
            // certificate serial is optional in the pack CLI; only pass it when known via the profile-independent identity.
        }
        ProcessResult process;
        try
        {
            process = await _runner.RunAsync(new ProcessRequest(_packCliPath, args, Timeout: DefaultPackCliTimeout), null, null, cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            // The temporary signed dylib is not needed after the CLI read it; keep only on failure for debugging if desired.
        }
        if (!process.Started)
        {
            throw new InvalidOperationException("sign-failed: could not start the builder/pack CLI (" + _packCliPath + ")");
        }
        if (!process.Ok)
        {
            var message = process.Combined.Trim();
            if (message.Length > 400) message = message[..400];
            throw new InvalidOperationException("sign-failed: builds sign-draft failed: " + message);
        }
        try { File.Delete(signedDylib); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        if (!File.Exists(outputPath))
        {
            throw new InvalidOperationException("sign-failed: builds sign-draft reported success but wrote no output");
        }
        var outputBytes = await File.ReadAllBytesAsync(outputPath, cancellationToken).ConfigureAwait(false);
        var outputSha = Sha256Hex(outputBytes);
        SigningResultInfo parsed = ParseSignDraftOutput(process.StdOut);
        _log?.Invoke("device draft: signed " + pulled.TitleId + " via " + pulled.Receipt.TargetApp.BundleId + " (draft " + pulled.Receipt.DraftId[..12] + "..., pack " + outputSha[..12] + "..., " + outputBytes.LongLength + " bytes)");
        return new F4bSignOutcome(pulled.TitleId, outputPath, outputBytes.LongLength, outputSha, pulled.Receipt.DraftId, identity.TeamId, identity.CertificateSha256, true);
    }

    private sealed record SigningResultInfo(string? Sha256, string? DraftId);

    private static SigningResultInfo ParseSignDraftOutput(string stdout)
    {
        // --json prints one pretty JSON object; take the last balanced object.
        using var document = Json.TryParse(stdout);
        if (document is null || document.RootElement.ValueKind != JsonValueKind.Object)
        {
            return new SigningResultInfo(null, null);
        }
        return new SigningResultInfo(Json.String(document.RootElement, "sha256"), Json.String(document.RootElement, "draftId"));
    }

    /// <summary>Push the signed v4 .32a to Documents/Import Here (unique name, never overwrites).</summary>
    public async Task<string> PushSignedAsync(string bundleId, string signedPath, string? udid = null, CancellationToken cancellationToken = default)
    {
        if (!File.Exists(signedPath)) throw new InvalidOperationException("import-push-missing: the signed .32a does not exist");
        await _devpush.MakeDirectoryAsync(bundleId, ImportHerePath, "app", udid, cancellationToken).ConfigureAwait(false);
        var existing = new HashSet<string>(StringComparer.Ordinal);
        try
        {
            foreach (var entry in await _devpush.ListAsync(bundleId, ImportHerePath, "app", udid, cancellationToken).ConfigureAwait(false))
            {
                existing.Add(entry.Name);
            }
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
        }
        var baseName = Path.GetFileNameWithoutExtension(signedPath);
        var extension = Path.GetExtension(signedPath);
        var candidate = baseName + extension;
        var suffix = 2;
        while (existing.Contains(candidate))
        {
            candidate = baseName + "-" + suffix + extension;
            suffix++;
        }
        var remotePath = ImportHerePath + "/" + candidate;
        await _devpush.PutAsync(bundleId, signedPath, remotePath, "app", udid, null, cancellationToken).ConfigureAwait(false);
        _log?.Invoke("device draft: pushed signed package " + candidate + " to Import Here");
        return remotePath;
    }

    /// <summary>
    /// Confirm the signed pack was imported by the app (GamePacks/&lt;TID&gt;/pack.json
    /// signature.unsignedSha256 == draft sha) and only then remove Export Here/&lt;TID&gt;
    /// when its receipt still points at the same draft.
    /// </summary>
    public async Task<bool> ConfirmAndCleanupAsync(
        string bundleId,
        PulledDraft pulled,
        string? udid = null,
        CancellationToken cancellationToken = default)
    {
        var temp = Path.Combine(Path.GetTempPath(), "s2a-pack-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            await _devpush.GetAsync(bundleId, GamePacksRoot + "/" + pulled.TitleId + "/pack.json", temp, "app", udid, null, cancellationToken).ConfigureAwait(false);
            var text = await File.ReadAllTextAsync(temp, cancellationToken).ConfigureAwait(false);
            using var document = Json.TryParse(text);
            if (document is null || document.RootElement.ValueKind != JsonValueKind.Object)
            {
                return false;
            }
            var root = document.RootElement;
            var importedUnsigned = root.TryGetProperty("signature", out var signature) && signature.ValueKind == JsonValueKind.Object
                ? Json.String(signature, "unsignedSha256")
                : null;
            if (importedUnsigned is null)
            {
                return false;
            }
            if (!string.Equals(importedUnsigned, pulled.Receipt.UnsignedSha256, StringComparison.Ordinal))
            {
                return false;
            }
            // Only clean the exact slot we signed; a newer draft exported meanwhile stays.
            var remoteReceiptPath = ExportHereRoot + "/" + pulled.TitleId + "/" + ReceiptFileName;
            var checkPath = Path.Combine(Path.GetTempPath(), "s2a-receipt-" + Guid.NewGuid().ToString("N") + ".json");
            try
            {
                try
                {
                    await _devpush.GetAsync(bundleId, remoteReceiptPath, checkPath, "app", udid, null, cancellationToken).ConfigureAwait(false);
                }
                catch (LauncherToolException error) when (error.Code is "path_not_found")
                {
                    // The 0.7.0 app auto-cleans Documents/Export Here/<TID> as soon as the
                    // import succeeds (r6/r7). The matching pack.json above is the import
                    // confirmation, so a missing receipt means "already cleaned", not "not
                    // imported" (which used to make the CLI wait out the whole timeout).
                    _log?.Invoke("device draft: import confirmed for " + pulled.TitleId + "; Export Here already cleaned");
                    return true;
                }
                var currentReceipt = ParseReceipt(await File.ReadAllTextAsync(checkPath, cancellationToken).ConfigureAwait(false), out _);
                if (currentReceipt is null || currentReceipt.UnsignedSha256 != pulled.Receipt.UnsignedSha256)
                {
                    // A newer draft has been exported into the slot meanwhile; leave it alone.
                    _log?.Invoke("device draft: import confirmed for " + pulled.TitleId + "; Export Here slot replaced by a newer draft");
                    return true;
                }
            }
            finally
            {
                try { File.Delete(checkPath); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            }
            try
            {
                await _devpush.RemoveAsync(bundleId, ExportHereRoot + "/" + pulled.TitleId, "app", udid, cancellationToken).ConfigureAwait(false);
                _log?.Invoke("device draft: import confirmed for " + pulled.TitleId + "; Export Here slot cleaned");
            }
            catch (LauncherToolException error) when (error.Code is "path_not_found")
            {
            }
            return true;
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
            return false;
        }
        finally
        {
            try { File.Delete(temp); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }

    private static string Sha256Hex(byte[] bytes) => Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
}
