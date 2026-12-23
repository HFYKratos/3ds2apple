using System.Text;
using ThreeDsTwoApple.Launcher.Core.Cheats;
using ThreeDsTwoApple.Launcher.Core.Deploy;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>Launcher cheat import: 0.6.6 parity with app CheatDocument/runtime: naming, canonical Citra/Azahar text, limits and archive storage.</summary>
public sealed class LauncherCheatTests
{
    private const string Title = "0004000000197100";
    private const string EnglishName = "MONSTER HUNTER XX";

    private const string Sample = """
        * Example codes-Asuna
        [60fps]
        0088E584 EDD61A0C
        60D3A040 00000000
        B0D3A040 00000000
        006A34A0 42700000
        D2000000 00000000

        [Anti-aliasing off]
        *citra_enabled
        60D3A040 00000000
        B0D3A040 00000000
        DC000000 FFFA8470
        00000000 008F432A
        D2000000 00000000
        """;

    private static string Canonical(params string[][] sections) =>
        sections.Length == 0 ? string.Empty : string.Join("\n\n", sections.Select(section => string.Join("\n", section))) + "\n\n";

    private static string SampleCanonical => Canonical(
        new[] { "[60fps]", "0088E584 EDD61A0C", "60D3A040 00000000", "B0D3A040 00000000", "006A34A0 42700000", "D2000000 00000000" },
        new[] { "[Anti-aliasing off]", "*citra_enabled", "60D3A040 00000000", "B0D3A040 00000000", "DC000000 FFFA8470", "00000000 008F432A", "D2000000 00000000" });

