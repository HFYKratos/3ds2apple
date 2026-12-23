using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace ThreeDsTwoApple.Launcher.Core.Cheats;

/// <summary>Stable failure codes for the launcher-side cheat import/storage.</summary>
public sealed class CheatException : Exception
{
    public CheatException(string code, string message) : base(message) => Code = code;

    public string Code { get; }
}

/// <summary>One parsed cheat section (name, on-state, notes and retained lines).</summary>
public sealed record CheatEntryInfo(string Name, bool Enabled, int CodeLines, int InvalidLines, int NoteLines)
{
    /// <summary>Every retained non-note line of the section (runnable codes plus invalid lines).</summary>
    public int LineCount => CodeLines + InvalidLines;
}

/// <summary>A parsed Citra/Azahar cheat document in the runtime canonical text form.</summary>
public sealed record CheatDocument(IReadOnlyList<CheatEntryInfo> Entries, string Text, int RawBytes)
{
    public int CheatCount => Entries.Count;
    public int CodeLines => Entries.Sum(entry => entry.CodeLines);
    public int InvalidLines => Entries.Sum(entry => entry.InvalidLines);
    public int NoteLines => Entries.Sum(entry => entry.NoteLines);
    public int LineCount => Entries.Sum(entry => entry.LineCount);
    public int EnabledCheats => Entries.Count(entry => entry.Enabled);
}

/// <summary>One cheat file stored in the launcher-side archive.</summary>
public sealed record StoredCheat(
    string TitleId,
    string FolderPath,
    string FilePath,
    long Bytes,
    string Sha256,
    int CheatCount,
    int CodeLines,
    int InvalidLines,
    int NoteLines)
{
    public string FileName => Path.GetFileName(FilePath);
}

/// <summary>
/// Launcher-side cheat storage and Citra/Azahar validation. Parsing, normalization
/// and limits mirror the iOS app (CheatDocument) and the runtime (zk_cheats_load):
/// a leading UTF-8 BOM and NULs are dropped, lines split on LF only, every line is
/// trimmed, [name] starts a section (the name is everything between its first and
/// last character), an exact *citra_enabled turns it on, other * lines are notes,
/// and every other non-empty line is kept: a code when it is 17 ASCII chars
/// (8 hex + any one separator char + 8 hex), otherwise an invalid line that the
/// runtime keeps but never runs. Only a section with at least one retained line
/// is kept; lines before the first [name] form an initial unnamed section. The
/// canonical text always writes [name], *citra_enabled, notes, lines and one
/// blank line after each section. Limits: 256 KiB raw/canonical, 128 sections,
/// 1024 retained lines per section.
/// The archive layout is <c>&lt;workspace&gt;/cheats/&lt;TITLEID&gt; - &lt;SMDH English name&gt;/&lt;TITLEID&gt;.txt</c>;
/// the file is pushed to the app as <c>Documents/Cheats/&lt;TITLEID&gt;.txt</c>.
/// Nothing is enabled automatically and no codes are bundled: a file exists only
/// after the user imports their own .txt.
/// </summary>
public static class CheatService
{
    /// <summary>The runtime ABI file limit (256 KiB, raw and canonical).</summary>
    public const int MaxFileBytes = 256 * 1024;
    /// <summary>The runtime ABI cheat count limit (128).</summary>
    public const int MaxCheats = 128;
    /// <summary>The runtime ABI per-cheat retained line limit (1024).</summary>
    public const int MaxLinesPerCheat = 1024;

    private const string EnableMarker = "*citra_enabled";
    private const string InvalidFolderCharacters = "<>:\"/\\|?*";
    private static readonly Regex TitleIdPattern = new("^[0-9A-F]{16}$", RegexOptions.CultureInvariant);

    private sealed class ParsedSection
    {
        public string Name { get; set; } = string.Empty;
        public bool Enabled { get; set; }
        public List<string> Notes { get; } = new();
        public List<string> Lines { get; } = new();
    }

    /// <summary>&lt;workspace&gt;/cheats, next to the pack CLI out/ directory.</summary>
    public static string RootFor(string workspaceRoot) => Path.Combine(workspaceRoot, "cheats");

