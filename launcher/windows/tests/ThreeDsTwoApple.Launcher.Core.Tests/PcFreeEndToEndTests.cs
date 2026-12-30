using System.IO.Compression;
using System.Security.Cryptography;
using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.LauncherState;
using ThreeDsTwoApple.Launcher.Core.Models;
using ThreeDsTwoApple.Launcher.Core.Tools;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// Host end-to-end PC-free export (env-gated: THREEDS2APPLE_PCFREE_E2E=1). Uses the
/// real stock plumesign (offline, test identity-0592 + profile), the real gpu
/// 3ds2apple-pack schema-v3 CLI and the real MHXX unsigned GamePack/GameInfo from
/// the host fixture; nothing here runs in CI or touches the network/device.
/// </summary>
public sealed class PcFreeEndToEndTests
{
    private const string TitleId = "0004000000197100";
    private const string TeamId = "Y9G6H5HXCS";
    private const string AppBundleId = "com.kratos.3ds2apple.Y9G6H5HXCS";
    private const string UnsignedSha = "12b9787f54a3277d59f84181c6543d8a5c5ed4d65e5c7023eb24efc2ea7fae62";
    private const string CertSha = "90d9feb66bd3017a97fef28469bf23e62c636856f21803375d18c9aa83adc634";

    [Fact]
    public async Task LauncherExportsSignsVerifiesAndImportsThePcFreePackage()
    {
        if (Environment.GetEnvironmentVariable("THREEDS2APPLE_PCFREE_E2E") != "1")
        {
            return;
        }
        var root = Require("THREEDS2APPLE_PCFREE_E2E_ROOT");
        var unsignedPack = Require("THREEDS2APPLE_PCFREE_E2E_UNSIGNED");
        var gameInfo = Require("THREEDS2APPLE_PCFREE_E2E_GAMEINFO");
        var profilePath = Require("THREEDS2APPLE_PCFREE_E2E_PROFILE");
        var packBin = Require("THREEDS2APPLE_PCFREE_E2E_PACK_BIN");
        var plumesign = Require("THREEDS2APPLE_PCFREE_E2E_PLUMESIGN");
        var outDir = Require("THREEDS2APPLE_PCFREE_E2E_OUT");
        var workspaceRoot = Path.Combine(root, "workspace");
        if (Directory.Exists(workspaceRoot))
        {
            Directory.Delete(workspaceRoot, recursive: true);
        }
        var workspace = LauncherWorkspace.Open(workspaceRoot);
        var signedDirectory = Path.Combine(workspace.WorkDirectory, "signed");
        Directory.CreateDirectory(signedDirectory);
        using (var archive = ZipFile.Open(Path.Combine(signedDirectory, "app-e2e.ipa"), ZipArchiveMode.Create))
        {
            var entry = archive.CreateEntry("Payload/3ds2apple.app/embedded.mobileprovision");
            using var stream = entry.Open();
            stream.Write(File.ReadAllBytes(profilePath));
        }
        var packageDirectory = Path.Combine(workspace.OutRoot, "packages", TitleId);
        Directory.CreateDirectory(packageDirectory);
        var unsignedPackCopy = Path.Combine(packageDirectory, "GamePack.dylib");
        File.Copy(unsignedPack, unsignedPackCopy, overwrite: true);
        File.Copy(gameInfo, Path.Combine(packageDirectory, "GameInfo.json"), overwrite: true);
        workspace.State.Games.Add(new LibraryEntry
        {
            TitleID = TitleId,
            DisplayName = "MONSTER HUNTER XX",
            PackPath = unsignedPackCopy,
        });
        workspace.SaveState();

        var logs = new List<string>();
        var runner = new ProcessRunner();
        var packCli = new PackCli(runner, packBin, workspace.OutRoot);
        var signer = new PcFreePackSigner(runner, plumesign);
        var service = new BuildPackageService(workspace, packCli, signer);

        var outcome = await service.ExportPcFreeAsync(
            new[] { TitleId }, compatibility: null, outputDirectory: outDir, includePayload: false, log: line => logs.Add(line));

        Assert.True(outcome.Ok, outcome.Error + " | " + string.Join("; ", outcome.Errors) + "\n" + string.Join("\n", logs.TakeLast(8)));
        var package = Assert.Single(outcome.Packages);
        Assert.True(package.PcFreeSigned);
        Assert.Equal((int?)4, package.SchemaVersion);
        Assert.Equal(TeamId, package.TeamId);
        Assert.Equal(CertSha, package.CertificateSha256);
        Assert.False(package.RomIncluded);
        Assert.True(File.Exists(package.Path), "exported .32a missing: " + package.Path);

        using (var zip = ZipFile.OpenRead(package.Path))
        {
            var names = zip.Entries.Select(entry => entry.FullName).ToList();
            Assert.Equal("manifest.json", names[0]);
            Assert.Contains("GamePack-" + TitleId + ".dylib", names);
            Assert.Contains("GameInfo.json", names);
            Assert.DoesNotContain(names, name => name.StartsWith("GameRom", StringComparison.Ordinal) || name == "update.cia");
            using var manifestStream = zip.Entries[0].Open();
            using var document = JsonDocument.Parse(manifestStream);
            var rootElement = document.RootElement;
            Assert.Equal(4, rootElement.GetProperty("schemaVersion").GetInt32());
            Assert.Equal("signed", rootElement.GetProperty("state").GetString());
            Assert.Equal(TitleId, rootElement.GetProperty("titleID").GetString());
            // Unified v4 PC-free provenance: origin=pc, launcher builtBy, no device/job fields.
            var provenance = rootElement.GetProperty("provenance");
            Assert.Equal(1, provenance.GetProperty("schemaVersion").GetInt32());
            Assert.Equal("pc", provenance.GetProperty("origin").GetString());
            Assert.Equal("3ds2apple-launcher", provenance.GetProperty("builtBy").GetProperty("name").GetString());
            Assert.False(string.IsNullOrWhiteSpace(provenance.GetProperty("builtBy").GetProperty("version").GetString()));
            Assert.Equal("pc", provenance.GetProperty("gameInfoSource").GetString());
            var toolchain = provenance.GetProperty("toolchain");
            Assert.Equal("ld64.lld", toolchain.GetProperty("linker").GetString());
            Assert.Equal(1, toolchain.GetProperty("abiVersion").GetInt32());
            var build = provenance.GetProperty("build");
            Assert.Equal("O2", build.GetProperty("optLevel").GetString());
            Assert.False(build.GetProperty("lto").GetBoolean());
            Assert.False(build.GetProperty("fastMath").GetBoolean());
            Assert.Equal(1, build.GetProperty("threads").GetInt32());
            Assert.False(build.GetProperty("chunked").GetBoolean());
            Assert.False(build.GetProperty("resumed").GetBoolean());
            Assert.Equal("archive", build.GetProperty("linkMode").GetString());
            foreach (var forbidden in new[] { "jobId", "draftId", "sourceRom", "deviceClass" })
            {
                Assert.False(provenance.TryGetProperty(forbidden, out _), "PC-free provenance must not carry " + forbidden);
            }
            var sourceLauncher = rootElement.GetProperty("sourceLauncher");
            Assert.False(string.IsNullOrWhiteSpace(sourceLauncher.GetProperty("os").GetString()));
            Assert.False(string.IsNullOrWhiteSpace(sourceLauncher.GetProperty("version").GetString()));
            Assert.False(rootElement.GetProperty("rom").GetProperty("included").GetBoolean());
            var signature = rootElement.GetProperty("signature");
            Assert.Equal("pc", signature.GetProperty("signer").GetString());
            Assert.True(DateTimeOffset.TryParse(signature.GetProperty("signedAt").GetString(), out _), "signedAt must be an ISO-8601 UTC timestamp");
            Assert.Equal("apple-codesign-cms", signature.GetProperty("format").GetString());
            Assert.Equal("apple-development", signature.GetProperty("kind").GetString());
            Assert.Equal(TeamId, signature.GetProperty("teamId").GetString());
            Assert.Equal(CertSha, signature.GetProperty("certificateSha256").GetString());
            Assert.Equal(523181032L, signature.GetProperty("unsignedBytes").GetInt64());
            Assert.Equal(UnsignedSha, signature.GetProperty("unsignedSha256").GetString());
            var pack = rootElement.GetProperty("pack");
            Assert.Equal("GamePack-" + TitleId + ".dylib", pack.GetProperty("file").GetString());
            Assert.Equal(package.PackBytes, pack.GetProperty("bytes").GetInt64());
            Assert.Equal(package.PackSha256, pack.GetProperty("sha256").GetString());
            Assert.NotEqual(UnsignedSha, package.PackSha256);
            // S2Arm selfsign shape: unsigned 523,181,032 + DER signature reservation (~1.03 MB).
            Assert.InRange(package.PackBytes, 524_000_000L, 525_000_000L);
            var packEntry = zip.GetEntry("GamePack-" + TitleId + ".dylib")!;
            using var packMemory = new MemoryStream();
            using (var packStream = packEntry.Open())
            {
                packStream.CopyTo(packMemory);
            }
            var signedPackBytes = packMemory.ToArray();
            Assert.Equal(package.PackBytes, signedPackBytes.LongLength);
            Assert.Equal(package.PackSha256, Convert.ToHexString(SHA256.HashData(signedPackBytes)).ToLowerInvariant());
            Assert.True(MachOInspector.TryParse(signedPackBytes, out var image, out var machoError), machoError);
            Assert.NotNull(image);
            Assert.True(MachOInspector.TryExtractCodeSignatureCertificates(signedPackBytes, image!, out var certs, out var certError), certError);
            Assert.Equal(3, certs.Count);
            Assert.Contains(certs, cert => Convert.ToHexString(SHA256.HashData(cert)).ToLowerInvariant() == CertSha);
            // iOS 16 amfid requires a bare dylib with DER entitlements (slot -7), the
            // target app's bundle id as the CodeDirectory identifier, XML+DER
            // entitlements carrying only application-identifier + team-identifier,
            // 16 KiB pages and no bundle-file or extra app entitlement slots.
            Assert.True(MachOInspector.TryParseCodeDirectory(signedPackBytes, image!, out var codeDirectory, out var cdError), cdError);
            Assert.NotNull(codeDirectory);
            Assert.Equal(AppBundleId, codeDirectory!.Identifier);
            Assert.Equal(TeamId, codeDirectory.TeamId);
            Assert.Equal(14, codeDirectory.PageSizeShift);
            Assert.Equal(7, codeDirectory.SpecialSlotCount);
            Assert.True(codeDirectory.InfoSlotZero, "Info.plist special slot (-1) must be zero");
            Assert.True(codeDirectory.ResourcesSlotZero, "CodeResources special slot (-3) must be zero");
            Assert.True(codeDirectory.ApplicationSlotZero, "application special slot (-4) must be zero");
            Assert.True(codeDirectory.ReservedSlotZero, "reserved special slot (-6) must be zero");
            Assert.False(codeDirectory.RequirementsSlotZero, "requirements special slot (-2) must be populated");
            Assert.False(codeDirectory.EntitlementsSlotZero, "XML entitlements special slot (-5) must be populated");
            Assert.False(codeDirectory.DerEntitlementsSlotZero, "DER entitlements special slot (-7) must be populated");
            Assert.True(codeDirectory.HasDerEntitlementsBlob);
            var entitlements = PcFreeSelfSigner.BuildEntitlements(TeamId + "." + AppBundleId, TeamId);
            Assert.Equal(Convert.ToHexString(SHA256.HashData(entitlements.XmlBlob)), Convert.ToHexString(codeDirectory.EntitlementsSlotHash));
            Assert.Equal(Convert.ToHexString(SHA256.HashData(entitlements.DerBlob)), Convert.ToHexString(codeDirectory.DerEntitlementsSlotHash));
            var entitlementsXml = System.Text.Encoding.UTF8.GetString(entitlements.XmlBlob);
            Assert.Contains("application-identifier", entitlementsXml, StringComparison.Ordinal);
            Assert.Contains(TeamId + "." + AppBundleId, entitlementsXml, StringComparison.Ordinal);
            Assert.DoesNotContain("get-task-allow", entitlementsXml, StringComparison.Ordinal);
            Assert.DoesNotContain("application-groups", entitlementsXml, StringComparison.Ordinal);
        }

        // Launcher-side import of the new v4 package (unified importer; the pack CLI
        // stores the signed pack + normalized GameInfo in packages/).
        var import = await packCli.ImportBuildAsync(package.Path, replace: true);
        Assert.True(import.Ok, import.Error + " | " + string.Join("; ", import.Warnings));
        var imported = import.Package!;
        Assert.Equal(TitleId, imported.TitleID);
        Assert.Equal(package.PackBytes, imported.PackBytes);
        Assert.Equal(package.PackSha256, imported.PackSha256);
        var storedPack = Path.Combine(imported.PackageDir, "GamePack.dylib");
        Assert.True(File.Exists(storedPack), "imported signed GamePack missing: " + storedPack);
        Assert.Equal(package.PackSha256, Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(storedPack))).ToLowerInvariant());
        var storedInfo = JsonDocument.Parse(File.ReadAllText(Path.Combine(imported.PackageDir, "GameInfo.json")));
        Assert.Equal(package.PackSha256, storedInfo.RootElement.GetProperty("pack").GetProperty("sha256").GetString());
        Assert.Equal(package.PackBytes, storedInfo.RootElement.GetProperty("pack").GetProperty("bytes").GetInt64());
        Assert.Equal("macho", storedInfo.RootElement.GetProperty("pack").GetProperty("format").GetString());

        // Optional evidence dump (gpu/QA): ExportPcFreeAsync log lines + artifact hashes.
        var evidenceLog = Environment.GetEnvironmentVariable("THREEDS2APPLE_PCFREE_E2E_LOG");
        if (!string.IsNullOrWhiteSpace(evidenceLog))
        {
            var exportedHash = Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(package.Path))).ToLowerInvariant();
            var evidence = new List<string>
            {
                "# PcFreeExport v4 launcher host E2E (real 0592 identity/profile + real plumesign + MHXX unsigned pack)",
                "titleId=" + TitleId + " team=" + TeamId + " schemaVersion=" + package.SchemaVersion + " packOnly=true",
                "unsigned=" + unsignedPack + " bytes=" + new FileInfo(unsignedPack).Length + " sha256=" + UnsignedSha,
                "signedPack=GamePack-" + TitleId + ".dylib bytes=" + package.PackBytes + " sha256=" + package.PackSha256,
                "package=" + package.Path + " bytes=" + new FileInfo(package.Path).Length + " sha256=" + exportedHash,
                "--- ExportPcFreeAsync log ---",
            };
            evidence.AddRange(logs);
            File.WriteAllLines(evidenceLog, evidence);
        }
    }


    private static string Require(string name) =>
        Environment.GetEnvironmentVariable(name) is { Length: > 0 } value
            ? value
            : throw new InvalidOperationException("missing env " + name);

    private const string TinyTitleId = "0004000000ABCDEF";
    private const string TinyUnsignedSha = "41d60941e3b6db074e86b3175bdc7f7cd2b8debe894c4d0ccfc17793e10fa731";

    /// <summary>
    /// Tiny synthetic PC-free v4 export (env-gated: THREEDS2APPLE_PCFREE_E2E_TINY=1):
    /// 49,872-byte unsigned GamePack fixture through the real launcher export path
    /// (real 0592 identity + real plumesign + real pack CLI). Produces a small
    /// pack-only .32a for device loader/dlopen/register-hint checks without the
    /// 524 MB retail-size pack.
    /// </summary>
    [Fact]
    public async Task LauncherExportsTinyPcFreeV4Package()
    {
        if (Environment.GetEnvironmentVariable("THREEDS2APPLE_PCFREE_E2E_TINY") != "1")
        {
            return;
        }
        var root = Path.Combine(Require("THREEDS2APPLE_PCFREE_E2E_ROOT"), "tiny");
        var unsignedPack = Require("THREEDS2APPLE_PCFREE_TINY_UNSIGNED");
        var gameInfo = Require("THREEDS2APPLE_PCFREE_TINY_GAMEINFO");
        var profilePath = Require("THREEDS2APPLE_PCFREE_E2E_PROFILE");
        var packBin = Require("THREEDS2APPLE_PCFREE_E2E_PACK_BIN");
        var plumesign = Require("THREEDS2APPLE_PCFREE_E2E_PLUMESIGN");
        var outDir = Path.Combine(Require("THREEDS2APPLE_PCFREE_E2E_OUT"), "tiny");
        var workspaceRoot = Path.Combine(root, "workspace");
        if (Directory.Exists(workspaceRoot))
        {
            Directory.Delete(workspaceRoot, recursive: true);
        }
        var workspace = LauncherWorkspace.Open(workspaceRoot);
        var signedDirectory = Path.Combine(workspace.WorkDirectory, "signed");
        Directory.CreateDirectory(signedDirectory);
        using (var archive = ZipFile.Open(Path.Combine(signedDirectory, "app-tiny-e2e.ipa"), ZipArchiveMode.Create))
        {
            var entry = archive.CreateEntry("Payload/3ds2apple.app/embedded.mobileprovision");
            using var stream = entry.Open();
            stream.Write(File.ReadAllBytes(profilePath));
        }
        var packageDirectory = Path.Combine(workspace.OutRoot, "packages", TinyTitleId);
        Directory.CreateDirectory(packageDirectory);
        var unsignedPackCopy = Path.Combine(packageDirectory, "GamePack.dylib");
        File.Copy(unsignedPack, unsignedPackCopy, overwrite: true);
        File.Copy(gameInfo, Path.Combine(packageDirectory, "GameInfo.json"), overwrite: true);
        workspace.State.Games.Add(new LibraryEntry
        {
            TitleID = TinyTitleId,
            DisplayName = "QA F4a/F4b Fixture",
            PackPath = unsignedPackCopy,
        });
        workspace.SaveState();

        var logs = new List<string>();
        var runner = new ProcessRunner();
        var packCli = new PackCli(runner, packBin, workspace.OutRoot);
        var signer = new PcFreePackSigner(runner, plumesign);
        var service = new BuildPackageService(workspace, packCli, signer);

        var outcome = await service.ExportPcFreeAsync(
            new[] { TinyTitleId }, compatibility: null, outputDirectory: outDir, includePayload: false, log: line => logs.Add(line));

        Assert.True(outcome.Ok, outcome.Error + " | " + string.Join("; ", outcome.Errors) + "\n" + string.Join("\n", logs.TakeLast(8)));
        var package = Assert.Single(outcome.Packages);
        Assert.True(package.PcFreeSigned);
        Assert.Equal((int?)4, package.SchemaVersion);
        Assert.Equal(TeamId, package.TeamId);
        Assert.Equal(CertSha, package.CertificateSha256);
        Assert.False(package.RomIncluded);
        Assert.True(File.Exists(package.Path), "exported tiny .32a missing: " + package.Path);

        using (var zip = ZipFile.OpenRead(package.Path))
        {
            var names = zip.Entries.Select(entry => entry.FullName).ToList();
            Assert.Equal("manifest.json", names[0]);
            Assert.Contains("GamePack-" + TinyTitleId + ".dylib", names);
            Assert.Contains("GameInfo.json", names);
            Assert.DoesNotContain(names, name => name.StartsWith("GameRom", StringComparison.Ordinal));
            using var manifestStream = zip.Entries[0].Open();
            using var document = JsonDocument.Parse(manifestStream);
            var rootElement = document.RootElement;
            Assert.Equal(4, rootElement.GetProperty("schemaVersion").GetInt32());
            Assert.Equal("signed", rootElement.GetProperty("state").GetString());
            Assert.Equal(TinyTitleId, rootElement.GetProperty("titleID").GetString());
            var provenance = rootElement.GetProperty("provenance");
            Assert.Equal("pc", provenance.GetProperty("origin").GetString());
            Assert.Equal("3ds2apple-launcher", provenance.GetProperty("builtBy").GetProperty("name").GetString());
            Assert.Equal("pc", provenance.GetProperty("gameInfoSource").GetString());
            foreach (var forbidden in new[] { "jobId", "draftId", "sourceRom", "deviceClass" })
            {
                Assert.False(provenance.TryGetProperty(forbidden, out _), "PC-free provenance must not carry " + forbidden);
            }
            var sourceLauncher = rootElement.GetProperty("sourceLauncher");
            Assert.False(string.IsNullOrWhiteSpace(sourceLauncher.GetProperty("os").GetString()));
            Assert.False(string.IsNullOrWhiteSpace(sourceLauncher.GetProperty("version").GetString()));
            Assert.False(rootElement.GetProperty("rom").GetProperty("included").GetBoolean());
            var signature = rootElement.GetProperty("signature");
            Assert.Equal("pc", signature.GetProperty("signer").GetString());
            Assert.True(DateTimeOffset.TryParse(signature.GetProperty("signedAt").GetString(), out _));
            Assert.Equal(TeamId, signature.GetProperty("teamId").GetString());
            Assert.Equal(CertSha, signature.GetProperty("certificateSha256").GetString());
            Assert.Equal(49872L, signature.GetProperty("unsignedBytes").GetInt64());
            Assert.Equal(TinyUnsignedSha, signature.GetProperty("unsignedSha256").GetString());
            var pack = rootElement.GetProperty("pack");
            Assert.Equal("GamePack-" + TinyTitleId + ".dylib", pack.GetProperty("file").GetString());
            Assert.Equal(package.PackBytes, pack.GetProperty("bytes").GetInt64());
            Assert.Equal(package.PackSha256, pack.GetProperty("sha256").GetString());
            Assert.InRange(package.PackBytes, 50_000L, 60_000L);
            Assert.NotEqual(TinyUnsignedSha, package.PackSha256);
        }

        var import = await packCli.ImportBuildAsync(package.Path, replace: true);
        Assert.True(import.Ok, import.Error + " | " + string.Join("; ", import.Warnings));
        var imported = import.Package!;
        Assert.Equal(TinyTitleId, imported.TitleID);
        Assert.Equal(package.PackBytes, imported.PackBytes);
        Assert.Equal(package.PackSha256, imported.PackSha256);
        var storedInfo = JsonDocument.Parse(File.ReadAllText(Path.Combine(imported.PackageDir, "GameInfo.json")));
        Assert.Equal(package.PackSha256, storedInfo.RootElement.GetProperty("pack").GetProperty("sha256").GetString());
        Assert.Equal(package.PackBytes, storedInfo.RootElement.GetProperty("pack").GetProperty("bytes").GetInt64());

        var evidenceLog = Environment.GetEnvironmentVariable("THREEDS2APPLE_PCFREE_TINY_LOG");
        if (!string.IsNullOrWhiteSpace(evidenceLog))
        {
            var exportedHash = Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(package.Path))).ToLowerInvariant();
            var evidence = new List<string>
            {
                "# Tiny PC-free v4 launcher host E2E (real 0592 identity/profile + real plumesign + tiny 49,872 B unsigned pack)",
                "titleId=" + TinyTitleId + " team=" + TeamId + " schemaVersion=" + package.SchemaVersion + " packOnly=true",
                "unsigned=" + unsignedPack + " bytes=" + new FileInfo(unsignedPack).Length + " sha256=" + TinyUnsignedSha,
                "signedPack=GamePack-" + TinyTitleId + ".dylib bytes=" + package.PackBytes + " sha256=" + package.PackSha256,
                "package=" + package.Path + " bytes=" + new FileInfo(package.Path).Length + " sha256=" + exportedHash,
                "--- ExportPcFreeAsync log ---",
            };
            evidence.AddRange(logs);
            File.WriteAllLines(evidenceLog, evidence);
        }
    }
}
