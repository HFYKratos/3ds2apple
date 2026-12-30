using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.Device;
using ThreeDsTwoApple.Launcher.Core.Deploy;
using ThreeDsTwoApple.Launcher.Core.LauncherState;
using ThreeDsTwoApple.Launcher.Core.Models;
using ThreeDsTwoApple.Launcher.Core.Signing;
using ThreeDsTwoApple.Launcher.Core.Util;

namespace ThreeDsTwoApple.Launcher.Core.Tools;

/// <summary>
/// Host/QA CLI for the 0.7.0 v2 launcher services (Signing Inbox p12 push and
/// F4b pull/sign/push/confirm). Exposed as <c>3ds2apple-launcher v2 ...</c>
/// (also wired for host tests against <c>devpush --mock-dir</c>). It never
/// receives or logs a password and never copies the p12 into the workspace; the
/// F4b identity comes from an explicit PEM only for host/QA harnesses (the
/// production UI uses PcFreeIdentityLocator).
/// </summary>
public static class V2Cli
{
    public const int Ok = 0;
    public const int Failed = 1;
    public const int Usage = 2;

    public static bool IsCommand(IReadOnlyList<string> args) => args.Count > 0 && args[0] == "v2";

    public static int Run(string[] args, TextWriter output, TextWriter error)
    {
        try
        {
            var options = ParseOptions(args.Skip(1).ToArray(), out var positional);
            if (positional.Count < 2)
            {
                error.WriteLine(UsageText);
                return Usage;
            }
            var group = positional[0];
            var command = positional[1];
            var json = options.ContainsKey("--json");
            var devpush = CreateDevPush(options);
            var bundleId = Required(options, "--bundle-id");
            var udid = Optional(options, "--udid");
            Action<string> log = message => error.WriteLine("v2: " + message);
            var service = new SigningInboxService(devpush, log);
            var draftService = new DeviceDraftService(devpush, new ProcessRunner(), ResolveTool(options, "--pack-cli", "3ds2apple-pack"), log);

            if (group == "signing-inbox")
            {
                switch (command)
                {
                    case "push":
                    {
                        var p12 = Required(options, "--p12");
                        var request = service.PushAsync(bundleId, p12, Optional(options, "--request-id"), Optional(options, "--nonce"), ParseDuration(options, "--expires-seconds"), udid).GetAwaiter().GetResult();
                        Emit(json, output, new Dictionary<string, object?>
                        {
                            ["command"] = "signing-inbox-push",
                            ["bundleId"] = bundleId,
                            ["requestId"] = request.RequestId,
                            ["nonce"] = request.Nonce,
                            ["bytes"] = request.Bytes,
                            ["expiresAt"] = request.ExpiresAt?.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ"),
                        }, $"pushed signing identity request {request.RequestId} ({request.Bytes} bytes); waiting for the device-side password entry");
                        return Ok;
                    }
                    case "wait":
                    {
                        var requestId = Required(options, "--request-id");
                        var result = service.WaitForResultAsync(bundleId, requestId, ParseDuration(options, "--timeout-seconds") ?? TimeSpan.FromSeconds(600), ParseDuration(options, "--poll-ms") ?? TimeSpan.FromMilliseconds(2000), udid).GetAwaiter().GetResult();
                        Emit(json, output, ResultPayload(result), $"request {requestId}: {result.State}" + (result.Error is null ? string.Empty : " (" + result.Error + ")"));
                        return result.State is "imported" or "failed" or "cancelled" ? Ok : Failed;
                    }
                    case "cleanup":
                    {
                        service.CleanupInboxAsync(bundleId, options.ContainsKey("--keep-failed-p12"), udid).GetAwaiter().GetResult();
                        Emit(json, output, new Dictionary<string, object?> { ["command"] = "signing-inbox-cleanup", ["bundleId"] = bundleId, ["cleared"] = service.IsInboxClearedAsync(bundleId, udid).GetAwaiter().GetResult() }, "signing inbox cleaned");
                        return Ok;
                    }
                    case "roundtrip":
                    {
                        var p12 = Required(options, "--p12");
                        var request = service.PushAsync(bundleId, p12, null, null, null, udid).GetAwaiter().GetResult();
                        var result = service.WaitForResultAsync(bundleId, request.RequestId, ParseDuration(options, "--timeout-seconds") ?? TimeSpan.FromSeconds(600), ParseDuration(options, "--poll-ms") ?? TimeSpan.FromMilliseconds(2000), udid).GetAwaiter().GetResult();
                        var imported = result.IsImported;
                        if (imported)
                        {
                            service.CleanupInboxAsync(bundleId, udid: udid).GetAwaiter().GetResult();
                            // Report the state AFTER the cleanup, not the pre-clean state
                            // (import-result.json/import.json/identity.p12 are still present
                            // when the result is first read; cleanup removes them).
                            var cleared = service.IsInboxClearedAsync(bundleId, udid).GetAwaiter().GetResult();
                            var payload = ResultPayload(result);
                            payload["inboxCleared"] = cleared;
                            Emit(json, output, payload, $"request {request.RequestId}: imported (inbox cleared={cleared})");
                            return Ok;
                        }
                        var keepFailed = options.ContainsKey("--keep-failed-p12");
                        service.CleanupInboxAsync(bundleId, keepFailed, udid).GetAwaiter().GetResult();
                        Emit(json, output, ResultPayload(result), $"request {request.RequestId}: {result.State}" + (result.Error is null ? string.Empty : " (" + result.Error + ")"));
                        return Failed;
                    }
                    default:
                        error.WriteLine(UsageText);
                        return Usage;
                }
            }
            if (group == "f4b")
            {
                switch (command)
                {
                    case "list":
                    {
                        var titles = draftService.ListDraftTitlesAsync(bundleId, udid).GetAwaiter().GetResult();
                        Emit(json, output, new Dictionary<string, object?> { ["command"] = "f4b-list", ["bundleId"] = bundleId, ["titles"] = titles }, titles.Count == 0 ? "no device drafts in Export Here" : "device drafts: " + string.Join(", ", titles));
                        return Ok;
                    }
                    case "pull":
                    {
                        var titleId = Required(options, "--title-id");
                        var workspace = Required(options, "--workspace-dir");
                        var pulled = draftService.PullAsync(bundleId, titleId, workspace, udid).GetAwaiter().GetResult();
                        Emit(json, output, new Dictionary<string, object?>
                        {
                            ["command"] = "f4b-pull",
                            ["titleID"] = pulled.TitleId,
                            ["draftId"] = pulled.Receipt.DraftId,
                            ["draftSha256"] = pulled.Receipt.DraftSha256,
                            ["unsignedBytes"] = pulled.Receipt.UnsignedBytes,
                            ["unsignedSha256"] = pulled.Receipt.UnsignedSha256,
                            ["targetApp"] = new Dictionary<string, object?> { ["teamId"] = pulled.Receipt.TargetApp.TeamId, ["bundleId"] = pulled.Receipt.TargetApp.BundleId },
                        }, $"pulled draft {pulled.TitleId} ({pulled.Receipt.DraftId[..12]}..., {pulled.Receipt.UnsignedBytes} bytes)");
                        return Ok;
                    }
                    case "roundtrip":
                    {
                        var titleId = Required(options, "--title-id");
                        var workspace = Required(options, "--workspace-dir");
                        var identity = ResolveIdentity(options);
                        try
                        {
                        var pulled = draftService.PullAsync(bundleId, titleId, workspace, udid).GetAwaiter().GetResult();
                        var outputDir = Optional(options, "--output-dir") ?? Path.Combine(workspace, "export", "32a");
                        Directory.CreateDirectory(outputDir);
                        var outputPath = Path.Combine(outputDir, pulled.TitleId + "-f4b.32a");
                        var outcome = draftService.SignDraftAsync(pulled, identity, outputPath, null, CancellationToken.None).GetAwaiter().GetResult();
                        var remote = draftService.PushSignedAsync(bundleId, outcome.SignedPath, udid).GetAwaiter().GetResult();
                        var confirmed = false;
                        var confirmTimeout = ParseDuration(options, "--confirm-timeout-seconds") ?? TimeSpan.FromSeconds(60);
                        var confirmPoll = ParseDuration(options, "--poll-ms") ?? TimeSpan.FromMilliseconds(1000);
                        var deadline = DateTimeOffset.UtcNow + confirmTimeout;
                        while (DateTimeOffset.UtcNow <= deadline)
                        {
                            if (draftService.ConfirmAndCleanupAsync(bundleId, pulled, udid).GetAwaiter().GetResult())
                            {
                                confirmed = true;
                                break;
                            }
                            if (confirmTimeout <= TimeSpan.Zero) break;
                            Thread.Sleep(confirmPoll);
                        }
                        Emit(json, output, new Dictionary<string, object?>
                        {
                            ["command"] = "f4b-roundtrip",
                            ["titleID"] = outcome.TitleId,
                            ["draftId"] = outcome.DraftId,
                            ["signedPath"] = outcome.SignedPath,
                            ["bytes"] = outcome.Bytes,
                            ["sha256"] = outcome.Sha256,
                            ["pushedRemotePath"] = remote,
                            ["confirmed"] = confirmed,
                            ["teamId"] = outcome.TeamId,
                            ["certificateSha256"] = outcome.CertificateSha256,
                        }, $"signed {outcome.TitleId} ({outcome.Sha256[..12]}..., {outcome.Bytes} bytes), pushed to {remote}, confirmed={confirmed}");
                        // An unconfirmed import (device did not show/confirm the matching
                        // pack.json within the timeout) must not look like success to CI/QA harnesses.
                        return confirmed ? Ok : Failed;
                        }
                        finally
                        {
                            // --identity-workspace materializes a temporary cert+key PEM under the
                            // workspace work directory; remove it as soon as the signing step is done.
                            if (Optional(options, "--identity-workspace") is not null)
                            {
                                PcFreeDirectoryCleanup.DeleteQuietly(identity.TemporaryDirectory);
                            }
                        }
                    }
                    default:
                        error.WriteLine(UsageText);
                        return Usage;
                }
            }
            error.WriteLine(UsageText);
            return Usage;
        }
        catch (Exception exception) when (exception is InvalidOperationException or IOException or LauncherToolException)
        {
            var code = exception is LauncherToolException tool ? " [tool:" + tool.Code + "]" : string.Empty;
            error.WriteLine("v2: error" + code + ": " + exception.Message);
            return Failed;
        }
    }

