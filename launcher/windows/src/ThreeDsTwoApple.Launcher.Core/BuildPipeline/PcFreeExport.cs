using System.Formats.Asn1;
using System.Globalization;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using ThreeDsTwoApple.Launcher.Core.LauncherState;
using ThreeDsTwoApple.Launcher.Core.Tools;
using ThreeDsTwoApple.Launcher.Core.Util;

namespace ThreeDsTwoApple.Launcher.Core.BuildPipeline;

/// <summary>Parse result of an Apple .mobileprovision profile (CMS SignedData + XML plist).</summary>
public sealed record PcFreeProfile(
    string TeamId,
    string ApplicationIdentifier,
    bool GetTaskAllow,
    DateTimeOffset? ExpirationDate,
    IReadOnlyList<byte[]> DeveloperCertificates,
    string? Name);

/// <summary>Status of the signing identity a PC-free export would use (for the UI).</summary>
public sealed record PcFreeIdentityStatus(
    bool Available,
    string? TeamId,
    string? CertificateSha256,
    DateTimeOffset? ProfileExpiration,
    string? SourceIpaPath,
    string? Error,
    IReadOnlyList<string> Warnings);

/// <summary>
/// The signing identity resolved from the most recent plumesign-signed IPA: the
/// embedded profile, the matching Apple development certificate and the private
/// key in plumesign's key store. The identity PEM is a temporary copy used only
/// for the offline GamePack signature and deleted right after the export.
/// </summary>
public sealed record PcFreeSigningIdentity(
    string TeamId,
    string CertificateSha256,
    DateTimeOffset? ProfileExpiration,
    bool ProfileExpired,
    string SourceIpaPath,
    string IdentityPemPath,
    string ProfilePath,
    string TemporaryDirectory,
    IReadOnlyList<string> Warnings);

/// <summary>Verified signed GamePack output of <see cref="PcFreePackSigner"/>.</summary>
public sealed record PcFreeSignedPack(
    string SignedPackPath,
    long SignedBytes,
    string SignedSha256,
    long UnsignedBytes,
    string UnsignedSha256);

public sealed record PcFreeSignOutcome(
    PcFreeSignedPack? SignedPack,
    string? Error,
    string? Log,
    string? TemporaryDirectory);

/// <summary>Minimal DER TLV reader (definite lengths only; enough for CMS/Apple profiles).</summary>
internal readonly record struct DerTlv(int Tag, int Start, int ContentStart, int ContentEnd, int Next);

internal static class DerReader
{
    public static bool TryRead(byte[] data, int offset, out DerTlv tlv)
    {
        tlv = default;
        if (offset < 0 || offset + 2 > data.Length)
        {
            return false;
        }
        int tag = data[offset];
        if ((tag & 0x1F) == 0x1F)
        {
            return false;
        }
        int pos = offset + 1;
        int first = data[pos++];
        int length;
        if (first < 0x80)
        {
            length = first;
        }
        else
        {
            int count = first & 0x7F;
            if (count == 0 || count > 4 || pos + count > data.Length)
            {
                return false;
            }
            length = 0;
            for (int i = 0; i < count; i++)
            {
                length = (length << 8) | data[pos++];
            }
        }
        if (length < 0 || pos + length > data.Length)
        {
            return false;
        }
        tlv = new DerTlv(tag, offset, pos, pos + length, pos + length);
        return true;
    }

    public static List<DerTlv> Children(byte[] data, DerTlv parent)
    {
        var children = new List<DerTlv>();
        int pos = parent.ContentStart;
        while (pos < parent.ContentEnd && TryRead(data, pos, out var child))
        {
            children.Add(child);
            if (child.Next <= pos)
            {
                break;
            }
            pos = child.Next;
        }
        return children;
    }
}

