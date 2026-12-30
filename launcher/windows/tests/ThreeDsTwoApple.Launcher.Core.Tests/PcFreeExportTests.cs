using System.IO.Compression;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using ThreeDsTwoApple.Launcher.Core;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.LauncherState;
using ThreeDsTwoApple.Launcher.Core.Localization;
using ThreeDsTwoApple.Launcher.Core.Tools;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// 0.7.0 PC-free export (schema v3): profile/CMS parsing, identity resolution from
/// the last signed IPA + plumesign key, Mach-O/CMS validation of the signed
/// GamePack and the pack-CLI argument contract. No real Apple account, key or
/// binary is involved: certificates, profiles, Mach-O images and CMS blobs are
/// synthesized in-process.
/// </summary>
public sealed class PcFreeExportTests
{
    private const string TeamId = "TESM123456";
    private const string TitleId = "0004000000197100";
    private const string TargetBundleId = "com.kratos.3ds2apple";
    private const string PackSha = "9ef3c7109da31dad50d104341b19f3ad0cf19e566b6a360f7356e975b7d4a36b";
    private const string FileSha = "1111111111111111111111111111111111111111111111111111111111111111";

    [Fact]
    public void PcFreeExportFolderIsBelowExport()
    {
        using var temp = new TempDir();
        Assert.Equal(Path.Combine("/w", "export", "pcfree"), ExportPaths.PcFreeDirectory("/w"));
        Assert.Equal(Path.Combine(temp.Path, "export", "pcfree"), ExportPaths.DefaultPcFreeFolder(temp.Path));
    }

    [Fact]
    public void LocalizationHasPcFreeStringsInBothLanguages()
    {
        foreach (var key in new[]
                 {
                     "library.export.formatPcFree", "library.export.destinationPcFree", "library.export.warningsPcFree",
                     "library.export.pcFreeIdentityReady", "library.export.pcFreeUnavailable",
                     "library.pcFree.exported", "library.pcFree.exportFailed",
                     "status.pcFreeExport", "status.pcFreeExported", "status.pcFreeExportFailed",
                 })
        {
            Assert.True(LanguageCatalog.English.ContainsKey(key), "missing English key " + key);
            Assert.True(LanguageCatalog.ChineseSimplified.ContainsKey(key), "missing Chinese key " + key);
        }
    }

    [Fact]
    public void ProfileParserExtractsTeamCertificatesAndExpiry()
    {
        using var fixture = new Fixture();
        var profile = fixture.BuildProfile();
        Assert.True(MobileProvisionParser.TryParse(profile.Der, out var parsed, out var error), error);
        Assert.NotNull(parsed);
        Assert.Equal(TeamId, parsed!.TeamId);
        Assert.Equal(TeamId + ".com.kratos.3ds2apple", parsed.ApplicationIdentifier);
        Assert.True(parsed.GetTaskAllow);
        Assert.Equal(fixture.CertificateDer, Assert.Single(parsed.DeveloperCertificates));
        Assert.NotNull(parsed.ExpirationDate);
    }

