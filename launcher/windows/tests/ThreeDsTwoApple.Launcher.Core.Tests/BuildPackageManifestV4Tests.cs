using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// 0.7.0 v2: the launcher's build-cache manifest reader accepts unified v4
/// manifests (and v3), ignores additive provenance/signature fields, and still
/// rejects newer schemas.
/// </summary>
public sealed class BuildPackageManifestV4Tests
{
    private const string TitleId = "0004000000ABCDEF";

    private static string Sha(byte[] data) => Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant();

    private static string Manifest(int schemaVersion, string state, string packSha) =>
        "{\n" +
        "  \"format\": \"3ds2apple-build\",\n" +
        "  \"schemaVersion\": " + schemaVersion + ",\n" +
        "  \"state\": \"" + state + "\",\n" +
        "  \"titleID\": \"" + TitleId + "\",\n" +
        "  \"displayName\": \"Example Game\",\n" +
        "  \"productCode\": \"CTR-P-EXMP\",\n" +
        "  \"aotVersion\": 1,\n" +
        "  \"appVersion\": \"0.7.0\",\n" +
        "  \"builtAt\": \"2026-12-30T03:00:00Z\",\n" +
        "  \"platform\": \"ios-device\",\n" +
        "  \"toolchain\": {\"clang\": \"\", \"llvm\": \"22.1.8\"},\n" +
        "  \"buildOptions\": {\"optLevel\": \"O2\", \"lto\": false, \"fastMath\": false},\n" +
        "  \"pack\": {\"file\": \"GamePack-" + TitleId + ".dylib\", \"bytes\": 64, \"sha256\": \"" + packSha + "\", \"format\": \"gamepack-macho\", \"abiVersion\": 1},\n" +
        "  \"signature\": {\"format\": \"apple-codesign-cms\", \"kind\": \"apple-development\", \"teamId\": \"Y9G6H5HXCS\", \"certificateSha256\": \"" + new string('d', 64) + "\", \"unsignedBytes\": 64, \"unsignedSha256\": \"" + packSha + "\", \"signer\": \"pc\", \"signedAt\": \"2026-12-30T03:05:00Z\"},\n" +
        "  \"provenance\": {\"schemaVersion\": 1, \"origin\": \"device\", \"jobId\": \"a1b2c3d4e5f60718\", \"draftId\": \"" + packSha + "\", \"builtBy\": {\"name\": \"s2a-device-engine\", \"version\": \"0.7.0-v2\"}, \"build\": {\"optLevel\": \"O2\", \"lto\": false, \"fastMath\": false, \"threads\": 1, \"chunked\": false, \"resumed\": false, \"linkMode\": \"direct-objects\"}, \"sourceRom\": {\"titleID\": \"" + TitleId + "\", \"bytes\": 16384, \"sha256\": \"" + new string('c', 64) + "\"}},\n" +
        "  \"gameInfoSha256\": \"" + new string('e', 64) + "\",\n" +
        "  \"rom\": {\"included\": false}\n" +
        "}\n";

    private static string WritePackage(string root, int schemaVersion, string state)
    {
        var pack = new byte[64];
        for (var i = 0; i < pack.Length; i++) pack[i] = (byte)(0x40 + i);
        var packSha = Sha(pack);
        var path = Path.Combine(root, "pkg-v" + schemaVersion + "-" + state + ".32a");
        using var archive = ZipFile.Open(path, ZipArchiveMode.Create);
        using (var stream = archive.CreateEntry("manifest.json").Open())
        {
            stream.Write(Encoding.UTF8.GetBytes(Manifest(schemaVersion, state, packSha)));
        }
        using (var stream = archive.CreateEntry("GamePack-" + TitleId + ".dylib").Open())
        {
            stream.Write(pack);
        }
        return path;
    }

    [Fact]
    public void ReaderAcceptsV4SignedManifestAndIgnoresAdditiveV4Fields()
    {
        using var temp = new TempDir();
        var path = WritePackage(temp.Path, 4, "signed");
        Assert.True(BuildPackageManifestReader.TryRead(path, out var manifest, out var error), error);
        Assert.NotNull(manifest);
        Assert.Equal(4, manifest!.SchemaVersion);
        Assert.Equal(TitleId, manifest.TitleID);
        Assert.Equal("Example Game", manifest.DisplayName);
        Assert.Equal("GamePack-" + TitleId + ".dylib", manifest.PackFile);
        Assert.Equal(64, manifest.PackBytes);
        Assert.False(manifest.RomIncluded);
        Assert.Null(manifest.Update);
    }

    [Fact]
    public void ReaderRejectsNewerSchemaAndKeepsV2PayloadRule()
    {
        using var temp = new TempDir();
        var v5 = WritePackage(temp.Path, 5, "signed");
        Assert.False(BuildPackageManifestReader.TryRead(v5, out _, out var newerError));
        Assert.Contains("schemaVersion", newerError);
        // v2 without update/DLC payload must still be rejected (existing rule).
        var v2 = WritePackage(temp.Path, 2, "signed");
        Assert.False(BuildPackageManifestReader.TryRead(v2, out _, out var payloadError));
        Assert.Contains("update or DLC payload", payloadError);
    }
}