    public static string NormalizeTitleId(string titleId)
    {
        var normalized = (titleId ?? string.Empty).Trim().ToUpperInvariant();
        if (!TitleIdPattern.IsMatch(normalized))
        {
            throw new CheatException("cheat_title_invalid",
                "A cheat file name must be a 16-digit hexadecimal title ID (got: " + (titleId ?? string.Empty) + ").");
        }
        return normalized;
    }

    public static string FolderName(string titleId, string? englishName)
    {
        var normalized = NormalizeTitleId(titleId);
        var cleaned = SanitizeName(englishName);
        return normalized + " - " + (cleaned.Length == 0 ? "Game" : cleaned);
    }

    public static void ValidateFileName(string sourcePath, string expectedTitleId)
    {
        var expected = NormalizeTitleId(expectedTitleId);
        var fileName = Path.GetFileName(sourcePath);
        if (!fileName.EndsWith(".txt", StringComparison.OrdinalIgnoreCase))
        {
            throw new CheatException("cheat_filename_invalid",
                "Choose a .txt cheat file named after the game title ID (" + expected + ".txt). Got: " + fileName);
        }
        var stem = Path.GetFileNameWithoutExtension(fileName);
        if (!TitleIdPattern.IsMatch(stem.ToUpperInvariant()))
        {
            throw new CheatException("cheat_filename_invalid",
                "The cheat file name must be exactly the 16-digit title ID plus .txt (" + expected + ".txt). Got: " + fileName);
        }
        if (!string.Equals(stem, expected, StringComparison.OrdinalIgnoreCase))
        {
            throw new CheatException("cheat_title_mismatch",
                "This cheat file belongs to " + stem.ToUpperInvariant() + ", but the selected game is " + expected
                + ". Rename the file to " + expected + ".txt or open the matching game card.");
        }
    }

    /// <summary>Read and parse one Citra/Azahar text file (no storage side effects).</summary>
    public static CheatDocument ValidateSource(string sourcePath, string expectedTitleId)
    {
        ValidateFileName(sourcePath, expectedTitleId);
        if (!File.Exists(sourcePath))
        {
            throw new CheatException("cheat_source_missing", "The cheat file does not exist: " + sourcePath);
        }
        byte[] bytes;
        try
        {
            bytes = File.ReadAllBytes(sourcePath);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            throw new CheatException("cheat_source_unreadable", "Could not read the cheat file: " + exception.Message);
        }
        return ParseBytes(bytes, sourcePath);
    }