    [Fact]
    public void IdentityLocatorFailsWithoutSignedIpa()
    {
        using var temp = new TempDir();
        var workspace = LauncherWorkspace.Open(temp.Path);
        var status = PcFreeIdentityLocator.Inspect(workspace, Path.Combine(temp.Path, "plume"));
        Assert.False(status.Available);
        Assert.False(PcFreeIdentityLocator.TryLocate(workspace, out var identity, out var error, Path.Combine(temp.Path, "plume")));
        Assert.Null(identity);
        Assert.Contains("signing identity", error, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void IdentityLocatorResolvesSignedIpaProfileAndKey()
    {
        using var temp = new TempDir();
        using var fixture = new Fixture();
        var workspace = LauncherWorkspace.Open(temp.Path);
        var plumeConfig = Path.Combine(temp.Path, "plume-config");
        var keyDirectory = Path.Combine(plumeConfig, "keys", TeamId);
        Directory.CreateDirectory(keyDirectory);
        File.WriteAllText(Path.Combine(keyDirectory, "key.pem"), fixture.KeyPem);
        WriteSignedIpa(Path.Combine(workspace.WorkDirectory, "signed", "app-test.ipa"), fixture.BuildProfile().Der);

        var status = PcFreeIdentityLocator.Inspect(workspace, plumeConfig);
        Assert.True(status.Available, status.Error);
        Assert.Equal(TeamId, status.TeamId);
        Assert.Equal(fixture.CertificateSha256, status.CertificateSha256);

        Assert.True(PcFreeIdentityLocator.TryLocate(workspace, out var identity, out var error, plumeConfig), error);
        Assert.NotNull(identity);
        Assert.Equal(TeamId, identity!.TeamId);
        Assert.Equal(fixture.CertificateSha256, identity.CertificateSha256);
        Assert.True(File.Exists(identity.IdentityPemPath));
        var identityText = File.ReadAllText(identity.IdentityPemPath);
        Assert.Contains("BEGIN CERTIFICATE", identityText, StringComparison.Ordinal);
        Assert.Contains("PRIVATE KEY", identityText, StringComparison.Ordinal);
        Assert.True(File.Exists(identity.ProfilePath));
        PcFreeDirectoryCleanup.DeleteQuietly(identity.TemporaryDirectory);
    }

    [Fact]
    public void MachOInspectorParsesSectionsAndExtractsTheSigningCertificate()
    {
        using var fixture = new Fixture();
        var unsignedBytes = fixture.BuildMachO(signed: false);
        var signedBytes = fixture.BuildMachO(signed: true);
        Assert.True(MachOInspector.TryParse(unsignedBytes, out var unsignedImage, out var error), error);
        Assert.True(MachOInspector.TryParse(signedBytes, out var signedImage, out error), error);
        Assert.NotNull(unsignedImage);
        Assert.NotNull(signedImage);
        Assert.Equal(MachOInspector.CpuTypeArm64, signedImage!.CpuType);
        Assert.Equal(MachOInspector.FileTypeDylib, signedImage.FileType);
        Assert.Null(unsignedImage!.CodeSignatureOffset);
        Assert.NotNull(signedImage.CodeSignatureOffset);
        Assert.True(MachOInspector.TryCompareStoredSections(unsignedBytes, unsignedImage, signedBytes, signedImage, out error), error);
        Assert.True(MachOInspector.TryExtractCodeSignatureCertificates(signedBytes, signedImage, out var certificates, out error), error);
        var cert = Assert.Single(certificates);
        Assert.Equal(fixture.CertificateSha256, Convert.ToHexString(SHA256.HashData(cert)).ToLowerInvariant());
    }

    [Fact]
    public void SignedMachOWithChangedSectionIsRejected()
    {
        using var fixture = new Fixture();
        var unsignedBytes = fixture.BuildMachO(signed: false);
        var signedBytes = fixture.BuildMachO(signed: true);
        signedBytes[512] ^= 0xFF; // flip a byte in the single stored section
        Assert.True(MachOInspector.TryParse(unsignedBytes, out var unsignedImage, out _));
        Assert.True(MachOInspector.TryParse(signedBytes, out var signedImage, out _));
        Assert.False(MachOInspector.TryCompareStoredSections(unsignedBytes, unsignedImage!, signedBytes, signedImage!, out var error));
        Assert.Contains("differs", error, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task PackCliPassesPcFreeSignatureArgumentsAndParsesV4JsonByDefault()
    {
        using var temp = new TempDir();
        var outDir = Path.Combine(temp.Path, "pcfree");
        var signedPath = Path.Combine(temp.Path, "GamePack-" + TitleId + ".dylib");
        var json = $$"""
            {
              "outputDir": "{{outDir}}",
              "builds": [
                {
                  "titleID": "{{TitleId}}",
                  "displayName": "Example Game",
                  "path": "{{outDir}}/Example Game.32a",
                  "bytes": 123456,
                  "sha256": "{{FileSha}}",
                  "schemaVersion": 4,
                  "signature": { "format": "apple-codesign-cms", "kind": "apple-development", "teamId": "{{TeamId}}", "certificateSha256": "{{FileSha}}", "unsignedBytes": 4096, "unsignedSha256": "{{PackSha}}", "signer": "pc", "signedAt": "2026-12-30T03:30:00Z" },
                  "packBytes": 8192,
                  "packSha256": "{{PackSha}}",
                  "romIncluded": false,
                  "warnings": []
                }
              ],
              "errors": []
            }
            """;
        var workspace = LauncherWorkspace.Open(temp.Path);
        var runner = new FakeProcessRunner(_ => new ProcessResult(0, json, string.Empty, false, true));
        var cli = new PackCli(runner, "3ds2apple-pack", workspace.OutRoot);

        var result = await cli.ExportBuildsAsync(
            new[] { TitleId }, outDir, "0.7.0", "0.7.0", "23.1.7", "23.1.7", "O2",
            lto: false, fastMath: false, Array.Empty<string>(),
            pcFree: new PcFreeSignArgs(signedPath, TeamId, FileSha));

        Assert.True(result.Ok);
        var package = Assert.Single(result.Packages);
        Assert.Equal((int?)4, package.SchemaVersion);
        Assert.True(package.PcFreeSigned);
        Assert.Equal(TeamId, package.TeamId);
        Assert.Equal(FileSha, package.CertificateSha256);
        var arguments = Assert.Single(runner.Requests).Arguments.ToList();
        Assert.Contains("builds", arguments);
        Assert.Contains("export", arguments);
        // The launcher always pins the schema version (v4 default) instead of relying on CLI defaults.
        Assert.Equal("4", arguments[arguments.IndexOf("--schema-version") + 1]);
        Assert.Equal(signedPath, arguments[arguments.IndexOf("--signed-pack") + 1]);
        Assert.Equal(TeamId, arguments[arguments.IndexOf("--signature-team") + 1]);
        Assert.Equal(FileSha, arguments[arguments.IndexOf("--signature-cert-sha256") + 1]);
        Assert.Equal("apple-development", arguments[arguments.IndexOf("--signature-kind") + 1]);
        Assert.DoesNotContain("--signature-cert-serial", arguments);
    }

    [Fact]
    public async Task PackCliRequestsSchemaV3WhenLegacyCompatibilityIsSelected()
    {
        using var temp = new TempDir();
        var outDir = Path.Combine(temp.Path, "pcfree-v3");
        var signedPath = Path.Combine(temp.Path, "GamePack-" + TitleId + ".dylib");
        var json = $$"""
            {
              "outputDir": "{{outDir}}",
              "builds": [
                {
                  "titleID": "{{TitleId}}",
                  "displayName": "Example Game",
                  "path": "{{outDir}}/Example Game.32a",
                  "schemaVersion": 3,
                  "signature": { "format": "apple-codesign-cms", "kind": "apple-development", "teamId": "{{TeamId}}", "certificateSha256": "{{FileSha}}", "unsignedBytes": 4096, "unsignedSha256": "{{PackSha}}" },
                  "packBytes": 8192,
                  "packSha256": "{{PackSha}}",
                  "romIncluded": false
                }
              ],
              "errors": []
            }
            """;
        var workspace = LauncherWorkspace.Open(temp.Path);
        var runner = new FakeProcessRunner(_ => new ProcessResult(0, json, string.Empty, false, true));
        var cli = new PackCli(runner, "3ds2apple-pack", workspace.OutRoot);

        var result = await cli.ExportBuildsAsync(
            new[] { TitleId }, outDir, "0.7.0", "0.7.0", "23.1.7", "23.1.7", "O2",
            lto: false, fastMath: false, Array.Empty<string>(),
            pcFree: new PcFreeSignArgs(signedPath, TeamId, FileSha, SchemaVersion: 3));

        Assert.True(result.Ok);
        var package = Assert.Single(result.Packages);
        Assert.Equal((int?)3, package.SchemaVersion);
        Assert.True(package.PcFreeSigned);
        var arguments = Assert.Single(runner.Requests).Arguments.ToList();
        Assert.Equal("3", arguments[arguments.IndexOf("--schema-version") + 1]);
    }

    [Fact]
    public async Task ExportPcFreeWithoutIdentityFailsBeforeCallingPlumesignOrPackCli()
    {
        using var temp = new TempDir();
        var workspace = LauncherWorkspace.Open(temp.Path);
        var packageDirectory = Path.Combine(workspace.OutRoot, "packages", TitleId);
        Directory.CreateDirectory(packageDirectory);
        using var fixture = new Fixture();
        File.WriteAllBytes(Path.Combine(packageDirectory, "GamePack.dylib"), fixture.BuildMachO(signed: false));
        workspace.State.Games.Add(new ThreeDsTwoApple.Launcher.Core.Models.LibraryEntry
        {
            TitleID = TitleId,
            DisplayName = "Example Game",
            PackPath = Path.Combine(packageDirectory, "GamePack.dylib"),
        });
        workspace.SaveState();
        var runner = new FakeProcessRunner(_ => new ProcessResult(0, "{}", string.Empty, false, true));
        var cli = new PackCli(runner, "3ds2apple-pack", workspace.OutRoot);
        var service = new BuildPackageService(workspace, cli, new PcFreePackSigner(runner, "plumesign"));

        var outcome = await service.ExportPcFreeAsync(new[] { TitleId }, compatibility: null);

        Assert.False(outcome.Ok);
        Assert.Contains("signing identity", outcome.Error, StringComparison.OrdinalIgnoreCase);
        Assert.Empty(runner.Requests);
    }

    [Fact]
    public async Task PackSignerRejectsAlreadySignedOrNonMachOPack()
    {
        using var temp = new TempDir();
        using var fixture = new Fixture();
        var workspace = LauncherWorkspace.Open(temp.Path);
        var runner = new FakeProcessRunner(_ => new ProcessResult(0, string.Empty, string.Empty, false, true));
        var plumesign = temp.File("plumesign", "#!/bin/sh\n");
        var signer = new PcFreePackSigner(runner, plumesign);
        var identity = new PcFreeSigningIdentity(TeamId, fixture.CertificateSha256, DateTimeOffset.UtcNow.AddDays(5), false, "ipa", "id.pem", "profile", temp.Path, Array.Empty<string>());

        var signedPath = Path.Combine(temp.Path, "signed.dylib");
        await File.WriteAllBytesAsync(signedPath, fixture.BuildMachO(signed: true));
        var already = await signer.SignAsync(signedPath, TitleId, identity, Path.Combine(temp.Path, "work"));
        Assert.NotNull(already.Error);
        Assert.Contains("already signed", already.Error, StringComparison.OrdinalIgnoreCase);
        Assert.Empty(runner.Requests);

        var garbagePath = Path.Combine(temp.Path, "garbage.dylib");
        await File.WriteAllBytesAsync(garbagePath, Encoding.UTF8.GetBytes("not a mach-o"));
        var garbage = await signer.SignAsync(garbagePath, TitleId, identity, Path.Combine(temp.Path, "work"));
        Assert.NotNull(garbage.Error);
        Assert.Contains("Mach-O", garbage.Error, StringComparison.OrdinalIgnoreCase);
        Assert.Empty(runner.Requests);
    }

    [Fact]
    public async Task PackSignerFakesPlumesignAndProducesVerifiedSignedPack()
    {
        using var temp = new TempDir();
        using var fixture = new Fixture();
        var workspace = LauncherWorkspace.Open(temp.Path);
        var unsignedPath = Path.Combine(temp.Path, "unsigned.dylib");
        await File.WriteAllBytesAsync(unsignedPath, fixture.BuildMachO(signed: false));
        var signedBytes = fixture.BuildMachO(signed: true);
        var runner = new FakeProcessRunner(request =>
        {
            // Fake plumesign: sign the throwaway Dummy.app in place and write the
            // signed bare nested dylib into its Frameworks directory.
            var app = request.Arguments[request.Arguments.ToList().IndexOf("--package") + 1];
            Assert.EndsWith("Dummy.app", app, StringComparison.Ordinal);
            Assert.True(File.Exists(Path.Combine(app, "Dummy")));
            Assert.True(File.Exists(Path.Combine(app, "Info.plist")));
            var nested = Path.Combine(app, "Frameworks", "GamePack-" + TitleId + ".dylib");
            Assert.True(File.Exists(nested), "unsigned nested GamePack missing: " + nested);
            File.WriteAllBytes(nested, signedBytes);
            return new ProcessResult(0, "Saved signed package", string.Empty, false, true);
        });
        var signer = new PcFreePackSigner(runner, "/fake/plumesign");
        var plumesign = temp.File("plumesign", "#!/bin/sh\n");
        signer = new PcFreePackSigner(runner, plumesign);
        var certPem = new string(PemEncoding.Write("CERTIFICATE", fixture.CertificateDer));
        var identityPem = temp.File("test-identity.pem", certPem + "\n" + fixture.KeyPem);
        var profilePath = temp.File("test-profile.mobileprovision", "profile");
        var identity = new PcFreeSigningIdentity(TeamId, fixture.CertificateSha256, DateTimeOffset.UtcNow.AddDays(5), false, "ipa", identityPem, profilePath, temp.Path, Array.Empty<string>(), TargetBundleId, fixture.CertificateDer);

        var outcome = await signer.SignAsync(unsignedPath, TitleId, identity, Path.Combine(temp.Path, "work"));

        Assert.Null(outcome.Error);
        Assert.NotNull(outcome.SignedPack);
        var finalBytes = await File.ReadAllBytesAsync(outcome.SignedPack!.SignedPackPath);
        Assert.Equal(finalBytes.LongLength, outcome.SignedPack.SignedBytes);
        Assert.Equal(Convert.ToHexString(SHA256.HashData(finalBytes)).ToLowerInvariant(), outcome.SignedPack.SignedSha256);
        Assert.NotEqual(Convert.ToHexString(SHA256.HashData(signedBytes)).ToLowerInvariant(), outcome.SignedPack.SignedSha256);
        Assert.Equal(Convert.ToHexString(SHA256.HashData(fixture.BuildMachO(signed: false))).ToLowerInvariant(), outcome.SignedPack.UnsignedSha256);
        Assert.True(File.Exists(outcome.SignedPack.SignedPackPath));
        Assert.True(MachOInspector.TryParse(finalBytes, out var finalImage, out var finalError), finalError);
        Assert.NotNull(finalImage);
        Assert.True(MachOInspector.TryParseCodeDirectory(finalBytes, finalImage!, out var directory, out var directoryError), directoryError);
        Assert.NotNull(directory);
        Assert.Equal(TargetBundleId, directory!.Identifier);
        Assert.Equal(TeamId, directory.TeamId);
        Assert.Equal(14, directory.PageSizeShift);
        Assert.Equal(7, directory.SpecialSlotCount);
        Assert.True(directory.InfoSlotZero);
        Assert.True(directory.ResourcesSlotZero);
        Assert.True(directory.ApplicationSlotZero);
        Assert.True(directory.ReservedSlotZero);
        Assert.False(directory.RequirementsSlotZero);
        Assert.False(directory.EntitlementsSlotZero);
        Assert.False(directory.DerEntitlementsSlotZero);
        Assert.True(directory.HasDerEntitlementsBlob);
        var entitlements = PcFreeSelfSigner.BuildEntitlements(TeamId + "." + TargetBundleId, TeamId);
        Assert.Equal(Convert.ToHexString(SHA256.HashData(entitlements.XmlBlob)), Convert.ToHexString(directory.EntitlementsSlotHash));
        Assert.Equal(Convert.ToHexString(SHA256.HashData(entitlements.DerBlob)), Convert.ToHexString(directory.DerEntitlementsSlotHash));
        Assert.True(MachOInspector.TryExtractCodeSignatureCertificates(finalBytes, finalImage!, out var finalCerts, out var certError), certError);
        Assert.Equal(3, finalCerts.Count);
        Assert.Contains(finalCerts, cert => Convert.ToHexString(SHA256.HashData(cert)).ToLowerInvariant() == fixture.CertificateSha256);
        var request = Assert.Single(runner.Requests);
        Assert.Equal(plumesign, request.FileName);
        var arguments = request.Arguments.ToList();
        Assert.Equal("sign", arguments[0]);
        Assert.EndsWith("Dummy.app", arguments[arguments.IndexOf("--package") + 1], StringComparison.Ordinal);
        Assert.Equal(identityPem, arguments[arguments.IndexOf("--pem") + 1]);
        Assert.DoesNotContain("--apple-id", arguments);
        Assert.Equal(profilePath, arguments[arguments.IndexOf("--provision") + 1]);
        PcFreeDirectoryCleanup.DeleteQuietly(outcome.TemporaryDirectory);
    }

    [Fact]
    public void SelfSignerRejectsMachOWithoutCodeSignatureAndLinkedit()
    {
        using var fixture = new Fixture();
        var unsignedBytes = fixture.BuildMachO(signed: false);
        Assert.False(PcFreeSelfSigner.TrySelfSign(unsignedBytes, TargetBundleId, TeamId, fixture.CertificateDer, fixture.KeyPem, DateTimeOffset.UtcNow, out _, out var error));
        Assert.NotNull(error);
        Assert.Contains("LC_CODE_SIGNATURE", error, StringComparison.Ordinal);
    }

    private static void WriteSignedIpa(string path, byte[] profile)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        using var archive = ZipFile.Open(path, ZipArchiveMode.Create);
        var entry = archive.CreateEntry("Payload/3ds2apple.app/embedded.mobileprovision");
        using var stream = entry.Open();
        stream.Write(profile);
    }

    private sealed class Fixture : IDisposable
    {
        private readonly RSA _rsa;
        private readonly X509Certificate2 _certificate;

        public Fixture()
        {
            _rsa = RSA.Create(2048);
            var request = new CertificateRequest(
                "CN=Test Developer, OU=" + TeamId + ", O=Test, C=US",
                _rsa,
                HashAlgorithmName.SHA256,
                RSASignaturePadding.Pkcs1);
            _certificate = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddDays(30));
            CertificateDer = _certificate.RawData;
            CertificateSha256 = Convert.ToHexString(SHA256.HashData(CertificateDer)).ToLowerInvariant();
            KeyPem = _rsa.ExportPkcs8PrivateKeyPem() + "\n";
        }

        public byte[] CertificateDer { get; }
        public string CertificateSha256 { get; }
        public string KeyPem { get; }

        public BuiltProfile BuildProfile()
        {
            var plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                + "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
                + "<plist version=\"1.0\"><dict>\n"
                + "<key>Name</key><string>iOS Team Provisioning Profile: com.kratos.3ds2apple</string>\n"
                + "<key>TeamIdentifier</key><array><string>" + TeamId + "</string></array>\n"
                + "<key>ExpirationDate</key><date>2027-01-05T04:13:05Z</date>\n"
                + "<key>DeveloperCertificates</key><array><data>" + Convert.ToBase64String(CertificateDer) + "</data></array>\n"
                + "<key>Entitlements</key><dict>\n"
                + "<key>application-identifier</key><string>" + TeamId + ".com.kratos.3ds2apple</string>\n"
                + "<key>get-task-allow</key><true/>\n"
                + "</dict></dict></plist>\n";
            return new BuiltProfile(BuildCms(Encoding.UTF8.GetBytes(plist), CertificateDer), CertificateDer);
        }

        public byte[] BuildMachO(bool signed, bool frameworkShaped = false)
        {
            const int headerSize = 32;
            const int segmentCommandSize = 72 + 80;
            const int linkeditCommandSize = 72;
            const int codeSignatureCommandSize = 16;
            int commandCount = signed ? 3 : 1;
            int commandsSize = segmentCommandSize + (signed ? linkeditCommandSize + codeSignatureCommandSize : 0);
            const int sectionOffset = 512;
            const int sectionSize = 16;
            const int limit = sectionOffset + sectionSize;
            const int reserved = 4096;
            byte[] draftSignature = signed ? BuildCodeSignature(CertificateDer, frameworkShaped) : Array.Empty<byte>();
            var image = new byte[signed ? limit + reserved : limit];
            WriteUInt32(image, 0, 0xFEEDFACF);
            WriteUInt32(image, 4, MachOInspector.CpuTypeArm64);
            WriteUInt32(image, 8, 0);
            WriteUInt32(image, 12, MachOInspector.FileTypeDylib);
            WriteUInt32(image, 16, (uint)commandCount);
            WriteUInt32(image, 20, (uint)commandsSize);
            WriteUInt32(image, 24, 0);
            WriteUInt32(image, 28, 0);
            int offset = headerSize;
            WriteUInt32(image, offset, MachOInspector.LcSegment64);
            WriteUInt32(image, offset + 4, segmentCommandSize);
            WriteName(image, offset + 8, "__TEXT");
            WriteUInt64(image, offset + 24, 0);
            WriteUInt64(image, offset + 32, 16384);
            WriteUInt64(image, offset + 40, 0);
            WriteUInt64(image, offset + 48, (ulong)limit);
            WriteUInt32(image, offset + 64, 1); // nsects
            int section = offset + 72;
            WriteName(image, section, "__text");
            WriteName(image, section + 16, "__TEXT");
            WriteUInt64(image, section + 40, sectionSize);
            WriteUInt32(image, section + 48, sectionOffset);
            for (int i = 0; i < sectionSize; i++)
            {
                image[sectionOffset + i] = (byte)(0x40 + i);
            }
            offset += segmentCommandSize;
            if (signed)
            {
                // __LINKEDIT segment covering the draft signature reservation, plus
                // LC_CODE_SIGNATURE pointing at the end of the code pages. PcFreeSelfSigner
                // truncates at that offset and rewrites both commands for the real signature.
                WriteUInt32(image, offset, MachOInspector.LcSegment64);
                WriteUInt32(image, offset + 4, linkeditCommandSize);
                WriteName(image, offset + 8, "__LINKEDIT");
                WriteUInt64(image, offset + 24, 0);
                WriteUInt64(image, offset + 32, 16384);
                WriteUInt64(image, offset + 40, (ulong)limit);
                WriteUInt64(image, offset + 48, reserved);
                WriteUInt32(image, offset + 64, 0);
                offset += linkeditCommandSize;
                WriteUInt32(image, offset, MachOInspector.LcCodeSignature);
                WriteUInt32(image, offset + 4, codeSignatureCommandSize);
                WriteUInt32(image, offset + 8, (uint)limit);
                WriteUInt32(image, offset + 12, reserved);
                draftSignature.CopyTo(image, limit);
            }
            return image;
        }

        private byte[] BuildCodeSignature(byte[] certDer, bool frameworkShaped)
        {
            var cms = BuildCms(Encoding.UTF8.GetBytes("<?xml version=\"1.0\"?><plist/>"), certDer);
            var cmsBlob = new byte[8 + cms.Length];
            WriteUInt32BigEndian(cmsBlob, 0, 0xFADE0B01);
            WriteUInt32BigEndian(cmsBlob, 4, (uint)cmsBlob.Length);
            cms.CopyTo(cmsBlob, 8);
            var codeDirectory = BuildCodeDirectory(frameworkShaped);
            var requirements = BuildRequirements();
            var entitlements = BuildEntitlements();
            var blobs = new[] { (0u, codeDirectory), (0x2u, requirements), (0x5u, entitlements), (0x10000u, cmsBlob) };
            int headerSize = 12 + blobs.Length * 8;
            int total = headerSize + blobs.Sum(blob => blob.Item2.Length);
            var superBlob = new byte[total];
            WriteUInt32BigEndian(superBlob, 0, 0xFADE0CC0);
            WriteUInt32BigEndian(superBlob, 4, (uint)total);
            WriteUInt32BigEndian(superBlob, 8, (uint)blobs.Length);
            int offset = headerSize;
            for (int i = 0; i < blobs.Length; i++)
            {
                WriteUInt32BigEndian(superBlob, 12 + i * 8, blobs[i].Item1);
                WriteUInt32BigEndian(superBlob, 16 + i * 8, (uint)offset);
                blobs[i].Item2.CopyTo(superBlob, offset);
                offset += blobs[i].Item2.Length;
            }
            return superBlob;
        }

        // Mirrors the real signed GamePack CodeDirectory: a bare nested dylib has
        // identifier GamePack-<TID> with Info.plist/CodeResources/application slots
        // (-1/-3/-4) zero; the framework-bundle shape seals Info.plist and
        // CodeResources hashes into -1/-3 and is what AMFI rejects from Documents.
        private static byte[] BuildCodeDirectory(bool frameworkShaped)
        {
            string identifier = frameworkShaped
                ? "com.kratos.3ds2apple.gamepack." + TitleId.ToLowerInvariant()
                : "GamePack-" + TitleId;
            var identifierBytes = Encoding.UTF8.GetBytes(identifier);
            var teamBytes = Encoding.UTF8.GetBytes(TeamId);
            const int specialSlots = 5;
            const int codeSlots = 2;
            const int hashSize = 32;
            int hashOffset = 88 + identifierBytes.Length + 1 + teamBytes.Length + 1 + specialSlots * hashSize;
            var directory = new byte[hashOffset + codeSlots * hashSize];
            WriteUInt32BigEndian(directory, 0, 0xFADE0C02);
            WriteUInt32BigEndian(directory, 4, (uint)directory.Length);
            WriteUInt32BigEndian(directory, 8, 0x20400);
            WriteUInt32BigEndian(directory, 12, 0);
            WriteUInt32BigEndian(directory, 16, (uint)hashOffset);
            WriteUInt32BigEndian(directory, 20, 88);
            WriteUInt32BigEndian(directory, 24, specialSlots);
            WriteUInt32BigEndian(directory, 28, codeSlots);
            WriteUInt32BigEndian(directory, 32, 523181040);
            directory[36] = hashSize;
            directory[37] = 2;
            directory[38] = 0;
            directory[39] = 12;
            WriteUInt32BigEndian(directory, 48, (uint)(88 + identifierBytes.Length + 1));
            identifierBytes.CopyTo(directory, 88);
            teamBytes.CopyTo(directory, 88 + identifierBytes.Length + 1);
            for (int slot = 1; slot <= specialSlots; slot++)
            {
                var hash = new byte[hashSize];
                string? label = slot switch
                {
                    2 => "requirements",
                    5 => "entitlements",
                    1 when frameworkShaped => "Info.plist",
                    3 when frameworkShaped => "CodeResources",
                    _ => null,
                };
                if (label is not null)
                {
                    SHA256.HashData(Encoding.UTF8.GetBytes(label)).CopyTo(hash, 0);
                }
                hash.CopyTo(directory, hashOffset - slot * hashSize);
            }
            for (int i = 0; i < codeSlots; i++)
            {
                SHA256.HashData(Encoding.UTF8.GetBytes("code-page-" + i)).CopyTo(directory, hashOffset + i * hashSize);
            }
            return directory;
        }

        private static byte[] BuildRequirements()
        {
            var blob = new byte[16];
            WriteUInt32BigEndian(blob, 0, 0xFADE0C01);
            WriteUInt32BigEndian(blob, 4, (uint)blob.Length);
            return blob;
        }

        private static byte[] BuildEntitlements()
        {
            var xml = Encoding.UTF8.GetBytes("<?xml version=\"1.0\"?><plist version=\"1.0\"><dict/></plist>");
            var blob = new byte[8 + xml.Length];
            WriteUInt32BigEndian(blob, 0, 0xFADE7171);
            WriteUInt32BigEndian(blob, 4, (uint)blob.Length);
            xml.CopyTo(blob, 8);
            return blob;
        }

        public void Dispose()
        {
            _certificate.Dispose();
            _rsa.Dispose();
        }
    }

    public sealed record BuiltProfile(byte[] Der, byte[] CertificateDer);

    private static byte[] BuildCms(byte[] payload, byte[] certDer)
    {
        var oidData = Tlv(0x06, new byte[] { 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x01 });
        var oidSignedData = Tlv(0x06, new byte[] { 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02 });
        var encap = Tlv(0x30, Concat(oidData, Tlv(0xA0, Tlv(0x04, payload))));
        var certs = Tlv(0xA0, certDer);
        var signedData = Tlv(0x30, Concat(Tlv(0x02, new byte[] { 1 }), Tlv(0x31, Array.Empty<byte>()), encap, certs));
        return Tlv(0x30, Concat(oidSignedData, Tlv(0xA0, signedData)));
    }

    private static byte[] Tlv(int tag, byte[] content)
    {
        var length = new List<byte>();
        int size = content.Length;
        if (size < 0x80)
        {
            length.Add((byte)size);
        }
        else if (size < 0x100)
        {
            length.Add(0x81);
            length.Add((byte)size);
        }
        else if (size < 0x10000)
        {
            length.Add(0x82);
            length.Add((byte)(size >> 8));
            length.Add((byte)size);
        }
        else
        {
            length.Add(0x83);
            length.Add((byte)(size >> 16));
            length.Add((byte)(size >> 8));
            length.Add((byte)size);
        }
        var result = new byte[1 + length.Count + content.Length];
        result[0] = (byte)tag;
        length.CopyTo(result, 1);
        content.CopyTo(result, 1 + length.Count);
        return result;
    }

    private static byte[] Concat(params byte[][] parts)
    {
        var result = new byte[parts.Sum(part => part.Length)];
        int offset = 0;
        foreach (var part in parts)
        {
            part.CopyTo(result, offset);
            offset += part.Length;
        }
        return result;
    }

    private static void WriteUInt32(byte[] data, int offset, uint value)
    {
        data[offset] = (byte)value;
        data[offset + 1] = (byte)(value >> 8);
        data[offset + 2] = (byte)(value >> 16);
        data[offset + 3] = (byte)(value >> 24);
    }

    private static void WriteUInt32BigEndian(byte[] data, int offset, uint value)
    {
        data[offset] = (byte)(value >> 24);
        data[offset + 1] = (byte)(value >> 16);
        data[offset + 2] = (byte)(value >> 8);
        data[offset + 3] = (byte)value;
    }

    private static void WriteUInt64(byte[] data, int offset, ulong value)
    {
        for (int i = 0; i < 8; i++)
        {
            data[offset + i] = (byte)(value >> (8 * i));
        }
    }

    private static void WriteName(byte[] data, int offset, string name)
    {
        var bytes = Encoding.ASCII.GetBytes(name);
        bytes.CopyTo(data, offset);
    }
}