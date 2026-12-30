using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.Device;
using ThreeDsTwoApple.Launcher.Core.Deploy;
using ThreeDsTwoApple.Launcher.Core.Tools;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// 0.7.0 v2 F4b (DeviceDraftService): Export Here receipt/manifest validation,
/// pull + hash/sidecar checks, target-app identity gate (production vs WDA never
/// mixed), TrySelfSign + builds sign-draft wiring, unique Import Here push and
/// cleanup only after a matching signed pack was imported.
/// </summary>
public sealed class DeviceDraftServiceTests
{
    private const string TitleId = "0004000000ABCDEF";
    private const string TeamId = "Y9G6H5HXCS";
    private const string ProductionBundle = "com.kratos.3ds2apple.Y9G6H5HXCS";
    private const string WdaBundle = "com.kratos.wda.xctrunner";

    private static string Sha(byte[] data) => Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant();

    [Fact]
    public void ReceiptValidationAcceptsCanonicalAndRejectsTamperedFields()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var receipt = DeviceDraftService.ParseReceipt(fixture.ReceiptJson, out var error);
        Assert.Null(error);
        Assert.NotNull(receipt);
        Assert.Equal(TitleId, receipt!.TitleId);
        Assert.Equal(ProductionBundle, receipt.TargetApp.BundleId);
        Assert.Equal(TeamId, receipt.TargetApp.TeamId);
        Assert.Equal(fixture.DraftId, receipt.DraftId);
        Assert.Equal("GamePack-" + DeviceDraftServiceTests.TitleId + ".dylib", receipt.UnsignedFile);