    /// <summary>Parse and validate raw bytes as UTF-8 Citra/Azahar text.</summary>
    public static CheatDocument ParseBytes(byte[] bytes, string label = "cheat file")
    {
        if (bytes.Length > MaxFileBytes)
        {
            throw TooLarge(bytes.Length);
        }
        string text;
        try
        {
            text = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true).GetString(bytes);
        }
        catch (DecoderFallbackException)
        {
            throw new CheatException("cheat_not_utf8", "The cheat file must be UTF-8 text (" + label + ").");
        }
        return ParseText(text, bytes.Length);
    }

    /// <summary>Parse one text document (rawBytes is the original file size, when known).</summary>
    public static CheatDocument ParseText(string text, int rawBytes = -1)
    {
        if (rawBytes < 0)
        {
            rawBytes = Encoding.UTF8.GetByteCount(text);
        }
        if (rawBytes > MaxFileBytes)
        {
            throw TooLarge(rawBytes);
        }
        // Mirror app CheatDocument and core cheats::parse: drop NULs and one leading BOM,
        // split on LF only (trailing CR is removed by the per-line trim), then trim.
        var cleaned = text.Replace("\0", string.Empty, StringComparison.Ordinal);
        if (cleaned.StartsWith("\uFEFF", StringComparison.Ordinal))
        {
            cleaned = cleaned[1..];
        }
        var sections = new List<ParsedSection>();
        var current = new ParsedSection();
        void Finish()
        {
            if (current.Lines.Count > 0)
            {
                sections.Add(current);
            }
            current = new ParsedSection();
        }
        foreach (var rawLine in cleaned.Split(new[] { "\n" }, StringSplitOptions.None))
        {
            var line = rawLine.Trim();
            var indices = line.StartsWith("[", StringComparison.Ordinal)
                ? StringInfo.ParseCombiningCharacters(line)
                : Array.Empty<int>();
            if (indices.Length >= 2 && string.Equals(line[..indices[1]], "[", StringComparison.Ordinal))
            {
                Finish();
                current.Name = line[indices[1]..indices[^1]];
            }
            else if (line.StartsWith("*", StringComparison.Ordinal))
            {
                if (string.Equals(line, EnableMarker, StringComparison.Ordinal))
                {
                    current.Enabled = true;
                }
                else
                {
                    var noteIndices = StringInfo.ParseCombiningCharacters(line);
                    current.Notes.Add(noteIndices.Length >= 2 ? line[noteIndices[1]..] : string.Empty);
                }
            }
            else if (line.Length > 0)
            {
                current.Lines.Add(line);
            }
        }
        Finish();
        if (sections.Count > MaxCheats)
        {
            throw new CheatException("cheat_too_many_cheats",
                "This file defines " + sections.Count.ToString(CultureInfo.InvariantCulture) + " cheats; this build reads at most "
                + MaxCheats.ToString(CultureInfo.InvariantCulture) + ".");
        }
        var entries = new List<CheatEntryInfo>(sections.Count);
        foreach (var section in sections)
        {
            var codeLines = section.Lines.Count(IsCodeLine);
            if (section.Lines.Count > MaxLinesPerCheat)
            {
                throw new CheatException("cheat_too_many_lines",
                    "The cheat \u201C" + section.Name + "\u201D has " + section.Lines.Count.ToString(CultureInfo.InvariantCulture)
                    + " lines; this build reads at most " + MaxLinesPerCheat.ToString(CultureInfo.InvariantCulture) + ".");
            }
            entries.Add(new CheatEntryInfo(section.Name, section.Enabled, codeLines, section.Lines.Count - codeLines, section.Notes.Count));
        }
        var canonical = BuildCanonicalText(sections);
        var canonicalBytes = Encoding.UTF8.GetByteCount(canonical);
        if (canonicalBytes > MaxFileBytes)
        {
            throw TooLarge(canonicalBytes);
        }
        return new CheatDocument(entries, canonical, rawBytes);
    }

    /// <summary>Copy one parsed cheat file into the archive (canonical text), replacing only when allowed.</summary>
    public static StoredCheat Import(string workspaceRoot, string titleId, string? englishName, string sourcePath, bool overwrite)
    {
        var normalized = NormalizeTitleId(titleId);
        var document = ValidateSource(sourcePath, normalized);
        var existing = Find(workspaceRoot, normalized);
        if (existing is not null && !overwrite)
        {
            throw new CheatException("cheat_already_imported",
                "A cheat file for " + normalized + " is already imported (" + existing.FilePath + "). Replace it?");
        }
        var root = RootFor(workspaceRoot);
        var folder = Path.Combine(root, FolderName(normalized, englishName));
        Directory.CreateDirectory(folder);
        var destination = Path.Combine(folder, normalized + ".txt");
        var temp = Path.Combine(folder, ".import-" + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            File.WriteAllBytes(temp, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false).GetBytes(document.Text));
            File.Move(temp, destination, overwrite: true);
        }
        finally
        {
            if (File.Exists(temp))
            {
                try { File.Delete(temp); } catch (IOException) { }
            }
        }
        // Keep exactly one archive folder per title even when the SMDH English name changed.
        foreach (var oldFolder in FindFolders(workspaceRoot, normalized))
        {
            if (string.Equals(Path.GetFullPath(oldFolder), Path.GetFullPath(folder), StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }
            try { Directory.Delete(oldFolder, recursive: true); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
        return Find(workspaceRoot, normalized) ?? throw new CheatException("cheat_save_failed", "The cheat file was written but could not be read back.");
    }

    /// <summary>Find the stored cheat for one title, if any (archive folder may have an old display name).</summary>
    public static StoredCheat? Find(string workspaceRoot, string titleId)
    {
        var normalized = NormalizeTitleId(titleId);
        foreach (var folder in FindFolders(workspaceRoot, normalized))
        {
            var file = FindFile(folder, normalized);
            if (file is null)
            {
                continue;
            }
            var raw = File.ReadAllBytes(file);
            var sha = Convert.ToHexStringLower(SHA256.HashData(raw));
            var cheatCount = 0;
            var codeLines = 0;
            var invalidLines = 0;
            var noteLines = 0;
            try
            {
                var document = ParseBytes(raw, file);
                cheatCount = document.CheatCount;
                codeLines = document.CodeLines;
                invalidLines = document.InvalidLines;
                noteLines = document.NoteLines;
            }
            catch (CheatException)
            {
                // A manually edited/invalid archive file must not break the card UI.
            }
            return new StoredCheat(normalized, folder, file, raw.LongLength, sha, cheatCount, codeLines, invalidLines, noteLines);
        }
        return null;
    }

    /// <summary>Remove every stored cheat folder for one title.</summary>
    public static bool Remove(string workspaceRoot, string titleId)
    {
        var normalized = NormalizeTitleId(titleId);
        var removed = false;
        foreach (var folder in FindFolders(workspaceRoot, normalized).ToList())
        {
            Directory.Delete(folder, recursive: true);
            removed = true;
        }
        return removed;
    }

    /// <summary>Canonical Citra/Azahar text: [name], enable marker, notes, lines, then a blank line per section.</summary>
    private static string BuildCanonicalText(IEnumerable<ParsedSection> sections)
    {
        var builder = new StringBuilder();
        foreach (var section in sections)
        {
            builder.Append("[").Append(section.Name).Append("]\n");
            if (section.Enabled)
            {
                builder.Append(EnableMarker).Append("\n");
            }
            foreach (var note in section.Notes)
            {
                builder.Append("*").Append(note).Append("\n");
            }
            foreach (var line in section.Lines)
            {
                // Canonical output always uses a single space as the code separator.
                builder.Append(IsCodeLine(line) && line[8] != 0x20 ? line[..8] + " " + line[9..] : line).Append("\n");
            }
            builder.Append("\n");
        }
        return builder.ToString();
    }

    private static CheatException TooLarge(int bytes) => new("cheat_file_too_large",
        "The cheat file is " + bytes.ToString(CultureInfo.InvariantCulture) + " bytes; this build reads at most "
        + (MaxFileBytes / 1024).ToString(CultureInfo.InvariantCulture) + " KiB.");

    /// <summary>17 ASCII chars: 8 hex digits, any one separator char at index 8, 8 hex digits.</summary>
    private static bool IsCodeLine(string line)
    {
        if (line.Length != 17)
        {
            return false;
        }
        for (var index = 0; index < line.Length; index++)
        {
            var character = line[index];
            if (character > 0x7F)
            {
                return false;
            }
            if (index == 8)
            {
                continue;
            }
            var isHex = (character >= 0x30 && character <= 0x39)
                || (character >= 0x41 && character <= 0x46)
                || (character >= 0x61 && character <= 0x66);
            if (!isHex)
            {
                return false;
            }
        }
        return true;
    }

    private static IEnumerable<string> FindFolders(string workspaceRoot, string normalizedTitleId)
    {
        var root = RootFor(workspaceRoot);
        if (!Directory.Exists(root))
        {
            return Array.Empty<string>();
        }
        var prefix = normalizedTitleId + " - ";
        return Directory.EnumerateDirectories(root, "*", SearchOption.TopDirectoryOnly)
            .Where(folder =>
            {
                var name = Path.GetFileName(folder);
                return name.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)
                       || string.Equals(name, normalizedTitleId, StringComparison.OrdinalIgnoreCase);
            })
            .OrderBy(folder => folder, StringComparer.OrdinalIgnoreCase);
    }

    private static string? FindFile(string folder, string normalizedTitleId)
    {
        if (!Directory.Exists(folder))
        {
            return null;
        }
        return Directory.EnumerateFiles(folder, "*.txt", SearchOption.TopDirectoryOnly)
            .FirstOrDefault(file => string.Equals(Path.GetFileNameWithoutExtension(file), normalizedTitleId, StringComparison.OrdinalIgnoreCase));
    }

    private static string SanitizeName(string? name)
    {
        var value = (name ?? string.Empty).Trim();
        var builder = new StringBuilder(value.Length);
        foreach (var character in value)
        {
            builder.Append(InvalidFolderCharacters.Contains(character) || char.IsControl(character) ? '_' : character);
        }
        var cleaned = builder.ToString().Trim(' ', '.');
        if (cleaned.Length > 120)
        {
            cleaned = cleaned[..120].TrimEnd(' ', '.');
        }
        return cleaned;
    }
}