/// <summary>Apple mobileprovision (CMS SignedData → XML plist + developer certificates) parser.</summary>
public static class MobileProvisionParser
{
    public static bool TryParse(byte[] der, out PcFreeProfile? profile, out string? error)
    {
        profile = null;
        error = null;
        try
        {
            if (!DerReader.TryRead(der, 0, out var contentInfo) || contentInfo.Tag != 0x30)
            {
                error = "the provisioning profile is not a DER CMS structure";
                return false;
            }
            var infoChildren = DerReader.Children(der, contentInfo);
            if (infoChildren.Count < 2 || infoChildren[1].Tag != 0xA0
                || !DerReader.TryRead(der, infoChildren[1].ContentStart, out var signedData)
                || signedData.Tag != 0x30)
            {
                error = "the provisioning profile has no CMS SignedData payload";
                return false;
            }
            if (!TryFindPlist(der, contentInfo, 0, out var payload))
            {
                error = "the provisioning profile payload was not found";
                return false;
            }
            if (payload.Length >= 6 && payload.AsSpan(0, 6).SequenceEqual("bplist"u8))
            {
                error = "the provisioning profile uses a binary plist payload (unsupported)";
                return false;
            }
            if (!SimplePlist.TryParseXml(payload, out var root, out var plistError) || root is null)
            {
                error = "the provisioning profile plist could not be parsed: " + (plistError ?? "unknown error");
                return false;
            }
            if (!TryGetString(root, "TeamIdentifier", out var teamId) || teamId.Length == 0)
            {
                error = "the provisioning profile has no TeamIdentifier";
                return false;
            }
            var entitlements = root.TryGetValue("Entitlements", out var entObj) && entObj is Dictionary<string, object?> ent
                ? ent : null;
            var appIdentifier = entitlements is not null && entitlements.TryGetValue("application-identifier", out var appObj) && appObj is string appStr
                ? appStr : string.Empty;
            var getTaskAllow = entitlements is not null && entitlements.TryGetValue("get-task-allow", out var taskObj) && taskObj is true;
            DateTimeOffset? expiration = root.TryGetValue("ExpirationDate", out var expObj) && expObj is DateTimeOffset exp ? exp : null;
            var certificates = new List<byte[]>();
            if (root.TryGetValue("DeveloperCertificates", out var certsObj) && certsObj is List<object?> certList)
            {
                foreach (var item in certList)
                {
                    if (item is byte[] certBytes && certBytes.Length > 0)
                    {
                        certificates.Add(certBytes);
                    }
                }
            }
            var name = root.TryGetValue("Name", out var nameObj) ? nameObj as string : null;
            profile = new PcFreeProfile(teamId, appIdentifier, getTaskAllow, expiration, certificates, name);
            return true;
        }
        catch (Exception exception) when (exception is CryptographicException or FormatException or InvalidOperationException or ArgumentException or AsnContentException)
        {
            error = "the provisioning profile could not be parsed: " + exception.Message;
            return false;
        }
    }

    internal static bool TryExtractCmsCertificates(byte[] cmsDer, out List<byte[]> certificates, out string? error)
    {
        certificates = new List<byte[]>();
        error = null;
        try
        {
            if (!DerReader.TryRead(cmsDer, 0, out var contentInfo) || contentInfo.Tag != 0x30)
            {
                error = "the CMS signature is not a DER ContentInfo";
                return false;
            }
            var infoChildren = DerReader.Children(cmsDer, contentInfo);
            if (infoChildren.Count < 2 || infoChildren[1].Tag != 0xA0
                || !DerReader.TryRead(cmsDer, infoChildren[1].ContentStart, out var signedData)
                || signedData.Tag != 0x30)
            {
                error = "the CMS signature has no SignedData";
                return false;
            }
            var signedChildren = DerReader.Children(cmsDer, signedData);
            for (int i = 3; i < signedChildren.Count; i++)
            {
                if (signedChildren[i].Tag != 0xA0)
                {
                    continue;
                }
                foreach (var cert in DerReader.Children(cmsDer, signedChildren[i]))
                {
                    if (cert.Tag == 0x30)
                    {
                        certificates.Add(cmsDer.AsSpan(cert.Start, cert.Next - cert.Start).ToArray());
                    }
                }
                break;
            }
            if (certificates.Count == 0)
            {
                error = "the CMS signature carries no certificates";
                return false;
            }
            return true;
        }
        catch (Exception exception) when (exception is FormatException or InvalidOperationException or ArgumentException or AsnContentException)
        {
            error = "the CMS signature could not be parsed: " + exception.Message;
            return false;
        }
    }

    private static bool TryFindPlist(byte[] data, DerTlv tlv, int depth, out byte[] payload)
    {
        payload = Array.Empty<byte>();
        if (depth > 12)
        {
            return false;
        }
        if (tlv.Tag == 0x04)
        {
            var content = data.AsSpan(tlv.ContentStart, tlv.ContentEnd - tlv.ContentStart);
            if (content.StartsWith("<?xml"u8) || content.StartsWith("bplist"u8))
            {
                payload = content.ToArray();
                return true;
            }
            return false;
        }
        if ((tlv.Tag & 0x20) == 0)
        {
            return false;
        }
        foreach (var child in DerReader.Children(data, tlv))
        {
            if (TryFindPlist(data, child, depth + 1, out payload))
            {
                return true;
            }
        }
        return false;
    }

    private static bool TryGetString(Dictionary<string, object?> root, string key, out string value)
    {
        value = string.Empty;
        if (!root.TryGetValue(key, out var obj))
        {
            return false;
        }
        if (obj is string text)
        {
            value = text;
            return true;
        }
        if (obj is List<object?> list && list.Count > 0 && list[0] is string first)
        {
            value = first;
            return true;
        }
        return false;
    }
}