        var badFormat = fixture.ReceiptJson.Replace("3ds2apple-export-receipt", "other");
        Assert.Null(DeviceDraftService.ParseReceipt(badFormat, out var badError));
        Assert.StartsWith("f4b-not-eligible", badError);
        var notReady = fixture.ReceiptJson.Replace("\"status\": \"ready\"", "\"status\": \"preparing\"");
        Assert.Null(DeviceDraftService.ParseReceipt(notReady, out _));
        var wrongUnsignedFile = fixture.ReceiptJson.Replace("GamePack-" + DeviceDraftServiceTests.TitleId + ".dylib", "GamePack-" + DeviceDraftServiceTests.TitleId + ".draft.dylib");
        Assert.Null(DeviceDraftService.ParseReceipt(wrongUnsignedFile, out _));
        var draftIdMismatch = fixture.ReceiptJson.Replace("\"draftId\": \"" + fixture.DraftId + "\"", "\"draftId\": \"" + new string('f', 64) + "\"");
        Assert.Null(DeviceDraftService.ParseReceipt(draftIdMismatch, out _));
        var badTeam = fixture.ReceiptJson.Replace(TeamId, "lowercase1");
        Assert.Null(DeviceDraftService.ParseReceipt(badTeam, out _));
        Assert.Null(DeviceDraftService.ParseReceipt("not json", out _));
    }

    [Fact]
    public void ManifestValidationRejectsWrongStateOriginPackAndSignature()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        Assert.Null(DeviceDraftService.ValidateDraftManifest(fixture.ManifestJson, fixture.ParsedReceipt));

        Assert.StartsWith("f4b-not-eligible", DeviceDraftService.ValidateDraftManifest(fixture.ManifestJson.Replace("\"state\": \"draft\"", "\"state\": \"signed\""), fixture.ParsedReceipt));
        Assert.StartsWith("invalid-provenance", DeviceDraftService.ValidateDraftManifest(fixture.ManifestJson.Replace("\"origin\": \"device\"", "\"origin\": \"pc\""), fixture.ParsedReceipt));
        var withSignature = fixture.ManifestJson.Replace("\"pack\": {", "\"signature\": {\"signer\": \"pc\"},\n  \"pack\": {");
        Assert.StartsWith("draft-invalid", DeviceDraftService.ValidateDraftManifest(withSignature, fixture.ParsedReceipt));
        var wrongPack = fixture.ManifestJson.Replace(fixture.UnsignedSha, new string('a', 64));
        Assert.StartsWith("f4b-not-eligible", DeviceDraftService.ValidateDraftManifest(wrongPack, fixture.ParsedReceipt));
        var wrongDraftId = fixture.ManifestJson.Replace("\"draftId\": \"" + fixture.DraftId + "\"", "\"draftId\": \"" + new string('b', 64) + "\"");
        Assert.StartsWith("f4b-not-eligible", DeviceDraftService.ValidateDraftManifest(wrongDraftId, fixture.ParsedReceipt));
        var wrongPlatform = fixture.ManifestJson.Replace("\"platform\": \"ios-device\"", "\"platform\": \"linux\"");
        Assert.StartsWith("draft-invalid", DeviceDraftService.ValidateDraftManifest(wrongPlatform, fixture.ParsedReceipt));
        var missingJob = fixture.ManifestJson.Replace("\"jobId\": \"a1b2c3d4e5f60718\",", string.Empty);
        Assert.StartsWith("invalid-provenance", DeviceDraftService.ValidateDraftManifest(missingJob, fixture.ParsedReceipt));
    }

    [Fact]
    public async Task PullValidatesDraftHashesAndSidecarCopy()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var runner = new FakeDevPushRunner();
        fixture.PublishTo(runner.Files);
        var service = new DeviceDraftService(new DevPushClient(runner, "devpush"), new FakePackRunner(), "3ds2apple-pack");
        var pulled = await service.PullAsync(ProductionBundle, TitleId, temp.Path);
        Assert.Equal(fixture.DraftId, pulled.Receipt.DraftId);
        Assert.Equal(fixture.PackBytes, pulled.DraftPack);
        Assert.Equal(fixture.DraftId, pulled.DraftPackSha256);
        Assert.True(File.Exists(pulled.DraftPath));
        Assert.True(File.Exists(pulled.ManifestPath));
        Assert.True(File.Exists(pulled.ReceiptPath));

        // Tampered draft bytes: hash mismatch is refused before anything is signed.
        var badDraft = fixture.DraftZipBytes.ToArray();
        badDraft[^1] ^= 0xFF;
        runner.Files["Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/draft.32a"] = badDraft;
        var error = await Assert.ThrowsAsync<InvalidOperationException>(() => service.PullAsync(ProductionBundle, TitleId, temp.Path));
        Assert.StartsWith("f4b-not-eligible", error.Message);

        // Sidecar manifest that differs from the copy inside draft.32a is refused.
        runner.Files["Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/draft.32a"] = fixture.DraftZipBytes;
        runner.Files["Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/manifest.json"] = Encoding.UTF8.GetBytes(fixture.ManifestJson + " ");
        var sidecarError = await Assert.ThrowsAsync<InvalidOperationException>(() => service.PullAsync(ProductionBundle, TitleId, temp.Path));
        Assert.StartsWith("draft-invalid", sidecarError.Message);
    }

    [Fact]
    public async Task SignDraftGatesTargetIdentityAndWiresSelfSignAndPackCli()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var runner = new FakeDevPushRunner();
        fixture.PublishTo(runner.Files);
        var packRunner = new FakePackRunner();
        var logs = new List<string>();
        var signedDylib = new byte[] { 0xCF, 0xFA, 0xED, 0xFE, 1, 2, 3, 4 };
        var selfSignCalls = new List<(string Bundle, string Team)>();
        var service = new DeviceDraftService(
            new DevPushClient(runner, "devpush"),
            packRunner,
            "/fake/3ds2apple-pack",
            logs.Add,
            (input, bundle, team, leaf, keyPem, time) =>
            {
                selfSignCalls.Add((bundle, team));
                Assert.Equal(fixture.PackBytes, input);
                Assert.Equal(fixture.LeafDer, leaf);
                Assert.Contains("PRIVATE KEY", keyPem);
                return (signedDylib, null);
            });
        var pulled = await service.PullAsync(ProductionBundle, TitleId, temp.Path);
        var identity = fixture.Identity(ProductionBundle, TeamId);

        // Cross-context identity (e.g. WDA identity for a production draft) is refused before signing.
        var wrongContext = fixture.Identity(WdaBundle, TeamId);
        var gateError = await Assert.ThrowsAsync<InvalidOperationException>(() => service.SignDraftAsync(pulled, wrongContext, Path.Combine(temp.Path, "out.32a")));
        Assert.StartsWith("f4b-not-eligible", gateError.Message);
        Assert.Empty(selfSignCalls);

        var output = Path.Combine(temp.Path, "signed-v4.32a");
        var outcome = await service.SignDraftAsync(pulled, identity, output, DateTimeOffset.Parse("2026-12-30T03:20:00Z"));
        Assert.Single(selfSignCalls);
        Assert.Equal(ProductionBundle, selfSignCalls[0].Bundle);
        Assert.Equal(TeamId, selfSignCalls[0].Team);
        Assert.True(outcome.Signed);
        Assert.Equal(TitleId, outcome.TitleId);
        Assert.Equal(fixture.DraftId, outcome.DraftId);
        Assert.True(File.Exists(output));
        Assert.Equal(outcome.Sha256, Sha(File.ReadAllBytes(output)));
        var args = packRunner.LastArguments!.ToList();
        Assert.Equal("builds", args[0]);
        Assert.Equal("sign-draft", args[1]);
        Assert.Contains("--signed-pack", args);
        Assert.Contains("--signature-team", args);
        Assert.Equal(TeamId, args[args.IndexOf("--signature-team") + 1]);
        Assert.Equal(fixture.LeafSha, args[args.IndexOf("--signature-cert-sha256") + 1]);
        Assert.Equal(ProductionBundle, args[args.IndexOf("--signature-identifier") + 1]);
        Assert.Equal(output, args[args.IndexOf("--output") + 1]);
        Assert.DoesNotContain("--password", args);
        // Logs never contain the key material.
        Assert.DoesNotContain("PRIVATE KEY", string.Join("\n", logs));
    }

    [Fact]
    public async Task PushUsesUniqueNameAndConfirmCleansOnlyMatchingImport()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var runner = new FakeDevPushRunner();
        fixture.PublishTo(runner.Files);
        runner.Files["Documents/Import Here/signed-v4.32a"] = new byte[] { 1 };
        var packRunner = new FakePackRunner();
        var service = new DeviceDraftService(new DevPushClient(runner, "devpush"), packRunner, "3ds2apple-pack", null, (input, bundle, team, leaf, keyPem, time) => (new byte[] { 0xCF, 0xFA, 0xED, 0xFE, 9, 9, 9 }, null));
        var pulled = await service.PullAsync(ProductionBundle, TitleId, temp.Path);
        var identity = fixture.Identity(ProductionBundle, TeamId);
        var output = Path.Combine(temp.Path, "signed-v4.32a");
        var outcome = await service.SignDraftAsync(pulled, identity, output);
        var remote = await service.PushSignedAsync(ProductionBundle, outcome.SignedPath);
        Assert.Equal("Documents/Import Here/signed-v4-2.32a", remote);
        Assert.True(runner.Files.ContainsKey(remote));

        // Not imported yet: confirm is false and Export Here is kept.
        Assert.False(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));
        Assert.True(runner.Files.ContainsKey("Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/receipt.json"));

        // A pack for a different draft must not be treated as our import.
        runner.Files["Documents/GamePacks/" + DeviceDraftServiceTests.TitleId + "/pack.json"] = Encoding.UTF8.GetBytes("{\"schemaVersion\":1,\"signature\":{\"unsignedSha256\":\"" + new string('c', 64) + "\"}}");
        Assert.False(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));
        Assert.True(runner.Files.ContainsKey("Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/receipt.json"));

        // Matching unsignedSha256: confirm true and Export Here slot is cleaned.
        runner.Files["Documents/GamePacks/" + DeviceDraftServiceTests.TitleId + "/pack.json"] = Encoding.UTF8.GetBytes("{\"schemaVersion\":1,\"signature\":{\"unsignedSha256\":\"" + fixture.DraftId + "\",\"signer\":\"pc\"}}");
        Assert.True(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));
        Assert.DoesNotContain(runner.Files.Keys, key => key.StartsWith("Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/", StringComparison.Ordinal));
    }

    [Fact]
    public async Task ConfirmTreatsAutoCleanedExportHereAsConfirmed()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var runner = new FakeDevPushRunner();
        fixture.PublishTo(runner.Files);
        var logs = new List<string>();
        var service = new DeviceDraftService(
            new DevPushClient(runner, "devpush"), new FakePackRunner(), "3ds2apple-pack", logs.Add,
            (input, bundle, team, leaf, keyPem, time) => (new byte[] { 0xCF, 0xFA, 0xED, 0xFE }, null));
        var pulled = await service.PullAsync(ProductionBundle, TitleId, temp.Path);
        var exportPrefix = "Documents/Export Here/" + TitleId + "/";
        var packPath = "Documents/GamePacks/" + TitleId + "/pack.json";

        // A pack for a different draft must not confirm, even when Export Here is already gone.
        runner.Files[packPath] = Encoding.UTF8.GetBytes("{\"schemaVersion\":1,\"signature\":{\"unsignedSha256\":\"" + new string('c', 64) + "\"}}");
        foreach (var key in runner.Files.Keys.Where(key => key.StartsWith(exportPrefix, StringComparison.Ordinal)).ToList())
        {
            runner.Files.Remove(key);
        }
        Assert.False(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));

        // The matching pack.json plus a missing Export Here receipt means the 0.7.0 app
        // auto-cleaned the slot after a successful import: confirm true (previously the
        // outer path_not_found catch returned false and the CLI waited out its timeout).
        runner.Files[packPath] = Encoding.UTF8.GetBytes("{\"schemaVersion\":1,\"signature\":{\"unsignedSha256\":\"" + fixture.DraftId + "\",\"signer\":\"pc\"}}");
        Assert.True(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));
        Assert.Contains(logs, line => line.Contains("already cleaned", StringComparison.Ordinal));
    }

    [Fact]
    public async Task ConfirmPreservesANewerDraftInTheExportHereSlot()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        var runner = new FakeDevPushRunner();
        fixture.PublishTo(runner.Files);
        var logs = new List<string>();
        var service = new DeviceDraftService(
            new DevPushClient(runner, "devpush"), new FakePackRunner(), "3ds2apple-pack", logs.Add,
            (input, bundle, team, leaf, keyPem, time) => (new byte[] { 0xCF, 0xFA, 0xED, 0xFE }, null));
        var pulled = await service.PullAsync(ProductionBundle, TitleId, temp.Path);
        runner.Files["Documents/GamePacks/" + TitleId + "/pack.json"] = Encoding.UTF8.GetBytes("{\"schemaVersion\":1,\"signature\":{\"unsignedSha256\":\"" + fixture.DraftId + "\",\"signer\":\"pc\"}}");
        var newerReceipt = "{\"format\":\"3ds2apple-export-receipt\",\"schemaVersion\":1,\"status\":\"ready\",\"titleID\":\"" + TitleId
            + "\",\"draftId\":\"" + new string('d', 64) + "\",\"unsigned\":{\"file\":\"x\",\"bytes\":1,\"sha256\":\"" + new string('d', 64) + "\"},\"targetApp\":{\"teamId\":\"" + TeamId + "\",\"bundleId\":\"" + ProductionBundle + "\"}}";
        var receiptPath = "Documents/Export Here/" + TitleId + "/receipt.json";
        runner.Files[receiptPath] = Encoding.UTF8.GetBytes(newerReceipt);

        Assert.True(await service.ConfirmAndCleanupAsync(ProductionBundle, pulled));
        Assert.True(runner.Files.ContainsKey(receiptPath));
        Assert.Equal(newerReceipt, Encoding.UTF8.GetString(runner.Files[receiptPath]));
        Assert.Contains(logs, line => line.Contains("newer draft", StringComparison.Ordinal));
    }

    [Fact]
    public void TargetIdentityMatchRequiresTeamAndBundle()
    {
        using var temp = new TempDir();
        var fixture = Fixture.Create(temp.Path, ProductionBundle);
        Assert.True(DeviceDraftService.IsTargetIdentityMatch(fixture.ParsedReceipt, fixture.Identity(ProductionBundle, TeamId)));
        Assert.False(DeviceDraftService.IsTargetIdentityMatch(fixture.ParsedReceipt, fixture.Identity(WdaBundle, TeamId)));
        Assert.False(DeviceDraftService.IsTargetIdentityMatch(fixture.ParsedReceipt, fixture.Identity(ProductionBundle, "OTHERTEAM1")));
    }

    private sealed class Fixture
    {
        public required string TitleId { get; init; }
        public required string BundleId { get; init; }
        public required byte[] PackBytes { get; init; }
        public required string DraftId { get; init; }
        public required string UnsignedSha { get; init; }
        public required string DraftZipSha { get; init; }
        public required byte[] DraftZipBytes { get; init; }
        public required string ReceiptJson { get; init; }
        public ExportReceipt ParsedReceipt => DeviceDraftService.ParseReceipt(ReceiptJson, out _)!;
        public required string ManifestJson { get; init; }
        public required byte[] LeafDer { get; init; }
        public required string LeafSha { get; init; }
        public required string KeyPemPath { get; init; }

        public static Fixture Create(string root, string bundleId)
        {
            var pack = new byte[64];
            for (var i = 0; i < pack.Length; i++) pack[i] = (byte)(0x30 + i);
            var packSha = Sha(pack);
            var jobId = "a1b2c3d4e5f60718";
            var manifest = "{\n  \"format\": \"3ds2apple-build\",\n  \"schemaVersion\": 4,\n  \"state\": \"draft\",\n  \"titleID\": \"" + DeviceDraftServiceTests.TitleId + "\",\n  \"displayName\": \"Example Game\",\n  \"productCode\": \"CTR-P-EXMP\",\n  \"aotVersion\": 1,\n  \"appVersion\": \"0.7.0\",\n  \"builtAt\": \"2026-12-30T03:00:00Z\",\n  \"platform\": \"ios-device\",\n  \"toolchain\": {\"clang\": \"\", \"llvm\": \"22.1.8\"},\n  \"buildOptions\": {\"optLevel\": \"O2\", \"lto\": false, \"fastMath\": false},\n  \"pack\": {\"file\": \"GamePack-" + DeviceDraftServiceTests.TitleId + ".dylib\", \"bytes\": " + pack.Length + ", \"sha256\": \"" + packSha + "\", \"format\": \"gamepack-macho\", \"abiVersion\": 1},\n  \"provenance\": {\"schemaVersion\": 1, \"origin\": \"device\", \"jobId\": \"" + jobId + "\", \"draftId\": \"" + packSha + "\", \"builtBy\": {\"name\": \"s2a-device-engine\", \"version\": \"0.7.0-v2\"}, \"build\": {\"optLevel\": \"O2\", \"lto\": false, \"fastMath\": false, \"threads\": 1, \"chunked\": false, \"resumed\": false, \"linkMode\": \"direct-objects\"}, \"sourceRom\": {\"titleID\": \"" + DeviceDraftServiceTests.TitleId + "\", \"bytes\": 16384, \"sha256\": \"" + new string('c', 64) + "\"}},\n  \"gameInfoSha256\": \"" + new string('d', 64) + "\",\n  \"rom\": {\"included\": false}\n}\n";
            var manifestBytes = Encoding.UTF8.GetBytes(manifest);
            var zipPath = Path.Combine(root, "fixture-draft-" + Guid.NewGuid().ToString("N") + ".32a");
            using (var archive = ZipFile.Open(zipPath, ZipArchiveMode.Create))
            {
                var m = archive.CreateEntry("manifest.json");
                using (var stream = m.Open()) stream.Write(manifestBytes);
                var p = archive.CreateEntry("GamePack-" + DeviceDraftServiceTests.TitleId + ".dylib");
                using (var stream = p.Open()) stream.Write(pack);
            }
            // deterministic zip bytes for hashing: copy to memory and re-write via ZipArchive (same archive instance not reusable after dispose)
            var zipBytes = File.ReadAllBytes(zipPath);
            var zipSha = Sha(zipBytes);
            var receipt = "{\"format\": \"3ds2apple-export-receipt\", \"schemaVersion\": 1, \"status\": \"ready\", \"titleID\": \"" + DeviceDraftServiceTests.TitleId + "\", \"draftId\": \"" + packSha + "\", \"unsigned\": {\"file\": \"GamePack-" + DeviceDraftServiceTests.TitleId + ".dylib\", \"bytes\": " + pack.Length + ", \"sha256\": \"" + packSha + "\"}, \"draftFile\": \"draft.32a\", \"draftBytes\": " + zipBytes.LongLength + ", \"draftSha256\": \"" + zipSha + "\", \"targetApp\": {\"teamId\": \"" + TeamId + "\", \"bundleId\": \"" + bundleId + "\"}, \"romIncluded\": false, \"exportedAt\": \"2026-12-30T03:00:05Z\"}";
            // Leaf "certificate" bytes are synthetic: TrySelfSign is faked in these unit tests.
            var leaf = Enumerable.Range(1, 32).Select(i => (byte)i).ToArray();
            var keyPath = Path.Combine(root, "fixture-key-" + Guid.NewGuid().ToString("N") + ".pem");
            File.WriteAllText(keyPath, "-----BEGIN PRIVATE KEY-----\nFAKEKEYMATERIAL\n-----END PRIVATE KEY-----\n");
            return new Fixture
            {
                TitleId = DeviceDraftServiceTests.TitleId,
                BundleId = bundleId,
                PackBytes = pack,
                DraftId = packSha,
                UnsignedSha = packSha,
                DraftZipSha = zipSha,
                DraftZipBytes = zipBytes,
                ReceiptJson = receipt,
                ManifestJson = manifest,
                LeafDer = leaf,
                LeafSha = Sha(leaf),
                KeyPemPath = keyPath,
            };
        }

        public PcFreeSigningIdentity Identity(string bundleId, string teamId) => new(
            teamId,
            LeafSha,
            null,
            false,
            "fixture.ipa",
            KeyPemPath,
            "fixture.mobileprovision",
            Path.GetDirectoryName(KeyPemPath)!,
            Array.Empty<string>(),
            bundleId,
            LeafDer);

        public void PublishTo(Dictionary<string, byte[]> files)
        {
            var prefix = "Documents/Export Here/" + DeviceDraftServiceTests.TitleId + "/";
            files[prefix + "draft.32a"] = DraftZipBytes;
            files[prefix + "manifest.json"] = Encoding.UTF8.GetBytes(ManifestJson);
            files[prefix + "receipt.json"] = Encoding.UTF8.GetBytes(ReceiptJson);
        }
    }

    private sealed class FakePackRunner : IProcessRunner
    {
        public IReadOnlyList<string>? LastArguments { get; private set; }

        public async Task<ProcessResult> RunAsync(ProcessRequest request, Action<string>? onStdOutLine = null, Action<string>? onStdErrLine = null, CancellationToken cancellationToken = default)
        {
            LastArguments = request.Arguments;
            var args = request.Arguments.ToList();
            var outputIndex = args.IndexOf("--output");
            var output = outputIndex >= 0 ? args[outputIndex + 1] : null;
            if (output is null)
            {
                return new ProcessResult(1, string.Empty, "missing --output", false, true);
            }
            var bytes = Encoding.UTF8.GetBytes("signed-v4-placeholder");
            await File.WriteAllBytesAsync(output, bytes, cancellationToken);
            var sha = Sha(bytes);
            var json = "{\"titleID\":\"" + DeviceDraftServiceTests.TitleId + "\",\"path\":\"" + output.Replace("\\", "\\\\") + "\",\"bytes\":" + bytes.Length + ",\"sha256\":\"" + sha + "\",\"schemaVersion\":4,\"signed\":true,\"signer\":\"pc\",\"draftId\":\"" + new string('a', 64) + "\"}";
            onStdOutLine?.Invoke(json);
            return new ProcessResult(0, json, string.Empty, false, true);
        }
    }

    private sealed class FakeDevPushRunner : IProcessRunner
    {
        public Dictionary<string, byte[]> Files { get; } = new(StringComparer.Ordinal);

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

        private static string Error(string command, string code, string message) =>
            JsonSerializer.Serialize(new Dictionary<string, object?>
            {
                ["schema"] = "devpush/1",
                ["type"] = "error",
                ["command"] = command,
                ["error"] = new Dictionary<string, object?> { ["code"] = code, ["message"] = message, ["exitCode"] = 5 },
            });
    }
}
