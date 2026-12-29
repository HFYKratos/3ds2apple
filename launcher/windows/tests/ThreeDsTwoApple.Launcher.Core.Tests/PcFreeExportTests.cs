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
    public async Task PackCliPassesPcFreeSignatureArgumentsAndParsesV3Json()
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
                  "schemaVersion": 3,
                  "signature": { "format": "apple-codesign-cms", "kind": "apple-development", "teamId": "{{TeamId}}", "certificateSha256": "{{FileSha}}", "unsignedBytes": 4096, "unsignedSha256": "{{PackSha}}" },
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
        Assert.Equal((int?)3, package.SchemaVersion);
        Assert.True(package.PcFreeSigned);
        Assert.Equal(TeamId, package.TeamId);
        Assert.Equal(FileSha, package.CertificateSha256);
        var arguments = Assert.Single(runner.Requests).Arguments.ToList();
        Assert.Contains("builds", arguments);
        Assert.Contains("export", arguments);
        Assert.Equal(signedPath, arguments[arguments.IndexOf("--signed-pack") + 1]);
        Assert.Equal(TeamId, arguments[arguments.IndexOf("--signature-team") + 1]);
        Assert.Equal(FileSha, arguments[arguments.IndexOf("--signature-cert-sha256") + 1]);
        Assert.Equal("apple-development", arguments[arguments.IndexOf("--signature-kind") + 1]);
        Assert.DoesNotContain("--signature-cert-serial", arguments);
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
            // Fake plumesign: write the signed GamePack in place inside the framework bundle.
            var framework = request.Arguments[request.Arguments.ToList().IndexOf("--package") + 1];
            File.WriteAllBytes(Path.Combine(framework, "GamePack"), signedBytes);
            return new ProcessResult(0, "Saved signed package", string.Empty, false, true);
        });
        var signer = new PcFreePackSigner(runner, "/fake/plumesign");
        var plumesign = temp.File("plumesign", "#!/bin/sh\n");
        signer = new PcFreePackSigner(runner, plumesign);
        var identityPem = temp.File("test-identity.pem", "cert+key");
        var profilePath = temp.File("test-profile.mobileprovision", "profile");
        var identity = new PcFreeSigningIdentity(TeamId, fixture.CertificateSha256, DateTimeOffset.UtcNow.AddDays(5), false, "ipa", identityPem, profilePath, temp.Path, Array.Empty<string>());

        var outcome = await signer.SignAsync(unsignedPath, TitleId, identity, Path.Combine(temp.Path, "work"));

        Assert.Null(outcome.Error);
        Assert.NotNull(outcome.SignedPack);
        Assert.Equal(signedBytes.LongLength, outcome.SignedPack!.SignedBytes);
        Assert.Equal(Convert.ToHexString(SHA256.HashData(signedBytes)).ToLowerInvariant(), outcome.SignedPack.SignedSha256);
        Assert.Equal(Convert.ToHexString(SHA256.HashData(fixture.BuildMachO(signed: false))).ToLowerInvariant(), outcome.SignedPack.UnsignedSha256);
        Assert.True(File.Exists(outcome.SignedPack.SignedPackPath));
        var request = Assert.Single(runner.Requests);
        Assert.Equal(plumesign, request.FileName);
        var arguments = request.Arguments.ToList();
        Assert.Equal("sign", arguments[0]);
        Assert.Equal(identityPem, arguments[arguments.IndexOf("--pem") + 1]);
        Assert.DoesNotContain("--apple-id", arguments);
        Assert.Equal(profilePath, arguments[arguments.IndexOf("--provision") + 1]);
        PcFreeDirectoryCleanup.DeleteQuietly(outcome.TemporaryDirectory);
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

        public byte[] BuildMachO(bool signed)
        {
            const int headerSize = 32;
            const int segmentCommandSize = 72 + 80;
            const int codeSignatureCommandSize = 16;
            int commandCount = signed ? 2 : 1;
            int commandsSize = segmentCommandSize + (signed ? codeSignatureCommandSize : 0);
            const int sectionOffset = 512;
            const int sectionSize = 16;
            const int signatureOffset = sectionOffset + sectionSize;
            byte[] signature = signed ? BuildCodeSignature(CertificateDer) : Array.Empty<byte>();
            var image = new byte[signatureOffset + signature.Length];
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
                WriteUInt32(image, offset, MachOInspector.LcCodeSignature);
                WriteUInt32(image, offset + 4, codeSignatureCommandSize);
                WriteUInt32(image, offset + 8, (uint)signatureOffset);
                WriteUInt32(image, offset + 12, (uint)signature.Length);
                signature.CopyTo(image, signatureOffset);
            }
            return image;
        }

        private byte[] BuildCodeSignature(byte[] certDer)
        {
            var cms = BuildCms(Encoding.UTF8.GetBytes("<?xml version=\"1.0\"?><plist/>"), certDer);
            var payload = new byte[8 + cms.Length];
            WriteUInt32BigEndian(payload, 0, 0xFADE0B01);
            WriteUInt32BigEndian(payload, 4, (uint)payload.Length);
            cms.CopyTo(payload, 8);
            var superBlob = new byte[20 + payload.Length];
            WriteUInt32BigEndian(superBlob, 0, 0xFADE0CC0);
            WriteUInt32BigEndian(superBlob, 4, (uint)superBlob.Length);
            WriteUInt32BigEndian(superBlob, 8, 1);
            WriteUInt32BigEndian(superBlob, 12, 0x10000);
            WriteUInt32BigEndian(superBlob, 16, 20);
            payload.CopyTo(superBlob, 20);
            return superBlob;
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