/// <summary>Minimal Apple XML plist reader (dict/array/string/data/date/integer/real/bool).</summary>
internal static class SimplePlist
{
    public static bool TryParseXml(byte[] bytes, out Dictionary<string, object?>? root, out string? error)
    {
        root = null;
        error = null;
        try
        {
            var text = Encoding.UTF8.GetString(bytes);
            var document = XDocument.Parse(text);
            var plist = document.Root;
            if (plist is null || plist.Name.LocalName != "plist" || plist.Elements().FirstOrDefault() is not { } value)
            {
                error = "the plist root is not <plist><dict>";
                return false;
            }
            if (ParseValue(value) is not Dictionary<string, object?> dict)
            {
                error = "the plist root value is not a dictionary";
                return false;
            }
            root = dict;
            return true;
        }
        catch (Exception exception) when (exception is System.Xml.XmlException or FormatException or InvalidOperationException)
        {
            error = exception.Message;
            return false;
        }
    }

    private static object? ParseValue(XElement element)
    {
        switch (element.Name.LocalName)
        {
            case "string":
                return element.Value;
            case "integer":
                return long.TryParse(element.Value.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var integer) ? integer : element.Value;
            case "real":
                return double.TryParse(element.Value.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out var real) ? real : element.Value;
            case "true":
                return true;
            case "false":
                return false;
            case "date":
                return DateTimeOffset.TryParse(element.Value.Trim(), CultureInfo.InvariantCulture,
                    DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out var date) ? date : element.Value;
            case "data":
                return Convert.FromBase64String(element.Value.Replace("\n", string.Empty).Replace("\r", string.Empty).Replace(" ", string.Empty));
            case "array":
                return element.Elements().Select(ParseValue).ToList();
            case "dict":
                return ParseDict(element);
            default:
                return element.Value;
        }
    }

    private static Dictionary<string, object?> ParseDict(XElement dict)
    {
        var result = new Dictionary<string, object?>(StringComparer.Ordinal);
        var elements = dict.Elements().ToList();
        for (int i = 0; i + 1 < elements.Count; i += 2)
        {
            if (elements[i].Name.LocalName != "key")
            {
                continue;
            }
            result[elements[i].Value] = ParseValue(elements[i + 1]);
        }
        return result;
    }
}

/// <summary>One stored section of a 64-bit Mach-O.</summary>
public sealed record MachOSection(string Segment, string Name, int Type, ulong Size, uint Offset);

public sealed record MachOImage(
    uint CpuType,
    uint FileType,
    long? CodeSignatureOffset,
    long? CodeSignatureSize,
    IReadOnlyDictionary<string, MachOSection> Sections);

/// <summary>Minimal Mach-O 64 (little-endian) inspector used to validate the signed GamePack.</summary>
public static class MachOInspector
{
    public const uint CpuTypeArm64 = 0x0100000C;
    public const uint FileTypeDylib = 6;
    public const uint LcSegment64 = 0x19;
    public const uint LcCodeSignature = 0x1D;

    public static bool TryParse(byte[] data, out MachOImage? image, out string? error)
    {
        image = null;
        error = null;
        if (data.Length < 32 || BitConverter.ToUInt32(data, 0) != 0xFEEDFACF)
        {
            error = "not a little-endian 64-bit Mach-O";
            return false;
        }
        uint cpuType = BitConverter.ToUInt32(data, 4);
        uint fileType = BitConverter.ToUInt32(data, 12);
        uint ncmds = BitConverter.ToUInt32(data, 16);
        int offset = 32;
        long? codeOffset = null;
        long? codeSize = null;
        var sections = new Dictionary<string, MachOSection>(StringComparer.Ordinal);
        for (uint i = 0; i < ncmds; i++)
        {
            if (offset + 8 > data.Length)
            {
                error = "truncated Mach-O load command";
                return false;
            }
            uint command = BitConverter.ToUInt32(data, offset);
            uint commandSize = BitConverter.ToUInt32(data, offset + 4);
            if (commandSize < 8 || offset + commandSize > data.Length)
            {
                error = "invalid Mach-O load command size";
                return false;
            }
            if (command == LcSegment64 && commandSize >= 72)
            {
                uint nsects = BitConverter.ToUInt32(data, offset + 64);
                int sectionOffset = offset + 72;
                for (uint s = 0; s < nsects; s++)
                {
                    if (sectionOffset + 80 > offset + commandSize)
                    {
                        error = "truncated Mach-O section table";
                        return false;
                    }
                    var sectName = Encoding.ASCII.GetString(data, sectionOffset, 16).TrimEnd('\0');
                    var segName = Encoding.ASCII.GetString(data, sectionOffset + 16, 16).TrimEnd('\0');
                    ulong size = BitConverter.ToUInt64(data, sectionOffset + 40);
                    uint fileOffset = BitConverter.ToUInt32(data, sectionOffset + 48);
                    uint flags = BitConverter.ToUInt32(data, sectionOffset + 64);
                    int type = (int)(flags & 0xFF);
                    sections[segName + "/" + sectName] = new MachOSection(segName, sectName, type, size, fileOffset);
                    sectionOffset += 80;
                }
            }
            else if (command == LcCodeSignature && commandSize >= 16)
            {
                codeOffset = BitConverter.ToUInt32(data, offset + 8);
                codeSize = BitConverter.ToUInt32(data, offset + 12);
            }
            offset += (int)commandSize;
        }
        image = new MachOImage(cpuType, fileType, codeOffset, codeSize, sections);
        return true;
    }

