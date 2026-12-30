using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core.Device;
using ThreeDsTwoApple.Launcher.Core.Signing;
using ThreeDsTwoApple.Launcher.Core.Tools;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// 0.7.0 v2 Signing Inbox (channel B): canonical import.json/import-result.json
/// fields, read-only aliases, size/extension validation, cleanup and no-secret
/// logging. The fake devpush runner emulates the container operations.
/// </summary>
public sealed class SigningInboxServiceTests
{
    private const string BundleId = "com.kratos.3ds2apple.Y9G6H5HXCS";

    [Fact]
    public async Task PushWritesCanonicalImportJsonAfterTheP12()
    {
        using var temp = new TempDir();
        var p12 = WriteFile(temp, "user-secret.p12", Enumerable.Range(0, 777).Select(i => (byte)(i % 251)).ToArray());
        var runner = new FakeDevPushRunner();
        var logs = new List<string>();
        var service = new SigningInboxService(new DevPushClient(runner, "devpush"), logs.Add);
        var request = await service.PushAsync(BundleId, p12);

        var commands = runner.Calls.Select(call => call.Command + " " + call.Path).ToList();
        var putP12 = commands.FindIndex(line => line == "put Library/Caches/Signing Inbox/identity.p12");
        var putManifest = commands.FindIndex(line => line == "put Library/Caches/Signing Inbox/import.json");
        Assert.True(putP12 >= 0, string.Join("; ", commands));
        Assert.True(putManifest > putP12, string.Join("; ", commands));
        Assert.Equal("mkdir Library/Caches/Signing Inbox", commands.First());
        Assert.Equal(1, runner.Calls.Count(call => call.Command == "mkdir"));
        Assert.Equal(777, runner.Files["Library/Caches/Signing Inbox/identity.p12"].Length);
        var manifestText = System.Text.Encoding.UTF8.GetString(runner.Files["Library/Caches/Signing Inbox/import.json"]);
        using var doc = JsonDocument.Parse(manifestText);
        var root = doc.RootElement;
        Assert.Equal("3ds2apple-p12-import", root.GetProperty("format").GetString());
        Assert.Equal(1, root.GetProperty("schemaVersion").GetInt32());
        Assert.Equal(request.RequestId, root.GetProperty("requestId").GetString());
        Assert.Equal(request.Nonce, root.GetProperty("nonce").GetString());
        Assert.Equal("identity.p12", root.GetProperty("file").GetString());
        Assert.Equal(777, root.GetProperty("bytes").GetInt64());
        Assert.Equal(request.Sha256, root.GetProperty("sha256").GetString());
        Assert.True(root.TryGetProperty("createdBy", out var createdBy));
        Assert.False(string.IsNullOrWhiteSpace(createdBy.GetProperty("os").GetString()));
        Assert.False(string.IsNullOrWhiteSpace(createdBy.GetProperty("version").GetString()));
        Assert.True(root.TryGetProperty("expiresAt", out _));
        Assert.False(root.TryGetProperty("fileName", out _));
        Assert.False(root.TryGetProperty("launcher", out _));
        Assert.DoesNotContain("password", manifestText, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("passphrase", manifestText, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("privateKey", manifestText, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("secret", manifestText, StringComparison.OrdinalIgnoreCase);
        var allLogs = string.Join("\n", logs);
        Assert.Contains(request.RequestId, allLogs);
        Assert.DoesNotContain("user-secret", allLogs);
        Assert.DoesNotContain(request.Sha256, allLogs);
        Assert.DoesNotContain("password", allLogs, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void ParseResultReadsCanonicalNamesThenAliases()
    {
        const string sha = "9999999999999999999999999999999999999999999999999999999999999999";
        var canonical = "{\"format\":\"3ds2apple-p12-import-result\",\"schemaVersion\":1,\"requestId\":\"5f0c2a9d7b1e4c63\",\"nonce\":\"a1b2c3d4e5f6\",\"state\":\"imported\",\"error\":null,\"teamId\":\"Y9G6H5HXCS\",\"certificateSha256\":\"" + sha + "\",\"certificateSerial\":\"0592F58D\",\"profileExpiresAt\":\"2027-01-05T04:13:05Z\",\"at\":\"2026-12-30T02:41:00Z\"}";
        var parsed = SigningInboxService.ParseResult(canonical, "5f0c2a9d7b1e4c63");
        Assert.NotNull(parsed);
        Assert.True(parsed!.IsImported);
        Assert.Equal("Y9G6H5HXCS", parsed.TeamId);
        Assert.Equal(sha, parsed.CertificateSha256);
        Assert.Equal("0592F58D", parsed.CertificateSerial);
        Assert.Null(parsed.Error);
        Assert.NotNull(parsed.ProfileExpiresAt);
        Assert.Null(SigningInboxService.ParseResult(canonical, "other-request"));
        const string aliases = "{\"format\":\"3ds2apple-p12-import-result\",\"schemaVersion\":1,\"requestId\":\"r\",\"token\":\"tok\",\"state\":\"failed\",\"error\":\"identity-wrong-password\",\"certSha256\":\"\",\"serial\":\"S1\",\"at\":\"2026-12-30T02:40:30Z\"}";
        var aliasResult = SigningInboxService.ParseResult(aliases, "r");
        Assert.NotNull(aliasResult);
        Assert.Equal("tok", aliasResult!.Nonce);
        Assert.Equal("S1", aliasResult.CertificateSerial);
        Assert.True(aliasResult.IsFailed);
        Assert.Equal("identity-wrong-password", aliasResult.Error);
        var both = canonical.Replace("\"certificateSerial\":\"0592F58D\"", "\"certificateSerial\":\"CANON\",\"serial\":\"ALIAS\"");
        Assert.Equal("CANON", SigningInboxService.ParseResult(both)!.CertificateSerial);
        Assert.Null(SigningInboxService.ParseResult("not json"));
        Assert.Null(SigningInboxService.ParseResult("{\"format\":\"other\",\"schemaVersion\":1,\"requestId\":\"r\",\"state\":\"imported\"}"));
        Assert.Null(SigningInboxService.ParseResult("{\"format\":\"3ds2apple-p12-import-result\",\"schemaVersion\":1,\"requestId\":\"r\",\"state\":\"weird\"}"));
    }

    [Fact]
    public async Task WaitReturnsFailedAndCancelledStates()
    {
        foreach (var (state, error) in new[] { ("failed", "identity-wrong-password"), ("cancelled", "identity-cancelled") })
        {
            var runner = new FakeDevPushRunner();
            runner.Files["Library/Caches/Signing Inbox/import-result.json"] = JsonSerializer.SerializeToUtf8Bytes(new Dictionary<string, object?>
            {
                ["format"] = "3ds2apple-p12-import-result",
                ["schemaVersion"] = 1,
                ["requestId"] = "req123",
                ["state"] = state,
                ["error"] = error,
                ["at"] = "2026-12-30T02:40:30Z",
            });
            var service = new SigningInboxService(new DevPushClient(runner, "devpush"));
            var result = await service.WaitForResultAsync(BundleId, "req123", TimeSpan.FromSeconds(1), TimeSpan.FromMilliseconds(10));
            Assert.Equal(state, result.State);
            Assert.Equal(error, result.Error);
        }
    }

    [Fact]
    public async Task WaitTimesOutAndCleanupClearsTheInbox()
    {
        using var temp = new TempDir();
        var p12 = WriteFile(temp, "a.p12", new byte[] { 1, 2, 3 });
        var runner = new FakeDevPushRunner();
        var service = new SigningInboxService(new DevPushClient(runner, "devpush"));
        var request = await service.PushAsync(BundleId, p12);
        var result = await service.WaitForResultAsync(BundleId, request.RequestId, TimeSpan.FromMilliseconds(80), TimeSpan.FromMilliseconds(20));
        Assert.Equal("timeout", result.State);
        Assert.Equal("launcher-wait-timeout", result.Error);
        Assert.False(await service.IsInboxClearedAsync(BundleId));
        await service.CleanupInboxAsync(BundleId);
        Assert.True(await service.IsInboxClearedAsync(BundleId));
        Assert.DoesNotContain(runner.Files.Keys, key => key.Contains("identity.p12") || key.EndsWith("import.json") || key.EndsWith("import-result.json"));
    }

    [Fact]
    public void P12ValidationRejectsMissingOversizeAndWrongExtension()
    {
        using var temp = new TempDir();
        Assert.Equal("identity-p12-missing", SigningInboxService.ValidateP12Path(Path.Combine(temp.Path, "nope.p12"), out _));
        Assert.Equal("identity-p12-missing", SigningInboxService.ValidateP12Path(null, out _));
        var txt = WriteFile(temp, "notes.txt", new byte[] { 1 });
        Assert.Equal("identity-p12-invalid-extension", SigningInboxService.ValidateP12Path(txt, out _));
        var empty = WriteFile(temp, "empty.p12", Array.Empty<byte>());
        Assert.Equal("identity-p12-empty", SigningInboxService.ValidateP12Path(empty, out _));
        var big = WriteFile(temp, "big.p12", new byte[1024 * 1024 + 1]);
        Assert.Equal("identity-p12-too-large", SigningInboxService.ValidateP12Path(big, out _));
        var good = WriteFile(temp, "good.pfx", new byte[] { 1, 2, 3, 4 });
        Assert.Null(SigningInboxService.ValidateP12Path(good, out var bytes));
        Assert.Equal(4, bytes);
    }

    private static string WriteFile(TempDir temp, string name, byte[] bytes)
    {
        var path = Path.Combine(temp.Path, name);
        File.WriteAllBytes(path, bytes);
        return path;
    }

    /// <summary>In-memory devpush emulator: ls/stat/put/get/mkdir/rm for the inbox.</summary>
    private sealed class FakeDevPushRunner : IProcessRunner
    {
        public Dictionary<string, byte[]> Files { get; } = new(StringComparer.Ordinal);
        public List<(string Command, string Path)> Calls { get; } = new();

        public Task<ProcessResult> RunAsync(ProcessRequest request, Action<string>? onStdOutLine = null, Action<string>? onStdErrLine = null, CancellationToken cancellationToken = default)
        {
            var args = request.Arguments.ToList();
            args.Remove("--json");
            var command = args[0];
            string? Value(string name)
            {
                var index = args.IndexOf(name);
                return index >= 0 && index + 1 < args.Count ? args[index + 1] : null;
            }
            var bundle = Value("--bundle-id") ?? string.Empty;
            var path = command is "put" or "get" ? Value("--remote") ?? string.Empty : Value("--path") ?? string.Empty;
            var local = Value("--local") ?? string.Empty;
            Calls.Add((command, path));
            string line;
            switch (command)
            {
                case "mkdir":
                    line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["path"] = path, ["created"] = true });
                    break;
                case "rm":
                    var removed = Files.Keys.Where(key => key == path || key.StartsWith(path + "/", StringComparison.Ordinal)).ToList();
                    foreach (var key in removed) Files.Remove(key);
                    line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["path"] = path, ["removed"] = removed.Count > 0 });
                    break;
                case "put":
                    if (!File.Exists(local))
                    {
                        line = Error(command, "path_not_found", "local file missing");
                        break;
                    }
                    var bytes = File.ReadAllBytes(local);
                    Files[path] = bytes;
                    line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["remotePath"] = path, ["bytes"] = bytes.LongLength, ["sha256"] = new string('0', 64) });
                    break;
                case "get":
                    if (!Files.TryGetValue(path, out var data))
                    {
                        line = Error(command, "path_not_found", "missing remote file");
                        break;
                    }
                    Directory.CreateDirectory(Path.GetDirectoryName(local)!);
                    File.WriteAllBytes(local, data);
                    line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["localPath"] = local, ["bytes"] = data.LongLength });
                    break;
                case "stat":
                    if (Files.TryGetValue(path, out var statData))
                    {
                        line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["path"] = path, ["isDir"] = false, ["size"] = statData.LongLength, ["mtime"] = 0 });
                    }
                    else
                    {
                        line = Error(command, "path_not_found", "missing remote path");
                    }
                    break;
                case "ls":
                    var prefix = path.TrimEnd('/') + "/";
                    var children = new List<Dictionary<string, object?>>();
                    var seen = new HashSet<string>(StringComparer.Ordinal);
                    foreach (var key in Files.Keys.Where(key => key.StartsWith(prefix, StringComparison.Ordinal)))
                    {
                        var rest = key[prefix.Length..];
                        var slash = rest.IndexOf('/');
                        var name = slash >= 0 ? rest[..slash] : rest;
                        if (!seen.Add(name)) continue;
                        var isDir = slash >= 0;
                        children.Add(new Dictionary<string, object?> { ["name"] = name, ["isDir"] = isDir, ["size"] = isDir ? 0 : Files[key].LongLength, ["mtime"] = 0 });
                    }
                    line = Done(command, new Dictionary<string, object?> { ["bundleId"] = bundle, ["path"] = path, ["count"] = children.Count, ["entries"] = children });
                    break;
                default:
                    line = Error(command, "devpush_usage", "unsupported in fake: " + command);
                    break;
            }
            onStdOutLine?.Invoke(line);
            return Task.FromResult(new ProcessResult(0, line, string.Empty, false, true));
        }

        private static string Done(string command, Dictionary<string, object?> body)
        {
            body["schema"] = "devpush/1";
            body["type"] = "done";
            body["command"] = command;
            return JsonSerializer.Serialize(body);
        }

        private static string Error(string command, string code, string message)
        {
            return JsonSerializer.Serialize(new Dictionary<string, object?>
            {
                ["schema"] = "devpush/1",
                ["type"] = "error",
                ["command"] = command,
                ["error"] = new Dictionary<string, object?> { ["code"] = code, ["message"] = message, ["exitCode"] = 5 },
            });
        }
    }
}