    [Fact]
    public void ImportsValidFileIntoTitleIdAndEnglishNameFolder()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample);

        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);

        Assert.Equal(Title, stored.TitleId);
        Assert.Equal(Title + ".txt", stored.FileName);
        Assert.Contains(Title + " - " + EnglishName, stored.FolderPath);
        Assert.EndsWith(Title + ".txt", stored.FilePath);
        Assert.Contains(Title + " - " + EnglishName, stored.FilePath);
        Assert.Equal(2, stored.CheatCount);
        Assert.Equal(10, stored.CodeLines);
        Assert.Equal(0, stored.InvalidLines);
        Assert.True(File.Exists(stored.FilePath));
        Assert.NotNull(CheatService.Find(temp.Path, Title.ToLowerInvariant()));
    }

    [Fact]
    public void ImportWritesCanonicalTextWithTrailingBlankLine()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample.Replace("\n", "\r\n"));

        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);

        var written = File.ReadAllText(stored.FilePath);
        Assert.Equal(SampleCanonical, written);
        Assert.DoesNotContain("\r", written);
        Assert.EndsWith("\n\n", written);
        Assert.Equal(SampleCanonical, CheatService.ValidateSource(stored.FilePath, Title).Text);
    }

    [Fact]
    public void RejectsFileNameThatDoesNotMatchTheCardTitleId()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, "0004000000000001.txt", Sample);

        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(source, Title));
        Assert.Equal("cheat_title_mismatch", error.Code);
        Assert.Contains(Title, error.Message);
    }

    [Theory]
    [InlineData("0004000000197100.dat")]
    [InlineData("not-a-title.txt")]
    [InlineData("000400000019710.txt")]
    [InlineData("00040000001971000.txt")]
    public void RejectsMalformedFileNames(string fileName)
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, fileName, Sample);

        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(source, Title));
        Assert.Equal("cheat_filename_invalid", error.Code);
    }

    [Fact]
    public void AcceptsLowercaseTitleIdMappingToTheCard()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title.ToLowerInvariant() + ".txt", Sample);

        var document = CheatService.ValidateSource(source, Title);
        Assert.Equal(2, document.CheatCount);
    }

    [Theory]
    [InlineData("")]
    [InlineData("* only a comment\n")]
    [InlineData("[empty name section]\n")]
    [InlineData("[empty name section]\n*note\n")]
    [InlineData("[]\n")]
    public void AcceptsEmptyOrNoCheatFilesAsZeroCheats(string text)
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);
        Assert.Equal(0, document.CheatCount);
        Assert.Equal(string.Empty, document.Text);

        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: true);
        Assert.Equal(0, stored.CheatCount);
        Assert.Equal(0, stored.CodeLines);
        Assert.Equal(0, stored.InvalidLines);
        Assert.Equal(0, stored.Bytes);
        Assert.Equal(string.Empty, File.ReadAllText(stored.FilePath));
    }

    [Fact]
    public void KeepsInvalidLinesAndCountsThem()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", "[mixed]\n0012345 00000001\n00123456 00000002\n// note\n# hash\n");

        var document = CheatService.ValidateSource(source, Title);

        var entry = Assert.Single(document.Entries);
        Assert.Equal("mixed", entry.Name);
        Assert.False(entry.Enabled);
        Assert.Equal(1, entry.CodeLines);
        Assert.Equal(3, entry.InvalidLines);
        Assert.Equal(4, entry.LineCount);
        Assert.Equal(0, entry.NoteLines);
        Assert.Equal(1, document.CodeLines);
        Assert.Equal(3, document.InvalidLines);
        Assert.Equal(Canonical(new[] { "[mixed]", "0012345 00000001", "00123456 00000002", "// note", "# hash" }), document.Text);
    }

    [Fact]
    public void PreHeaderLinesFormInitialUnnamedSection()
    {
        using var temp = new TempDir();
        var text = "*pre note\n0012345 00000001\n[after]\n00123456 00000002\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        Assert.Equal(2, document.CheatCount);
        Assert.Equal(string.Empty, document.Entries[0].Name);
        Assert.Equal(1, document.Entries[0].NoteLines);
        Assert.Equal(0, document.Entries[0].CodeLines);
        Assert.Equal(1, document.Entries[0].InvalidLines);
        Assert.Equal("after", document.Entries[1].Name);
        Assert.Equal(1, document.Entries[1].CodeLines);
        Assert.Equal(Canonical(
            new[] { "[]", "*pre note", "0012345 00000001" },
            new[] { "[after]", "00123456 00000002" }), document.Text);
    }

    [Fact]
    public void PreHeaderNotesWithoutLinesAreDroppedOnHeader()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", "*pre note\n*citra_enabled\n[after]\n00123456 00000002\n");

        var document = CheatService.ValidateSource(source, Title);

        var entry = Assert.Single(document.Entries);
        Assert.Equal("after", entry.Name);
        Assert.False(entry.Enabled);
        Assert.Equal(0, entry.NoteLines);
        Assert.Equal(Canonical(new[] { "[after]", "00123456 00000002" }), document.Text);
    }

    [Fact]
    public void AcceptsUnclosedEmptyAndUnicodeSectionNames()
    {
        using var temp = new TempDir();
        var text = "[abc\n00123456 00000001\n[]\n00123456 00000002\n[中文]\n00123456 00000003\n[é\n00123456 00000004\n[😀]\n00123456 00000005\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        Assert.Equal(5, document.CheatCount);
        Assert.Equal(new[] { "ab", "", "中文", "", "😀" }, document.Entries.Select(entry => entry.Name).ToArray());
        Assert.All(document.Entries, entry => Assert.Equal(1, entry.CodeLines));
        Assert.Equal(Canonical(
            new[] { "[ab]", "00123456 00000001" },
            new[] { "[]", "00123456 00000002" },
            new[] { "[中文]", "00123456 00000003" },
            new[] { "[]", "00123456 00000004" },
            new[] { "[😀]", "00123456 00000005" }), document.Text);
    }

    [Fact]
    public void EnabledMarkerIsExactAndOtherStarLinesAreNotes()
    {
        using var temp = new TempDir();
        var text = "[a]\n*citra_enabled\n*by someone\n**x\n*Citra_enabled\n00123456 00000001\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        var entry = Assert.Single(document.Entries);
        Assert.True(entry.Enabled);
        Assert.Equal(3, entry.NoteLines);
        Assert.Equal(1, entry.CodeLines);
        Assert.Equal(Canonical(new[] { "[a]", "*citra_enabled", "*by someone", "**x", "*Citra_enabled", "00123456 00000001" }), document.Text);
    }

    [Fact]
    public void SectionWithoutLinesIsDroppedAndEnabledDoesNotLeak()
    {
        using var temp = new TempDir();
        var text = "[empty]\n*citra_enabled\n*note\n[a]\n*citra_enabled\n00123456 00000001\n[b]\n00123456 00000002\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        Assert.Equal(2, document.CheatCount);
        Assert.Equal("a", document.Entries[0].Name);
        Assert.True(document.Entries[0].Enabled);
        Assert.Equal("b", document.Entries[1].Name);
        Assert.False(document.Entries[1].Enabled);
        Assert.Equal(0, document.Entries[1].NoteLines);
        Assert.Equal(Canonical(
            new[] { "[a]", "*citra_enabled", "00123456 00000001" },
            new[] { "[b]", "00123456 00000002" }), document.Text);
    }

    [Fact]
    public void CodeLinesAreExactly17AsciiCharsWithAnySeparator()
    {
        using var temp = new TempDir();
        var valid = new[]
        {
            "00123456 00000001",
            "abcdef01 89abcdef",
            "00123456\t00000001",
            "00123456X00000001",
            "00123456 00000001",
        };
        var invalid = new[]
        {
            "00123456  00000001",
            "0012345 000000001",
            "0012345 00000001",
            "00123456 0000000G",
            "0012345Z 00000001",
            "00123456 00000001 00000002",
            "0012345é 00000001",
        };
        var text = "[t]\n" + string.Join("\n", valid.Concat(invalid)) + "\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        var entry = Assert.Single(document.Entries);
        Assert.Equal(5, entry.CodeLines);
        Assert.Equal(7, entry.InvalidLines);
        Assert.Equal(12, entry.LineCount);
        Assert.Equal(Canonical(
            new[] { "[t]", "00123456 00000001", "abcdef01 89abcdef", "00123456 00000001", "00123456 00000001", "00123456 00000001" }
                .Concat(invalid).ToArray()), document.Text);
    }

    [Fact]
    public void SplitsOnlyOnLfAndTrimsEachLine()
    {
        using var temp = new TempDir();
        var text = "  [a]  \r\n\t00123456 00000001\r\n00123456\u000B00000001\n\u000B00123456 00000001\n";
        var source = WriteSource(temp.Path, Title + ".txt", text);

        var document = CheatService.ValidateSource(source, Title);

        var entry = Assert.Single(document.Entries);
        Assert.Equal("a", entry.Name);
        Assert.Equal(3, entry.CodeLines);
        Assert.Equal(0, entry.InvalidLines);
        Assert.Equal(Canonical(new[] { "[a]", "00123456 00000001", "00123456 00000001", "00123456 00000001" }), document.Text);
    }

    [Fact]
    public void StripsOneLeadingBomAndAllNuls()
    {
        using var temp = new TempDir();
        var withBom = new byte[] { 0xEF, 0xBB, 0xBF }.Concat(Encoding.UTF8.GetBytes("[a]\n00123456 00000001\n")).ToArray();
        var source = WriteSource(temp.Path, Title + ".txt", string.Empty);
        File.WriteAllBytes(source, withBom);

        var document = CheatService.ValidateSource(source, Title);
        var entry = Assert.Single(document.Entries);
        Assert.Equal("a", entry.Name);
        Assert.Equal(1, entry.CodeLines);
        Assert.Equal(Canonical(new[] { "[a]", "00123456 00000001" }), document.Text);

        var nulText = "[a]\0\n0012345\0 00000001\n00123456 00000002\n";
        var nulSource = WriteSource(temp.Path, "nul", nulText);
        var nulDocument = CheatService.ValidateSource(Relocate(nulSource, Title), Title);
        var nulEntry = Assert.Single(nulDocument.Entries);
        Assert.Equal("a", nulEntry.Name);
        Assert.Equal(1, nulEntry.CodeLines);
        Assert.Equal(1, nulEntry.InvalidLines);
    }

    [Fact]
    public void RejectsNonUtf8Bytes()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", string.Empty);
        File.WriteAllBytes(source, new byte[] { 0x5B, 0x61, 0x5D, 0x0A, 0xFF, 0xFE, 0x0A });

        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(source, Title));
        Assert.Equal("cheat_not_utf8", error.Code);
    }

    [Fact]
    public void Accepts128CheatsAndRejects129()
    {
        using var temp = new TempDir();
        static string Build(int count) => string.Concat(Enumerable.Range(0, count).Select(index => "[cheat " + index + "]\n00123456 00000001\n"));

        var okSource = WriteSource(temp.Path, "1234567890ABCDEF.txt", Build(CheatService.MaxCheats));
        Assert.Equal(128, CheatService.ValidateSource(okSource, "1234567890ABCDEF").CheatCount);

        var badSource = WriteSource(temp.Path, Title + ".txt", Build(CheatService.MaxCheats + 1));
        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(badSource, Title));
        Assert.Equal("cheat_too_many_cheats", error.Code);
    }

    [Fact]
    public void Accepts1024LinesInOneCheatAndRejects1025IncludingInvalidLines()
    {
        using var temp = new TempDir();
        static string Build(int lines, int invalid) => "[long]\n" + string.Concat(Enumerable.Repeat("00123456 00000001\n", lines)) + string.Concat(Enumerable.Repeat("not a code line\n", invalid));

        var okSource = WriteSource(temp.Path, "1234567890ABCDEF.txt", Build(1024, 0));
        Assert.Equal(1024, CheatService.ValidateSource(okSource, "1234567890ABCDEF").CodeLines);

        var okMixed = WriteSource(temp.Path, "1234567890ABCDE0.txt", Build(1023, 1));
        var mixed = CheatService.ValidateSource(okMixed, "1234567890ABCDE0");
        Assert.Equal(1, mixed.InvalidLines);
        Assert.Equal(1024, mixed.LineCount);

        var badInvalid = WriteSource(temp.Path, Title + ".txt", Build(1024, 1));
        var errorInvalid = Assert.Throws<CheatException>(() => CheatService.ValidateSource(badInvalid, Title));
        Assert.Equal("cheat_too_many_lines", errorInvalid.Code);

        var badCode = WriteSource(temp.Path, Title + ".txt", Build(1025, 0));
        var errorCode = Assert.Throws<CheatException>(() => CheatService.ValidateSource(badCode, Title));
        Assert.Equal("cheat_too_many_lines", errorCode.Code);
    }

    [Fact]
    public void RejectsRawFileLargerThan256KiBAndAllowedWhitespaceBoundary()
    {
        using var temp = new TempDir();
        var tooLarge = WriteSource(temp.Path, Title + ".txt", new string('x', CheatService.MaxFileBytes + 1));
        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(tooLarge, Title));
        Assert.Equal("cheat_file_too_large", error.Code);

        var boundary = WriteSource(temp.Path, "1234567890ABCDEF.txt", new string(' ', CheatService.MaxFileBytes));
        var document = CheatService.ValidateSource(boundary, "1234567890ABCDEF");
        Assert.Equal(0, document.CheatCount);
        Assert.Equal(string.Empty, document.Text);
    }

    [Fact]
    public void RejectsCanonicalExpansionPast256KiB()
    {
        using var temp = new TempDir();
        // Raw (no blank lines between 128 sections) is just under 256 KiB; canonical adds one blank line per section.
        var invalidLine = "//" + new string('x', 2038);
        var sections = Enumerable.Range(0, 128).Select(index => "[s" + index.ToString("D3") + "]\n" + invalidLine).ToArray();
        var raw = string.Join("\n", sections);
        Assert.Equal(262143, Encoding.UTF8.GetByteCount(raw));
        var source = WriteSource(temp.Path, Title + ".txt", raw);

        var error = Assert.Throws<CheatException>(() => CheatService.ValidateSource(source, Title));
        Assert.Equal("cheat_file_too_large", error.Code);
    }

    [Fact]
    public void DoesNotOverwriteAnImportedFileWithoutPermission()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample);
        CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);

        var error = Assert.Throws<CheatException>(() => CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false));
        Assert.Equal("cheat_already_imported", error.Code);
    }

    [Fact]
    public void OverwriteReplacesTheFileAndOldDisplayNameFolder()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample);
        var first = CheatService.Import(temp.Path, Title, "Old English Name", source, overwrite: false);

        var replacement = "[replacement]\n00123456 00000001\n";
        var source2 = WriteSource(temp.Path, Title + ".txt", replacement);
        var second = CheatService.Import(temp.Path, Title, EnglishName, source2, overwrite: true);

        Assert.False(Directory.Exists(first.FolderPath));
        Assert.True(Directory.Exists(second.FolderPath));
        Assert.Equal(1, second.CheatCount);
        Assert.Equal(1, second.CodeLines);
        Assert.Single(Directory.EnumerateDirectories(CheatService.RootFor(temp.Path), Title + " - *", SearchOption.TopDirectoryOnly));
    }

    [Fact]
    public void RemoveDeletesTheArchiveFolderAndFindReturnsNull()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample);
        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);

        Assert.True(CheatService.Remove(temp.Path, Title));
        Assert.False(Directory.Exists(stored.FolderPath));
        Assert.Null(CheatService.Find(temp.Path, Title));
        Assert.False(CheatService.Remove(temp.Path, Title));
    }

    [Fact]
    public void FindIsDefensiveOnCorruptArchiveFile()
    {
        using var temp = new TempDir();
        var source = WriteSource(temp.Path, Title + ".txt", Sample);
        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);
        File.WriteAllBytes(stored.FilePath, new byte[] { 0xFF, 0xFE, 0xFD });

        var found = CheatService.Find(temp.Path, Title);
        Assert.NotNull(found);
        Assert.Equal(0, found!.CheatCount);
        Assert.Equal(0, found.CodeLines);
        Assert.Equal(0, found.InvalidLines);
        Assert.Equal(3, found.Bytes);
    }

    [Fact]
    public async Task PushPlanCarriesTheStoredCheatToDocumentsCheats()
    {
        using var temp = new TempDir();
        var rom = Path.Combine(temp.Path, "Example.cci");
        File.WriteAllBytes(rom, new byte[] { 0x4E, 0x43, 0x53, 0x44, 0, 0, 0, 0 });
        var source = WriteSource(temp.Path, Title + ".txt", Sample);
        var stored = CheatService.Import(temp.Path, Title, EnglishName, source, overwrite: false);

        var plan = await GamePushPlan.CreateAsync(
            Path.Combine(temp.Path, "staging"),
            Title,
            "Example Game",
            "CTR-P-EXMP",
            1,
            packPath: null,
            romPath: rom,
            cheatPath: stored.FilePath);

        Assert.True(plan.HasCheat);
        var cheatFile = Assert.Single(plan.Files, file => file.RemoteName.StartsWith("Cheats/", StringComparison.Ordinal));
        Assert.Equal("Documents/Cheats/" + Title + ".txt", cheatFile.RemotePath(plan.RemoteDirectory));
        Assert.Equal("Cheats/" + Title + ".txt", cheatFile.RemoteName);
        Assert.Equal(stored.Bytes, cheatFile.Bytes);
        Assert.Equal(stored.Sha256, cheatFile.Sha256);
    }

    [Fact]
    public async Task PushPlanWithoutCheatHasNoCheatEntry()
    {
        using var temp = new TempDir();
        var rom = Path.Combine(temp.Path, "Example.cci");
        File.WriteAllBytes(rom, new byte[] { 0x4E, 0x43, 0x53, 0x44, 0, 0, 0, 0 });

        var plan = await GamePushPlan.CreateAsync(
            Path.Combine(temp.Path, "staging"),
            Title,
            "Example Game",
            "CTR-P-EXMP",
            1,
            packPath: null,
            romPath: rom);

        Assert.False(plan.HasCheat);
        Assert.DoesNotContain(plan.Files, file => file.RemoteName.StartsWith("Cheats/", StringComparison.Ordinal));
    }

    [Fact]
    public void FolderNameSanitizesPathCharacters()
    {
        var folder = CheatService.FolderName(Title, "A/B:C*D");
        Assert.Equal(Title + " - A_B_C_D", folder);
        Assert.Equal(Title + " - Game", CheatService.FolderName(Title, "   "));
    }

    private static string Relocate(string path, string titleId)
    {
        var target = Path.Combine(Path.GetDirectoryName(path)!, titleId + ".txt");
        File.Move(path, target, overwrite: true);
        return target;
    }

    private static string WriteSource(string directory, string fileName, string text)
    {
        var path = Path.Combine(directory, fileName);
        File.WriteAllText(path, text);
        return path;
    }
}