    public static bool TryCompareStoredSections(
        byte[] unsignedData, MachOImage unsignedImage,
        byte[] signedData, MachOImage signedImage,
        out string? error)
    {
        error = null;
        foreach (var pair in unsignedImage.Sections)
        {
            var (key, section) = (pair.Key, pair.Value);
            if (section.Type is 1 or 12 or 18 || section.Size == 0)
            {
                continue;
            }
            if (!signedImage.Sections.TryGetValue(key, out var signed) || signed.Size != section.Size)
            {
                error = "section " + key + " is missing or changed size in the signed GamePack";
                return false;
            }
            if (section.Size > int.MaxValue || section.Offset > int.MaxValue || signed.Offset > int.MaxValue)
            {
                error = "section " + key + " is too large to compare";
                return false;
            }
            var uSpan = unsignedData.AsSpan((int)section.Offset, (int)section.Size);
            var sSpan = signedData.AsSpan((int)signed.Offset, (int)signed.Size);
            if (!uSpan.SequenceEqual(sSpan))
            {
                error = "section " + key + " differs between the unsigned and signed GamePack";
                return false;
            }
        }
        return true;
    }

    public static bool TryExtractCodeSignatureCertificates(byte[] binary, MachOImage image, out List<byte[]> certificates, out string? error)
    {
        certificates = new List<byte[]>();
        error = null;
        if (image.CodeSignatureOffset is not { } offset || image.CodeSignatureSize is not { } size
            || offset < 0 || size <= 0 || offset + size > binary.Length)
        {
            error = "the GamePack has no LC_CODE_SIGNATURE";
            return false;
        }
        var blob = binary.AsSpan((int)offset, (int)size);
        if (blob.Length < 12 || ReadUInt32BigEndian(blob, 0) != 0xFADE0CC0)
        {
            error = "the GamePack's code signature is not an Apple SuperBlob";
            return false;
        }
        uint count = ReadUInt32BigEndian(blob, 8);
        int signatureOffset = -1;
        for (uint i = 0; i < count; i++)
        {
            int entry = 12 + (int)i * 8;
            if (entry + 8 > blob.Length)
            {
                break;
            }
            uint type = ReadUInt32BigEndian(blob, entry);
            uint slotOffset = ReadUInt32BigEndian(blob, entry + 4);
            if (type == 0x10000)
            {
                signatureOffset = (int)slotOffset;
                break;
            }
        }
        if (signatureOffset < 0 || signatureOffset + 8 > blob.Length)
        {
            error = "the GamePack's code signature has no CMS signature slot";
            return false;
        }
        var payload = blob.Slice(signatureOffset);
        if (ReadUInt32BigEndian(payload, 0) != 0xFADE0B01)
        {
            error = "the GamePack's CMS signature blob has an invalid header";
            return false;
        }
        uint blobLength = ReadUInt32BigEndian(payload, 4);
        if (blobLength < 8 || blobLength > payload.Length)
        {
            error = "the GamePack's CMS signature blob length is invalid";
            return false;
        }
        var cms = payload.Slice(8, (int)blobLength - 8).ToArray();
        return MobileProvisionParser.TryExtractCmsCertificates(cms, out certificates, out error);
    }

    private static uint ReadUInt32BigEndian(ReadOnlySpan<byte> data, int offset) =>
        ((uint)data[offset] << 24) | ((uint)data[offset + 1] << 16) | ((uint)data[offset + 2] << 8) | data[offset + 3];
}