    private static Dictionary<string, object?> ResultPayload(SigningInboxResult result) => new()
    {
        ["command"] = "signing-inbox-result",
        ["requestId"] = result.RequestId,
        ["state"] = result.State,
        ["error"] = result.Error,
        ["teamId"] = result.TeamId,
        ["certificateSha256"] = result.CertificateSha256,
        ["certificateSerial"] = result.CertificateSerial,
        ["profileExpiresAt"] = result.ProfileExpiresAt?.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ"),
        ["at"] = result.At?.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ"),
    };

    /// <summary>
    /// Resolve the F4b signing identity: either the production locator
    /// (<c>--identity-workspace DIR</c>: signed IPA + plumesign key store, the
    /// same path the GUI's PC-free export uses) or the explicit host/QA harness
    /// input (<c>--identity-pem FILE --target-bundle ID --team TEAM</c>).
    /// </summary>
    private static PcFreeSigningIdentity ResolveIdentity(Dictionary<string, string?> options)
    {
        var identityWorkspace = Optional(options, "--identity-workspace");
        if (identityWorkspace is not null)
        {
            if (!Directory.Exists(identityWorkspace))
            {
                throw new InvalidOperationException("identity-workspace-missing: " + identityWorkspace + " does not exist");
            }
            var workspace = LauncherWorkspace.Open(identityWorkspace);
            if (!PcFreeIdentityLocator.TryLocate(workspace, out var located, out var locateError) || located is null)
            {
                throw new InvalidOperationException("identity-unavailable: " + (locateError ?? PcFreeIdentityLocator.NoIdentityMessage));
            }
            return located;
        }
        var pemPath = Required(options, "--identity-pem");
        var targetBundle = Required(options, "--target-bundle");
        var teamId = Required(options, "--team");
        return LoadIdentity(pemPath, targetBundle, teamId);
    }

