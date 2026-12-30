using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Serialization;
using ThreeDsTwoApple.Launcher.Core.Device;
using ThreeDsTwoApple.Launcher.Core.Models;
using ThreeDsTwoApple.Launcher.Core.Util;

namespace ThreeDsTwoApple.Launcher.Core.Signing;

/// <summary>Request metadata written to <c>Library/Caches/Signing Inbox/import.json</c> (no secrets).</summary>
public sealed record SigningInboxRequest(
    [property: JsonPropertyName("requestId")] string RequestId,
    [property: JsonPropertyName("nonce")] string Nonce,
    [property: JsonPropertyName("bytes")] long Bytes,
    [property: JsonPropertyName("sha256")] string Sha256,
    [property: JsonPropertyName("createdAt")] DateTimeOffset CreatedAt,
    [property: JsonPropertyName("expiresAt")] DateTimeOffset? ExpiresAt);

/// <summary>Parsed <c>import-result.json</c> (canonical names plus read-only aliases).</summary>
public sealed record SigningInboxResult(
    string RequestId,
    string? Nonce,
    string State,
    string? Error,
    string? TeamId,
    string? CertificateSha256,
    string? CertificateSerial,
    DateTimeOffset? ProfileExpiresAt,
    DateTimeOffset? At)
{
    public bool IsImported => State == "imported";
    public bool IsFailed => State == "failed";
    public bool IsCancelled => State == "cancelled";
}

/// <summary>
/// 0.7.0 v2 Signing Inbox (deploy-time p12 import, channel B).
///
/// The launcher pushes the user's encrypted PKCS#12 file and a canonical
/// <c>import.json</c> (commit marker, pushed last) into the app container at
/// <c>Library/Caches/Signing Inbox/</c>; the app asks for the password on the
/// device and writes <c>import-result.json</c>. This service never reads the
/// p12, never handles or logs a password, and never reads private keys; it only
/// streams the file with devpush and parses the non-secret result.
/// </summary>
public sealed class SigningInboxService
{
    public const string InboxPath = "Library/Caches/Signing Inbox";
    public const string P12FileName = "identity.p12";
    public const string ImportFileName = "import.json";
    public const string ResultFileName = "import-result.json";
    public const string ImportFormat = "3ds2apple-p12-import";
    public const string ResultFormat = "3ds2apple-p12-import-result";
    public const int SchemaVersion = 1;
    public const long MaxP12Bytes = 1024 * 1024;
    public static readonly TimeSpan DefaultTimeout = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan DefaultPollInterval = TimeSpan.FromSeconds(2);

    private readonly DevPushClient _devpush;
    private readonly Action<string>? _log;

    public SigningInboxService(DevPushClient devpush, Action<string>? log = null)
    {
        _devpush = devpush ?? throw new ArgumentNullException(nameof(devpush));
        _log = log;
    }

    /// <summary>Validate the user-selected p12 path without reading its contents.</summary>
    public static string? ValidateP12Path(string? path, out long bytes)
    {
        bytes = 0;
        if (string.IsNullOrWhiteSpace(path))
        {
            return "identity-p12-missing";
        }
        var info = new FileInfo(path);
        if (!info.Exists)
        {
            return "identity-p12-missing";
        }
        var extension = info.Extension.ToLowerInvariant();
        if (extension is not (".p12" or ".pfx"))
        {
            return "identity-p12-invalid-extension";
        }
        if (info.Length < 1)
        {
            return "identity-p12-empty";
        }
        if (info.Length > MaxP12Bytes)
        {
            return "identity-p12-too-large";
        }
        bytes = info.Length;
        return null;
    }

    public static string NewRequestId() => Convert.ToHexString(RandomNumberGenerator.GetBytes(8)).ToLowerInvariant();
    public static string NewNonce() => Convert.ToHexString(RandomNumberGenerator.GetBytes(6)).ToLowerInvariant();