/// <summary>
/// Resolves the PC-free signing identity: the newest plumesign-signed IPA in
/// <c>workspace/work/signed</c> (embedded.mobileprovision) + the matching Apple
/// development certificate + the account key in plumesign's key store. Nothing
/// sensitive is written into the .32a or the launcher state.
/// </summary>
public static class PcFreeIdentityLocator
{
    public const string NoIdentityMessage =
        "No signing identity is available yet. Deploy (sign) the app once — or use Refresh signing — so the launcher can reuse the signed IPA's Apple development certificate and your plumesign key for an offline GamePack signature. No Apple ID or password is stored or sent by the launcher.";

    public static PcFreeIdentityStatus Inspect(LauncherWorkspace workspace, string? plumeConfigDirectory = null) =>
        Resolve(workspace, materialize: false, plumeConfigDirectory, out _, out _);

    public static bool TryLocate(
        LauncherWorkspace workspace,
        out PcFreeSigningIdentity? identity,
        out string? error,
        string? plumeConfigDirectory = null)
    {
        var status = Resolve(workspace, materialize: true, plumeConfigDirectory, out identity, out error);
        return status.Available && identity is not null;
    }

    private static PcFreeIdentityStatus Resolve(
        LauncherWorkspace workspace,
        bool materialize,
        string? plumeConfigDirectory,
        out PcFreeSigningIdentity? identity,
        out string? error)
    {
        identity = null;
        error = null;
        var candidates = SignedIpaCandidates(workspace);
        if (candidates.Count == 0)
        {
            error = NoIdentityMessage;
            return new PcFreeIdentityStatus(false, null, null, null, null, error, Array.Empty<string>());
        }
        string? lastError = null;
        foreach (var ipaPath in candidates)
        {
            byte[] profileBytes;
            try
            {
                using var archive = ZipFile.OpenRead(ipaPath);
                var entry = archive.Entries.FirstOrDefault(item =>
                    item.FullName.StartsWith("Payload/", StringComparison.Ordinal)
                    && item.FullName.EndsWith("/embedded.mobileprovision", StringComparison.Ordinal));
                if (entry is null)
                {
                    lastError = "the signed IPA has no embedded.mobileprovision";
                    continue;
                }
                using var stream = entry.Open();
                using var buffer = new MemoryStream();
                stream.CopyTo(buffer);
                profileBytes = buffer.ToArray();
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or InvalidDataException)
            {
                lastError = "the signed IPA could not be read: " + exception.Message;
                continue;
            }
            if (!MobileProvisionParser.TryParse(profileBytes, out var profile, out var profileError) || profile is null)
            {
                lastError = profileError ?? "the embedded profile could not be parsed";
                continue;
            }
            if (!profile.GetTaskAllow)
            {
                lastError = "the embedded profile is not an Apple development profile (get-task-allow is not true)";
                continue;
            }
            if (profile.ApplicationIdentifier.Length == 0 || !profile.ApplicationIdentifier.StartsWith(profile.TeamId + ".", StringComparison.Ordinal))
            {
                lastError = "the embedded profile's application-identifier does not belong to team " + profile.TeamId;
                continue;
            }
            if (!FindKeyPem(profile.TeamId, plumeConfigDirectory, out var keyPem, out var keyPath, out var keyError))
            {
                lastError = keyError;
                continue;
            }
            byte[]? matchedCert = null;
            string? matchedSha = null;
            foreach (var certDer in profile.DeveloperCertificates)
            {
                if (CertificateMatchesKey(certDer, keyPem))
                {
                    matchedCert = certDer;
                    matchedSha = Convert.ToHexString(SHA256.HashData(certDer)).ToLowerInvariant();
                    break;
                }
            }
            if (matchedCert is null || matchedSha is null)
            {
                lastError = "none of the profile's developer certificates matches the plumesign key at " + keyPath;
                continue;
            }
            var warnings = new List<string>();
            var now = DateTimeOffset.UtcNow;
            var expired = profile.ExpirationDate is { } expiry && expiry <= now;
            if (expired)
            {
                warnings.Add("the last signed IPA's provisioning profile expired at "
                    + profile.ExpirationDate!.Value.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture)
                    + " UTC; the GamePack still uses the certificate only — refresh the app signing soon.");
            }
            if (!materialize)
            {
                var status = new PcFreeIdentityStatus(true, profile.TeamId, matchedSha, profile.ExpirationDate, ipaPath, null, warnings);
                return status;
            }
            try
            {
                var tempDirectory = Path.Combine(workspace.WorkDirectory, "pcfree", Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(tempDirectory);
                var identityPath = Path.Combine(tempDirectory, "identity.pem");
                var profilePath = Path.Combine(tempDirectory, "profile.mobileprovision");
                var certPem = PemEncoding.Write("CERTIFICATE", matchedCert);
                File.WriteAllText(identityPath, new string(certPem) + "\n" + keyPem.TrimEnd() + "\n", new UTF8Encoding(false));
                if (!OperatingSystem.IsWindows())
                {
                    try
                    {
                        File.SetUnixFileMode(identityPath, UnixFileMode.UserRead | UnixFileMode.UserWrite);
                    }
                    catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or PlatformNotSupportedException)
                    {
                    }
                }
                File.WriteAllBytes(profilePath, profileBytes);
                identity = new PcFreeSigningIdentity(profile.TeamId, matchedSha, profile.ExpirationDate, expired, ipaPath, identityPath, profilePath, tempDirectory, warnings);
                return new PcFreeIdentityStatus(true, profile.TeamId, matchedSha, profile.ExpirationDate, ipaPath, null, warnings);
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
                lastError = "the temporary signing identity could not be prepared: " + exception.Message;
                continue;
            }
        }
        error = NoIdentityMessage + (lastError is null ? string.Empty : " (" + lastError + ")");
        return new PcFreeIdentityStatus(false, null, null, null, null, error, Array.Empty<string>());
    }

    public static IReadOnlyList<string> SignedIpaCandidates(LauncherWorkspace workspace)
    {
        var results = new List<string>();
        var signedDirectory = Path.Combine(workspace.WorkDirectory, "signed");
        if (Directory.Exists(signedDirectory))
        {
            try
            {
                results.AddRange(Directory.EnumerateFiles(signedDirectory, "*.ipa")
                    .OrderByDescending(File.GetLastWriteTimeUtc)
                    .ThenByDescending(path => path, StringComparer.Ordinal));
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
            }
        }
        return results;
    }

    public static IEnumerable<string> PlumeConfigCandidates(string? explicitDirectory)
    {
        var results = new List<string>();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        void Add(string? directory)
        {
            if (string.IsNullOrWhiteSpace(directory))
            {
                return;
            }
            string full;
            try
            {
                full = Path.GetFullPath(directory!);
            }
            catch (Exception exception) when (exception is ArgumentException or NotSupportedException or PathTooLongException)
            {
                return;
            }
            if (seen.Add(full))
            {
                results.Add(full);
            }
        }
        foreach (var variable in new[] { "THREEDS2APPLE_PLUMEIMPACTOR_CONFIG", "PLUMEIMPACTOR_CONFIG_DIR" })
        {
            var value = Environment.GetEnvironmentVariable(variable);
            if (!string.IsNullOrWhiteSpace(value))
            {
                Add(value);
            }
        }
        Add(explicitDirectory);
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (OperatingSystem.IsWindows())
        {
            Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "PlumeImpactor"));
        }
        else if (OperatingSystem.IsMacOS())
        {
            Add(Path.Combine(home, "Library", "Application Support", "PlumeImpactor"));
            Add(Path.Combine(home, ".config", "PlumeImpactor"));
        }
        else
        {
            var xdg = Environment.GetEnvironmentVariable("XDG_CONFIG_HOME");
            var configRoot = string.IsNullOrWhiteSpace(xdg) ? Path.Combine(home, ".config") : xdg!;
            Add(Path.Combine(configRoot, "PlumeImpactor"));
        }
        Add(Path.Combine(home, ".config", "PlumeImpactor"));
        return results;
    }

    private static bool FindKeyPem(string teamId, string? explicitDirectory, out string keyPem, out string keyPath, out string? error)
    {
        keyPem = string.Empty;
        keyPath = string.Empty;
        error = null;
        foreach (var configRoot in PlumeConfigCandidates(explicitDirectory))
        {
            var teamKey = Path.Combine(configRoot, "keys", teamId, "key.pem");
            if (File.Exists(teamKey))
            {
                try
                {
                    keyPem = File.ReadAllText(teamKey);
                    keyPath = teamKey;
                    return true;
                }
                catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
                {
                    error = "the plumesign key could not be read: " + exception.Message;
                    return false;
                }
            }
            var keysRoot = Path.Combine(configRoot, "keys");
            if (!Directory.Exists(keysRoot))
            {
                continue;
            }
            try
            {
                foreach (var candidate in Directory.EnumerateFiles(keysRoot, "key.pem", SearchOption.AllDirectories))
                {
                    keyPem = File.ReadAllText(candidate);
                    keyPath = candidate;
                    return true;
                }
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
            }
        }
        error = "the plumesign key store has no key.pem for team " + teamId
                + " (looked in " + string.Join(", ", PlumeConfigCandidates(explicitDirectory).Take(4)) + ")";
        return false;
    }

    private static bool CertificateMatchesKey(byte[] certDer, string keyPem)
    {
        try
        {
            using var certificate = X509CertificateLoader.LoadCertificate(certDer);
            using var rsa = RSA.Create();
            rsa.ImportFromPem(keyPem);
            var certKey = certificate.GetRSAPublicKey();
            if (certKey is null)
            {
                return false;
            }
            return certKey.ExportSubjectPublicKeyInfo().AsSpan().SequenceEqual(rsa.ExportSubjectPublicKeyInfo());
        }
        catch (Exception exception) when (exception is CryptographicException or ArgumentException)
        {
            return false;
        }
    }
}

