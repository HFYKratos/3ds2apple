// Copyright 2026 S2Arm contributors; ported/adapted from S2Arm pack/selfsign
// (Apache-2.0; see NOTICE / THIRD_PARTY_LICENSES.md §2.9 / tools/pcfree-selfsign/README.md).
using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace ThreeDsTwoApple.Launcher.Core.BuildPipeline;

/// <summary>
/// Offline Apple code signing for a bare arm64 Mach-O dylib with DER entitlements.
/// Ported from S2Arm's selfsign algorithm (pack/selfsign, Apache-2.0; attribution in
/// NOTICE): CodeDirectory v0x20400 / SHA-256 / 16 KiB pages with 7 special slots,
/// identifier = target app bundle id, XML entitlements (slot -5) + DER entitlements
/// (slot -7) carrying only application-identifier and com.apple.developer.team-identifier,
/// a detached CMS SignedData (contentType/signingTime/messageDigest/Apple cdhashes2/
/// cdhashes) chained leaf + WWDR G3 + Apple Root, and rewritten LC_CODE_SIGNATURE /
/// __LINKEDIT. iOS 16 amfid rejects a loose dylib whose CodeDirectory lacks the DER
/// entitlements slot ("missing DER entitlements") and rejects non-main binaries that
/// carry app entitlements, so the minimal pair above is what makes Documents dlopen work.
/// </summary>
public static class PcFreeSelfSigner
{
    private const uint MhMagic64 = 0xFEEDFACF;
    private const uint CpuTypeArm64 = 0x0100000C;
    private const uint MhExecute = 0x2;
    private const uint LcSegment64 = 0x19;
    private const uint LcCodeSignature = 0x1D;
    private const int PageShift = 14;
    private const int Page = 1 << PageShift;
    private const int HeaderSize = 88;
    private const int SpecialSlots = 7;
    private const string WwdrResourceName = "ThreeDsTwoApple.Launcher.Core.PcFreeWWDRG3";
    private const string AppleRootResourceName = "ThreeDsTwoApple.Launcher.Core.PcFreeAppleRootCA";