    private static PcFreeSigningIdentity LoadIdentity(string pemPath, string bundleId, string teamId)
    {
        if (!File.Exists(pemPath))
        {
            throw new InvalidOperationException("identity-pem-missing: " + pemPath + " does not exist");
        }
        var pem = File.ReadAllText(pemPath);
        var certText = ExtractPemBlock(pem, "CERTIFICATE") ?? throw new InvalidOperationException("identity-invalid: no CERTIFICATE block in the identity PEM");
        var certDer = Convert.FromBase64String(certText);
        var certSha = Convert.ToHexString(SHA256.HashData(certDer)).ToLowerInvariant();
        // The key stays in memory for this process only; identity.Query never logs it.
        return new PcFreeSigningIdentity(teamId, certSha, null, false, "cli", pemPath, "cli", Path.GetDirectoryName(pemPath) ?? ".", Array.Empty<string>(), bundleId, certDer);
    }

    private static string? ExtractPemBlock(string pem, string label)
    {
        var begin = "-----BEGIN " + label + "-----";
        var end = "-----END " + label + "-----";
        var start = pem.IndexOf(begin, StringComparison.Ordinal);
        if (start < 0) return null;
        var finish = pem.IndexOf(end, start, StringComparison.Ordinal);
        if (finish < 0) return null;
        var body = pem[(start + begin.Length)..finish];
        return string.Concat(body.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
    }

    private static DevPushClient CreateDevPush(Dictionary<string, string?> options)
    {
        var path = ResolveTool(options, "--devpush", "devpush");
        return new DevPushClient(new ProcessRunner(), path, Optional(options, "--mock-dir"));
    }

    /// <summary>
    /// Resolve an external tool (devpush, 3ds2apple-pack): explicit option first,
    /// then the launcher payload layout <c>&lt;BaseDirectory&gt;/Bin/&lt;tool&gt;</c>,
    /// then <c>&lt;BaseDirectory&gt;/&lt;tool&gt;</c>, then the bare name on PATH.
    /// </summary>
    internal static string ResolveTool(Dictionary<string, string?> options, string option, string executable, string? baseDirectory = null)
    {
        var explicitPath = Optional(options, option);
        if (explicitPath is not null)
        {
            return explicitPath;
        }
        var fileName = OperatingSystem.IsWindows() ? executable + ".exe" : executable;
        var launcherDirectory = baseDirectory ?? AppContext.BaseDirectory;
        foreach (var candidate in new[]
        {
            Path.Combine(launcherDirectory, "Bin", fileName),
            Path.Combine(launcherDirectory, fileName),
        })
        {
            if (File.Exists(candidate))
            {
                return candidate;
            }
        }
        return executable;
    }

    private static void Emit(bool json, TextWriter output, Dictionary<string, object?> payload, string text)
    {
        if (json)
        {
            output.WriteLine(JsonSerializer.Serialize(payload, Json.WriteOptions));
        }
        else
        {
            output.WriteLine(text);
        }
    }

    private static Dictionary<string, string?> ParseOptions(string[] args, out List<string> positional)
    {
        var options = new Dictionary<string, string?>(StringComparer.Ordinal);
        positional = new List<string>();
        for (var index = 0; index < args.Length; index++)
        {
            var argument = args[index];
            if (argument.StartsWith("--", StringComparison.Ordinal))
            {
                if (index + 1 < args.Length && !args[index + 1].StartsWith("--", StringComparison.Ordinal))
                {
                    options[argument] = args[++index];
                }
                else
                {
                    options[argument] = null;
                }
            }
            else
            {
                positional.Add(argument);
            }
        }
        return options;
    }

    private static string Required(Dictionary<string, string?> options, string name) =>
        Optional(options, name) is { Length: > 0 } value ? value : throw new InvalidOperationException("usage: missing " + name);

    private static string? Optional(Dictionary<string, string?> options, string name) =>
        options.TryGetValue(name, out var value) && !string.IsNullOrWhiteSpace(value) ? value : null;

    private static TimeSpan? ParseDuration(Dictionary<string, string?> options, string name)
    {
        if (!options.TryGetValue(name, out var raw) || string.IsNullOrWhiteSpace(raw)) return null;
        if (!double.TryParse(raw, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var value) || value < 0)
        {
            throw new InvalidOperationException("usage: " + name + " must be a non-negative number");
        }
        return name switch
        {
            "--poll-ms" => TimeSpan.FromMilliseconds(value),
            "--expires-seconds" => TimeSpan.FromSeconds(value),
            "--confirm-timeout-seconds" => TimeSpan.FromSeconds(value),
            _ => TimeSpan.FromSeconds(value),
        };
    }

    public const string UsageText =
        "usage: 3ds2apple-launcher v2 <group> <command> [options]\n" +
        "  signing-inbox push --bundle-id B --p12 FILE [--request-id R] [--nonce N] [--expires-seconds S]\n" +
        "  signing-inbox wait --bundle-id B --request-id R [--timeout-seconds S] [--poll-ms M]\n" +
        "  signing-inbox cleanup --bundle-id B [--keep-failed-p12]\n" +
        "  signing-inbox roundtrip --bundle-id B --p12 FILE [--timeout-seconds S] [--keep-failed-p12]\n" +
        "  f4b list --bundle-id B\n" +
        "  f4b pull --bundle-id B --title-id TID --workspace-dir DIR\n" +
        "  f4b roundtrip --bundle-id B --title-id TID --workspace-dir DIR\n" +
        "                (--identity-pem FILE --target-bundle ID --team TEAM | --identity-workspace DIR)\n" +
        "                [--pack-cli PATH] [--output-dir DIR] [--confirm-timeout-seconds S]\n" +
        "  common: [--devpush PATH] [--pack-cli PATH] [--mock-dir DIR] [--udid UDID] [--json]\n" +
        "  tools:  --devpush/--pack-cli default to <launcher dir>/Bin/<tool>, then <launcher dir>/<tool>, then PATH.\n" +
        "  note:  --identity-pem is a host/QA harness input (kept in memory, never logged);\n" +
        "         --identity-workspace resolves the identity with PcFreeIdentityLocator from a workspace\n" +
        "         whose signed IPA (work/signed/*.ipa) + plumesign key store carry the Apple development identity.";
}