/// <summary>
/// Offline GamePack signer for the PC-free export: wraps the unsigned GamePack in
/// a minimal .framework bundle, runs the official plumesign CLI with the resolved
/// development identity (no Apple ID / online session) and verifies the result
/// (code signature, CMS certificate, unchanged stored sections).
/// </summary>
public sealed class PcFreePackSigner
{
    private readonly IProcessRunner _runner;
    private readonly string _plumesignPath;

    public PcFreePackSigner(IProcessRunner runner, string plumesignPath)
    {
        _runner = runner;
        _plumesignPath = plumesignPath;
    }

    public string PlumeSignPath => _plumesignPath;

    public async Task<PcFreeSignOutcome> SignAsync(
        string unsignedPackPath,
        string titleId,
        PcFreeSigningIdentity identity,
        string workDirectory,
        Action<string>? log = null,
        CancellationToken cancellationToken = default)
    {
        string? tempDirectory = null;
        try
        {
            if (!File.Exists(unsignedPackPath))
            {
                return new PcFreeSignOutcome(null, "The GamePack to sign does not exist: " + unsignedPackPath, null, null);
            }
            if (!File.Exists(_plumesignPath))
            {
                return new PcFreeSignOutcome(null, "plumesign was not found; reinstall the launcher package.", null, null);
            }
            var unsignedBytes = await File.ReadAllBytesAsync(unsignedPackPath, cancellationToken).ConfigureAwait(false);
            if (!MachOInspector.TryParse(unsignedBytes, out var unsignedImage, out var unsignedError) || unsignedImage is null)
            {
                return new PcFreeSignOutcome(null, "The GamePack is not a valid Mach-O dylib: " + unsignedError, null, null);
            }
            if (unsignedImage.CpuType != MachOInspector.CpuTypeArm64 || unsignedImage.FileType != MachOInspector.FileTypeDylib)
            {
                return new PcFreeSignOutcome(null, "The GamePack is not an arm64 Mach-O dylib.", null, null);
            }
            if (unsignedImage.CodeSignatureOffset is not null)
            {
                return new PcFreeSignOutcome(null,
                    "This GamePack is already signed (imported from a signed package). PC-free export needs the unsigned GamePack; rebuild it or import the unsigned .32a first.",
                    null, null);
            }
            tempDirectory = Path.Combine(workDirectory, Guid.NewGuid().ToString("N"));
            var framework = Path.Combine(tempDirectory, "GamePack.framework");
            Directory.CreateDirectory(framework);
            var frameworkBinary = Path.Combine(framework, "GamePack");
            await File.WriteAllBytesAsync(frameworkBinary, unsignedBytes, cancellationToken).ConfigureAwait(false);
            var infoPlist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                + "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
                + "<plist version=\"1.0\"><dict>\n"
                + "<key>CFBundleIdentifier</key><string>com.kratos.3ds2apple.gamepack." + titleId.ToLowerInvariant() + "</string>\n"
                + "<key>CFBundleName</key><string>GamePack</string>\n"
                + "<key>CFBundleExecutable</key><string>GamePack</string>\n"
                + "<key>CFBundlePackageType</key><string>FMWK</string>\n"
                + "<key>CFBundleShortVersionString</key><string>1.0</string>\n"
                + "<key>CFBundleVersion</key><string>1</string>\n"
                + "<key>MinimumOSVersion</key><string>16.0</string>\n"
                + "</dict></plist>\n";
            await File.WriteAllTextAsync(Path.Combine(framework, "Info.plist"), infoPlist, new UTF8Encoding(false), cancellationToken).ConfigureAwait(false);
            var arguments = new List<string>
            {
                "sign",
                "--package", framework,
                "--pem", identity.IdentityPemPath,
            };
            if (!identity.ProfileExpired && File.Exists(identity.ProfilePath))
            {
                arguments.Add("--provision");
                arguments.Add(identity.ProfilePath);
            }
            log?.Invoke("PC-free export: signing the GamePack offline with team " + identity.TeamId + " (certificate " + identity.CertificateSha256[..12] + "…)");
            var output = new StringBuilder();
            void Emit(string line)
            {
                var safe = MaskEmail(Privacy.SanitizeLogLine(line));
                output.AppendLine(safe);
                log?.Invoke("pc-free sign: " + safe);
            }
            var process = await _runner.RunAsync(
                new ProcessRequest(
                    _plumesignPath,
                    arguments,
                    WorkingDirectory: tempDirectory,
                    Environment: new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase) { ["RUST_LOG"] = "info" },
                    Timeout: TimeSpan.FromMinutes(10)),
                onStdOutLine: Emit,
                onStdErrLine: Emit,
                cancellationToken: cancellationToken).ConfigureAwait(false);
            var signLog = output.ToString();
            if (!process.Ok)
            {
                var tail = FirstLines(process.StdErr, process.StdOut, 6);
                return new PcFreeSignOutcome(null,
                    "plumesign could not sign the GamePack offline" + (process.TimedOut ? " (timed out)" : " (exit " + process.ExitCode + ")")
                    + (tail.Length > 0 ? ": " + tail : string.Empty), signLog, tempDirectory);
            }
            if (!File.Exists(frameworkBinary))
            {
                return new PcFreeSignOutcome(null, "plumesign reported success but the signed GamePack is missing.", signLog, tempDirectory);
            }
            var signedBytes = await File.ReadAllBytesAsync(frameworkBinary, cancellationToken).ConfigureAwait(false);
            if (!MachOInspector.TryParse(signedBytes, out var signedImage, out var signedError) || signedImage is null)
            {
                return new PcFreeSignOutcome(null, "The signed GamePack is not a valid Mach-O dylib: " + signedError, signLog, tempDirectory);
            }
            if (signedImage.CpuType != MachOInspector.CpuTypeArm64 || signedImage.FileType != MachOInspector.FileTypeDylib)
            {
                return new PcFreeSignOutcome(null, "The signed GamePack is not an arm64 Mach-O dylib.", signLog, tempDirectory);
            }
            if (signedImage.CodeSignatureOffset is null)
            {
                return new PcFreeSignOutcome(null, "The GamePack signature was not embedded (LC_CODE_SIGNATURE missing).", signLog, tempDirectory);
            }
            if (!MachOInspector.TryCompareStoredSections(unsignedBytes, unsignedImage, signedBytes, signedImage, out var sectionError))
            {
                return new PcFreeSignOutcome(null, sectionError ?? "The signed GamePack changed its stored sections.", signLog, tempDirectory);
            }
            if (!MachOInspector.TryExtractCodeSignatureCertificates(signedBytes, signedImage, out var certificates, out var certError))
            {
                return new PcFreeSignOutcome(null, "The GamePack signature could not be verified: " + (certError ?? "unknown error"), signLog, tempDirectory);
            }
            var certMatch = certificates.Any(cert => string.Equals(
                Convert.ToHexString(SHA256.HashData(cert)), identity.CertificateSha256, StringComparison.OrdinalIgnoreCase));
            if (!certMatch)
            {
                return new PcFreeSignOutcome(null,
                    "The GamePack signature certificate does not match the resolved signing identity (" + identity.CertificateSha256[..12] + "…).",
                    signLog, tempDirectory);
            }
            var signedPath = Path.Combine(tempDirectory, "GamePack-" + titleId.ToUpperInvariant() + ".dylib");
            await File.WriteAllBytesAsync(signedPath, signedBytes, cancellationToken).ConfigureAwait(false);
            var signed = new PcFreeSignedPack(
                signedPath,
                signedBytes.LongLength,
                Convert.ToHexString(SHA256.HashData(signedBytes)).ToLowerInvariant(),
                unsignedBytes.LongLength,
                Convert.ToHexString(SHA256.HashData(unsignedBytes)).ToLowerInvariant());
            return new PcFreeSignOutcome(signed, null, signLog, tempDirectory);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or InvalidOperationException or System.ComponentModel.Win32Exception or OperationCanceledException)
        {
            return new PcFreeSignOutcome(null, "The GamePack could not be signed: " + exception.Message, null, tempDirectory);
        }
    }

    private static string FirstLines(string stderr, string stdout, int count)
    {
        var lines = (stderr + "\n" + stdout).Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Where(line => !line.StartsWith("[", StringComparison.Ordinal) || line.Contains("Error", StringComparison.OrdinalIgnoreCase))
            .ToList();
        return string.Join(" | ", lines.TakeLast(count));
    }

    // plumesign logs the signing certificate subject; keep the Apple ID e-mail out of
    // the launcher log, evidence and diagnostics (the certificate hashes are enough).
    private static string MaskEmail(string line) =>
        Regex.Replace(line, "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<email>");
}

internal static class PcFreeDirectoryCleanup
{
    public static void DeleteQuietly(string? directory)
    {
        if (string.IsNullOrWhiteSpace(directory))
        {
            return;
        }
        try
        {
            if (Directory.Exists(directory))
            {
                Directory.Delete(directory, recursive: true);
            }
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
        }
    }
}