    private static readonly byte[] OidData = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01 };
    private static readonly byte[] OidSignedData = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02 };
    private static readonly byte[] OidSha256 = { 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01 };
    private static readonly byte[] OidRsa = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01 };
    private static readonly byte[] OidContentType = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x03 };
    private static readonly byte[] OidMessageDigest = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x04 };
    private static readonly byte[] OidSigningTime = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x05 };
    private static readonly byte[] OidAppleCdHashes = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x09, 0x01 };
    private static readonly byte[] OidAppleCdHashes2 = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x09, 0x02 };

    /// <summary>XML (BlobWrapper 0xfade7171) and DER (0xfade7172) entitlements for the app pair.</summary>
    public static (byte[] XmlBlob, byte[] DerBlob) BuildEntitlements(string appId, string teamId)
    {
        const string head = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n";
        var body = "\t<key>application-identifier</key>\n\t<string>" + appId + "</string>\n"
            + "\t<key>com.apple.developer.team-identifier</key>\n\t<string>" + teamId + "</string>\n</dict>\n</plist>\n";
        var xml = Encoding.UTF8.GetBytes(head + body);
        var xmlBlob = new byte[8 + xml.Length];
        WriteUInt32BigEndian(xmlBlob, 0, 0xFADE7171);
        WriteUInt32BigEndian(xmlBlob, 4, (uint)xmlBlob.Length);
        xml.CopyTo(xmlBlob, 8);
        var keyValue = Concat(
            Tlv(0x30, Concat(Tlv(0x0C, Encoding.UTF8.GetBytes("application-identifier")), Tlv(0x0C, Encoding.UTF8.GetBytes(appId)))),
            Tlv(0x30, Concat(Tlv(0x0C, Encoding.UTF8.GetBytes("com.apple.developer.team-identifier")), Tlv(0x0C, Encoding.UTF8.GetBytes(teamId)))));
        var der = Tlv(0x70, Concat(Tlv(0x02, new byte[] { 1 }), Tlv(0xB0, keyValue)));
        var derBlob = new byte[8 + der.Length];
        WriteUInt32BigEndian(derBlob, 0, 0xFADE7172);
        WriteUInt32BigEndian(derBlob, 4, (uint)derBlob.Length);
        der.CopyTo(derBlob, 8);
        return (xmlBlob, derBlob);
    }

    /// <summary>
    /// Re-signs a draft-signed arm64 dylib (it must already carry LC_CODE_SIGNATURE and
    /// a __LINKEDIT segment; a plumesign draft works) with the DER-entitlement shape.
    /// </summary>
    public static bool TrySelfSign(
        byte[] input,
        string bundleId,
        string teamId,
        byte[] leafCertDer,
        string keyPem,
        DateTimeOffset signingTime,
        out byte[] signed,
        out string? error)
    {
        signed = Array.Empty<byte>();
        error = null;
        try
        {
            if (input.Length < 32 || ReadUInt32(input, 0) != MhMagic64 || ReadUInt32(input, 4) != CpuTypeArm64)
            {
                error = "not an arm64 thin Mach-O";
                return false;
            }
            if (string.IsNullOrWhiteSpace(bundleId) || string.IsNullOrWhiteSpace(teamId) || leafCertDer.Length == 0)
            {
                error = "the target app bundle id, team id and leaf certificate are required for self-signing";
                return false;
            }
            uint fileType = ReadUInt32(input, 12);
            uint ncmds = ReadUInt32(input, 16);
            int signatureCmd = -1;
            int linkeditCmd = -1;
            ulong textFileOffset = 0;
            ulong textFileSize = 0;
            int position = 32;
            for (uint i = 0; i < ncmds; i++)
            {
                if (position + 8 > input.Length)
                {
                    error = "Mach-O load commands are truncated";
                    return false;
                }
                uint command = ReadUInt32(input, position);
                uint commandSize = ReadUInt32(input, position + 4);
                if (commandSize < 8 || position + (int)commandSize > input.Length)
                {
                    error = "Mach-O load command size is invalid";
                    return false;
                }
                if (command == LcCodeSignature)
                {
                    signatureCmd = position;
                }
                else if (command == LcSegment64 && commandSize >= 72)
                {
                    var name = Encoding.ASCII.GetString(input, position + 8, 16).TrimEnd('\0');
                    if (name == "__LINKEDIT")
                    {
                        linkeditCmd = position;
                    }
                    else if (name == "__TEXT")
                    {
                        textFileOffset = ReadUInt64(input, position + 40);
                        textFileSize = ReadUInt64(input, position + 48);
                    }
                }
                position += (int)commandSize;
            }
            if (signatureCmd < 0 || linkeditCmd < 0)
            {
                error = "the draft GamePack has no LC_CODE_SIGNATURE / __LINKEDIT segment";
                return false;
            }
            uint limit = ReadUInt32(input, signatureCmd + 8);
            ulong linkeditFileOffset = ReadUInt64(input, linkeditCmd + 40);
            if (limit > input.Length || linkeditFileOffset > limit)
            {
                error = "the draft GamePack signature range is invalid";
                return false;
            }
            var appId = teamId + "." + bundleId;
            var requirements = new byte[] { 0xFA, 0xDE, 0x0C, 0x01, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00 };
            var requirementsHash = SHA256.HashData(requirements);
            var (xmlBlob, derBlob) = BuildEntitlements(appId, teamId);
            var entitlementsHash = SHA256.HashData(xmlBlob);
            var derEntitlementsHash = SHA256.HashData(derBlob);
            string timestamp = signingTime.UtcDateTime.ToString("yyMMddHHmmss'Z'", CultureInfo.InvariantCulture);
            const int blobCount = 5;
            var code = new byte[limit];
            Array.Copy(input, code, limit);
            uint estimate = 0;
            byte[]? codeDirectory = null;
            byte[]? cms = null;
            var chain = LoadChain(leafCertDer);
            for (int pass = 0; pass < 2; pass++)
            {
                if (pass == 1)
                {
                    WriteUInt32(code, signatureCmd + 12, estimate);
                    ulong filesize = limit + (ulong)estimate - linkeditFileOffset;
                    WriteUInt64(code, linkeditCmd + 48, filesize);
                    ulong vmsize = (filesize + Page - 1) & ~((ulong)Page - 1);
                    WriteUInt64(code, linkeditCmd + 32, vmsize);
                }
                codeDirectory = BuildCodeDirectory(code, limit, bundleId, teamId, requirementsHash, entitlementsHash, derEntitlementsHash, textFileOffset, textFileSize, fileType == MhExecute ? 1UL : 0UL);
                using var rsa = RSA.Create();
                rsa.ImportFromPem(ExtractKeyPem(keyPem));
                cms = BuildCms(SHA256.HashData(codeDirectory), rsa, leafCertDer, chain, timestamp);
                uint need = (uint)(12 + blobCount * 8 + codeDirectory.Length + requirements.Length + xmlBlob.Length + derBlob.Length + cms.Length + 8);
                if (pass == 0)
                {
                    estimate = (need + 1024 + 15) & ~15u;
                }
                else if (need > estimate)
                {
                    error = "the signature is larger than its reservation";
                    return false;
                }
            }
            int offset0 = 12 + blobCount * 8;
            int offset1 = offset0 + codeDirectory!.Length;
            int offsetXml = offset1 + requirements.Length;
            int offsetDer = offsetXml + xmlBlob.Length;
            int offsetCms = offsetDer + derBlob.Length;
            using var sb = new MemoryStream();
            WriteBigEndian(sb, 0xFADE0CC0);
            WriteBigEndian(sb, 0);
            WriteBigEndian(sb, (uint)blobCount);
            foreach (var (type, offset) in new[] { (0u, offset0), (2u, offset1), (5u, offsetXml), (7u, offsetDer), (0x10000u, offsetCms) })
            {
                WriteBigEndian(sb, type);
                WriteBigEndian(sb, (uint)offset);
            }
            sb.Write(codeDirectory);
            sb.Write(requirements);
            sb.Write(xmlBlob);
            sb.Write(derBlob);
            WriteBigEndian(sb, 0xFADE0B01);
            WriteBigEndian(sb, (uint)(cms!.Length + 8));
            sb.Write(cms);
            if (sb.Length > estimate)
            {
                error = "the SuperBlob is larger than its reservation";
                return false;
            }
            var superBlob = sb.ToArray();
            WriteUInt32BigEndian(superBlob, 4, (uint)superBlob.Length);
            var output = new byte[limit + estimate];
            Array.Copy(code, output, limit);
            Array.Copy(superBlob, 0, output, limit, superBlob.Length);
            signed = output;
            return true;
        }
        catch (Exception exception) when (exception is CryptographicException or ArgumentException or InvalidOperationException or FormatException)
        {
            error = "the GamePack could not be re-signed: " + exception.Message;
            return false;
        }
    }

    private static byte[] BuildCodeDirectory(byte[] code, uint limit, string identifier, string team, byte[] requirementsHash, byte[] entitlementsHash, byte[] derEntitlementsHash, ulong execBase, ulong execLimit, ulong execFlags)
    {
        uint pageCount = (limit + Page - 1) / Page;
        int identifierLength = Encoding.UTF8.GetByteCount(identifier) + 1;
        int teamLength = Encoding.UTF8.GetByteCount(team) + 1;
        int hashOffset = HeaderSize + identifierLength + teamLength + SpecialSlots * 32;
        int total = hashOffset + (int)pageCount * 32;
        var directory = new byte[total];
        WriteUInt32BigEndian(directory, 0, 0xFADE0C02);
        WriteUInt32BigEndian(directory, 4, (uint)total);
        WriteUInt32BigEndian(directory, 8, 0x20400);
        WriteUInt32BigEndian(directory, 12, 0);
        WriteUInt32BigEndian(directory, 16, (uint)hashOffset);
        WriteUInt32BigEndian(directory, 20, HeaderSize);
        WriteUInt32BigEndian(directory, 24, SpecialSlots);
        WriteUInt32BigEndian(directory, 28, pageCount);
        WriteUInt32BigEndian(directory, 32, limit);
        directory[36] = 32;
        directory[37] = 2;
        directory[38] = 0;
        directory[39] = PageShift;
        WriteUInt32BigEndian(directory, 48, (uint)(HeaderSize + identifierLength));
        WriteUInt64BigEndian(directory, 64, execBase);
        WriteUInt64BigEndian(directory, 72, execLimit);
        WriteUInt64BigEndian(directory, 80, execFlags);
        var identifierBytes = Encoding.UTF8.GetBytes(identifier);
        var teamBytes = Encoding.UTF8.GetBytes(team);
        identifierBytes.CopyTo(directory, HeaderSize);
        teamBytes.CopyTo(directory, HeaderSize + identifierLength);
        requirementsHash.CopyTo(directory, hashOffset - 2 * 32);
        entitlementsHash.CopyTo(directory, hashOffset - 5 * 32);
        derEntitlementsHash.CopyTo(directory, hashOffset - 7 * 32);
        for (int page = 0; page < pageCount; page++)
        {
            int start = page << PageShift;
            int length = Math.Min(Page, (int)limit - start);
            SHA256.HashData(code.AsSpan(start, length)).CopyTo(directory, hashOffset + page * 32);
        }
        return directory;
    }

    private static byte[] BuildCms(byte[] codeDirectoryHash, RSA rsa, byte[] leafCertDer, byte[] chain, string timestamp)
    {
        var signedAttributes = BuildSignedAttributes(codeDirectoryHash, timestamp);
        var signature = rsa.SignData(signedAttributes, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        if (!TryGetCertificateIssuerSerial(leafCertDer, out var issuerSerial, out var error))
        {
            throw new FormatException(error ?? "the leaf certificate could not be parsed");
        }
        var signed = (byte[])signedAttributes.Clone();
        signed[0] = 0xA0;
        var signerInfo = Tlv(0x30, Concat(
            Tlv(0x02, new byte[] { 1 }),
            issuerSerial!,
            AlgorithmSha256(),
            signed,
            Tlv(0x30, Concat(Oid(OidRsa), Tlv(0x05, Array.Empty<byte>()))),
            Tlv(0x04, signature)));
        var signedData = Concat(
            Tlv(0x02, new byte[] { 1 }),
            Tlv(0x31, AlgorithmSha256()),
            Tlv(0x30, Oid(OidData)),
            Tlv(0xA0, chain),
            Tlv(0x31, signerInfo));
        return Tlv(0x30, Concat(Oid(OidSignedData), Tlv(0xA0, Tlv(0x30, signedData))));
    }

    private static byte[] BuildSignedAttributes(byte[] codeDirectoryHash, string timestamp)
    {
        static byte[] Attribute(byte[] oid, byte[] value) => Tlv(0x30, Concat(Oid(oid), Tlv(0x31, value)));
        var all = new List<byte>();
        all.AddRange(Attribute(OidContentType, Oid(OidData)));
        all.AddRange(Attribute(OidSigningTime, Tlv(0x17, Encoding.ASCII.GetBytes(timestamp))));
        all.AddRange(Attribute(OidMessageDigest, Tlv(0x04, codeDirectoryHash)));
        all.AddRange(Attribute(OidAppleCdHashes2, Tlv(0x30, Concat(Oid(OidSha256), Tlv(0x04, codeDirectoryHash)))));
        const string plistHead = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n\t<key>cdhashes</key>\n\t<array>\n\t\t<data>\n\t\t";
        const string plistTail = "\n\t\t</data>\n\t</array>\n</dict>\n</plist>\n";
        var plist = Encoding.UTF8.GetBytes(plistHead + Convert.ToBase64String(codeDirectoryHash, 0, 20) + plistTail);
        all.AddRange(Attribute(OidAppleCdHashes, Tlv(0x04, plist)));
        return Tlv(0x31, all.ToArray());
    }

    private static bool TryGetCertificateIssuerSerial(byte[] certDer, out byte[]? issuerSerial, out string? error)
    {
        issuerSerial = null;
        error = null;
        int position = 0;
        if (!TryReadTlv(certDer, ref position, out int tag, out int contentStart, out int contentEnd) || tag != 0x30)
        {
            error = "the leaf certificate is not a DER sequence";
            return false;
        }
        int inner = contentStart;
        if (!TryReadTlv(certDer, ref inner, out tag, out int tbsStart, out int tbsEnd) || tag != 0x30)
        {
            error = "the leaf certificate has no tbsCertificate";
            return false;
        }
        int cursor = tbsStart;
        if (cursor < tbsEnd && certDer[cursor] == 0xA0)
        {
            if (!TryReadTlv(certDer, ref cursor, out _, out _, out _))
            {
                error = "the leaf certificate version field is invalid";
                return false;
            }
        }
        int serialStart = cursor;
        if (!TryReadTlv(certDer, ref cursor, out tag, out _, out _) || tag != 0x02)
        {
            error = "the leaf certificate serial number is invalid";
            return false;
        }
        int serialLength = cursor - serialStart;
        if (!TryReadTlv(certDer, ref cursor, out tag, out _, out _) || tag != 0x30)
        {
            error = "the leaf certificate signature algorithm is invalid";
            return false;
        }
        int issuerStart = cursor;
        if (!TryReadTlv(certDer, ref cursor, out tag, out _, out _) || tag != 0x30)
        {
            error = "the leaf certificate issuer is invalid";
            return false;
        }
        int issuerLength = cursor - issuerStart;
        var serial = new byte[serialLength];
        Array.Copy(certDer, serialStart, serial, 0, serialLength);
        var issuer = new byte[issuerLength];
        Array.Copy(certDer, issuerStart, issuer, 0, issuerLength);
        issuerSerial = Tlv(0x30, Concat(issuer, serial));
        return true;
    }

    private static bool TryReadTlv(byte[] data, ref int position, out int tag, out int contentStart, out int contentEnd)
    {
        tag = 0;
        contentStart = 0;
        contentEnd = 0;
        if (position < 0 || position + 2 > data.Length)
        {
            return false;
        }
        tag = data[position];
        int lengthByte = data[position + 1];
        int header = 2;
        int length = lengthByte;
        if ((lengthByte & 0x80) != 0)
        {
            int count = lengthByte & 0x7F;
            if (count < 1 || count > 3 || position + 2 + count > data.Length)
            {
                return false;
            }
            length = 0;
            for (int i = 0; i < count; i++)
            {
                length = (length << 8) | data[position + 2 + i];
            }
            header += count;
        }
        if (position + header + length > data.Length)
        {
            return false;
        }
        contentStart = position + header;
        contentEnd = contentStart + length;
        position = contentEnd;
        return true;
    }

    private static byte[] LoadChain(byte[] leafCertDer)
    {
        var assembly = typeof(PcFreeSelfSigner).Assembly;
        using var wwdrStream = assembly.GetManifestResourceStream(WwdrResourceName)
            ?? throw new InvalidOperationException("the embedded WWDR G3 certificate is missing");
        using var rootStream = assembly.GetManifestResourceStream(AppleRootResourceName)
            ?? throw new InvalidOperationException("the embedded Apple Root CA certificate is missing");
        using var buffer = new MemoryStream();
        wwdrStream.CopyTo(buffer);
        rootStream.CopyTo(buffer);
        return Concat(leafCertDer, buffer.ToArray());
    }

    private static string ExtractKeyPem(string pem)
    {
        var match = System.Text.RegularExpressions.Regex.Match(pem, "-----BEGIN (?:RSA )?PRIVATE KEY-----[\\s\\S]*?-----END (?:RSA )?PRIVATE KEY-----");
        if (!match.Success)
        {
            throw new FormatException("the identity PEM has no RSA private key block");
        }
        return match.Value;
    }

    private static byte[] Oid(byte[] oid) => Tlv(0x06, oid);

    private static byte[] AlgorithmSha256() => Tlv(0x30, Concat(Oid(OidSha256), Tlv(0x05, Array.Empty<byte>())));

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

    private static uint ReadUInt32(byte[] data, int offset) =>
        (uint)(data[offset] | (data[offset + 1] << 8) | (data[offset + 2] << 16) | (data[offset + 3] << 24));

    private static ulong ReadUInt64(byte[] data, int offset) =>
        ReadUInt32(data, offset) | ((ulong)ReadUInt32(data, offset + 4) << 32);

    private static void WriteUInt32(byte[] data, int offset, uint value)
    {
        data[offset] = (byte)value;
        data[offset + 1] = (byte)(value >> 8);
        data[offset + 2] = (byte)(value >> 16);
        data[offset + 3] = (byte)(value >> 24);
    }

    private static void WriteUInt64(byte[] data, int offset, ulong value)
    {
        for (int i = 0; i < 8; i++)
        {
            data[offset + i] = (byte)(value >> (8 * i));
        }
    }

    private static void WriteUInt32BigEndian(byte[] data, int offset, uint value)
    {
        data[offset] = (byte)(value >> 24);
        data[offset + 1] = (byte)(value >> 16);
        data[offset + 2] = (byte)(value >> 8);
        data[offset + 3] = (byte)value;
    }

    private static void WriteUInt64BigEndian(byte[] data, int offset, ulong value)
    {
        for (int i = 0; i < 8; i++)
        {
            data[offset + i] = (byte)(value >> (8 * (7 - i)));
        }
    }

    private static void WriteBigEndian(Stream stream, uint value)
    {
        stream.WriteByte((byte)(value >> 24));
        stream.WriteByte((byte)(value >> 16));
        stream.WriteByte((byte)(value >> 8));
        stream.WriteByte((byte)value);
    }
}