    /// <summary>
    /// Push the encrypted p12 and the canonical import.json into the app inbox.
    /// Order: clean stale files, put identity.p12, stat its size, put import.json
    /// last as the commit marker. Logs contain only requestId/bytes/state.
    /// </summary>
    public async Task<SigningInboxRequest> PushAsync(
        string bundleId,
        string p12Path,
        string? requestId = null,
        string? nonce = null,
        TimeSpan? expiresIn = null,
        string? udid = null,
        CancellationToken cancellationToken = default)
    {
        var validationError = ValidateP12Path(p12Path, out var bytes);
        if (validationError is not null)
        {
            throw new InvalidOperationException(validationError);
        }
        requestId ??= NewRequestId();
        nonce ??= NewNonce();
        var createdAt = DateTimeOffset.UtcNow;
        var expiresAt = createdAt + (expiresIn ?? TimeSpan.FromMinutes(15));
        var sha256 = await ComputeSha256Async(p12Path, cancellationToken).ConfigureAwait(false);
        await _devpush.MakeDirectoryAsync(bundleId, InboxPath, "app", udid, cancellationToken).ConfigureAwait(false);
        await RemoveIfPresentAsync(bundleId, InboxPath + "/" + P12FileName, udid, cancellationToken).ConfigureAwait(false);
        await RemoveIfPresentAsync(bundleId, InboxPath + "/" + ImportFileName, udid, cancellationToken).ConfigureAwait(false);
        await RemoveIfPresentAsync(bundleId, InboxPath + "/" + ResultFileName, udid, cancellationToken).ConfigureAwait(false);
        // Stream the user's original encrypted p12 straight to the device; no copy
        // is made in the workspace and the path/hash are never logged.
        await _devpush.PutAsync(bundleId, p12Path, InboxPath + "/" + P12FileName, "app", udid, null, cancellationToken).ConfigureAwait(false);
        var stat = await _devpush.StatAsync(bundleId, InboxPath + "/" + P12FileName, "app", udid, cancellationToken).ConfigureAwait(false);
        if (stat is null || stat.Size != bytes)
        {
            throw new InvalidOperationException($"identity-p12-size-mismatch: pushed {bytes} bytes but the inbox reports {(stat?.Size.ToString() ?? "missing")}");
        }
        var payload = new Dictionary<string, object?>
        {
            ["format"] = ImportFormat,
            ["schemaVersion"] = SchemaVersion,
            ["requestId"] = requestId,
            ["nonce"] = nonce,
            ["file"] = P12FileName,
            ["bytes"] = bytes,
            ["sha256"] = sha256,
            ["createdAt"] = createdAt.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ"),
            ["createdBy"] = new Dictionary<string, object?>
            {
                ["os"] = OperatingSystem.IsWindows() ? "windows" : OperatingSystem.IsMacOS() ? "macos" : "linux",
                ["version"] = LauncherInfo.Version,
            },
        };
        if (expiresIn is not null || true)
        {
            payload["expiresAt"] = expiresAt.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ");
        }
        var temp = Path.Combine(Path.GetTempPath(), "s2a-import-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            await File.WriteAllTextAsync(temp, JsonSerializer.Serialize(payload, Json.WriteOptions), cancellationToken).ConfigureAwait(false);
            // import.json is pushed last: it is the commit marker the app looks for.
            await _devpush.PutAsync(bundleId, temp, InboxPath + "/" + ImportFileName, "app", udid, null, cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            try { File.Delete(temp); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
        _log?.Invoke($"signing inbox: pushed request {requestId} ({bytes} bytes, expires {expiresAt:HH:mm:ss}Z)");
        return new SigningInboxRequest(requestId, nonce, bytes, sha256, createdAt, expiresAt);
    }

    /// <summary>Read and parse import-result.json; null when absent/unreadable/invalid.</summary>
    public async Task<SigningInboxResult?> ReadResultAsync(
        string bundleId,
        string? expectedRequestId = null,
        string? udid = null,
        CancellationToken cancellationToken = default)
    {
        var temp = Path.Combine(Path.GetTempPath(), "s2a-result-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            await _devpush.GetAsync(bundleId, InboxPath + "/" + ResultFileName, temp, "app", udid, null, cancellationToken).ConfigureAwait(false);
            var text = await File.ReadAllTextAsync(temp, cancellationToken).ConfigureAwait(false);
            return ParseResult(text, expectedRequestId);
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
            return null;
        }
        finally
        {
            try { File.Delete(temp); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }

    /// <summary>Parse result JSON; canonical names first, then read-only aliases.</summary>
    public static SigningInboxResult? ParseResult(string? text, string? expectedRequestId = null)
    {
        using var document = Json.TryParse(text);
        if (document is null || document.RootElement.ValueKind != JsonValueKind.Object)
        {
            return null;
        }
        var root = document.RootElement;
        var format = Json.String(root, "format");
        var schema = root.TryGetProperty("schemaVersion", out var schemaValue) && schemaValue.TryGetInt32(out var parsedSchema) ? parsedSchema : (int?)null;
        if (format != ResultFormat || schema != SchemaVersion)
        {
            return null;
        }
        var state = Json.String(root, "state");
        if (state is not ("imported" or "failed" or "cancelled"))
        {
            return null;
        }
        var requestId = Json.String(root, "requestId");
        if (string.IsNullOrWhiteSpace(requestId))
        {
            return null;
        }
        if (expectedRequestId is not null && !string.Equals(requestId, expectedRequestId, StringComparison.Ordinal))
        {
            return null;
        }
        var nonce = Json.String(root, "nonce", "token");
        // Canonical names win; read-only aliases keep older/other writers readable.
        var certificateSha256 = Json.String(root, "certificateSha256", "certSha256");
        var certificateSerial = Json.String(root, "certificateSerial", "serial");
        var profileExpiresAt = ParseTimestamp(Json.String(root, "profileExpiresAt", "certificateExpiresAt"));
        var at = ParseTimestamp(Json.String(root, "at"));
        return new SigningInboxResult(requestId, nonce, state, Json.String(root, "error"), Json.String(root, "teamId"), certificateSha256, certificateSerial, profileExpiresAt, at);
    }

    private static DateTimeOffset? ParseTimestamp(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }
        return DateTimeOffset.TryParse(value, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal | System.Globalization.DateTimeStyles.AdjustToUniversal, out var parsed) ? parsed : null;
    }

    /// <summary>Poll import-result.json until it matches the request or the timeout fires.</summary>
    public async Task<SigningInboxResult> WaitForResultAsync(
        string bundleId,
        string requestId,
        TimeSpan? timeout = null,
        TimeSpan? pollInterval = null,
        string? udid = null,
        CancellationToken cancellationToken = default)
    {
        var deadline = DateTimeOffset.UtcNow + (timeout ?? DefaultTimeout);
        var interval = pollInterval ?? DefaultPollInterval;
        while (true)
        {
            var result = await ReadResultAsync(bundleId, requestId, udid, cancellationToken).ConfigureAwait(false);
            if (result is not null)
            {
                _log?.Invoke($"signing inbox: result for {requestId} is {result.State}" + (result.Error is null ? string.Empty : " (" + result.Error + ")"));
                return result;
            }
            if (DateTimeOffset.UtcNow >= deadline)
            {
                _log?.Invoke($"signing inbox: timed out waiting for {requestId}");
                return new SigningInboxResult(requestId, null, "timeout", "launcher-wait-timeout", null, null, null, null, DateTimeOffset.UtcNow);
            }
            await Task.Delay(interval, cancellationToken).ConfigureAwait(false);
        }
    }

    /// <summary>Best-effort inbox cleanup: identity.p12, import.json and import-result.json.</summary>
    public async Task CleanupInboxAsync(string bundleId, bool keepFailedP12 = false, string? udid = null, CancellationToken cancellationToken = default)
    {
        if (!keepFailedP12)
        {
            await RemoveIfPresentAsync(bundleId, InboxPath + "/" + P12FileName, udid, cancellationToken).ConfigureAwait(false);
            await RemoveIfPresentAsync(bundleId, InboxPath + "/" + ImportFileName, udid, cancellationToken).ConfigureAwait(false);
            await RemoveIfPresentAsync(bundleId, InboxPath + "/" + ResultFileName, udid, cancellationToken).ConfigureAwait(false);
            await RemoveIfPresentAsync(bundleId, InboxPath, udid, cancellationToken).ConfigureAwait(false);
            return;
        }
        // keepFailedP12: leave the encrypted p12 + import.json for a retry/removal;
        // only the launcher-side result file is removed.
        await RemoveIfPresentAsync(bundleId, InboxPath + "/" + ResultFileName, udid, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>True when the inbox no longer lists the p12/import.json/result files.</summary>
    public async Task<bool> IsInboxClearedAsync(string bundleId, string? udid = null, CancellationToken cancellationToken = default)
    {
        try
        {
            var entries = await _devpush.ListAsync(bundleId, InboxPath, "app", udid, cancellationToken).ConfigureAwait(false);
            return entries.All(entry => entry.Name is not (P12FileName or ImportFileName or ResultFileName));
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
            return true;
        }
    }

    private async Task RemoveIfPresentAsync(string bundleId, string remotePath, string? udid, CancellationToken cancellationToken)
    {
        try
        {
            await _devpush.RemoveAsync(bundleId, remotePath, "app", udid, cancellationToken).ConfigureAwait(false);
        }
        catch (LauncherToolException error) when (error.Code is "path_not_found")
        {
        }
        catch (InvalidOperationException)
        {
        }
    }

    private static async Task<string> ComputeSha256Async(string path, CancellationToken cancellationToken)
    {
        await using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 64 * 1024, FileOptions.Asynchronous | FileOptions.SequentialScan);
        var hash = await SHA256.HashDataAsync(stream, cancellationToken).ConfigureAwait(false);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }
}
