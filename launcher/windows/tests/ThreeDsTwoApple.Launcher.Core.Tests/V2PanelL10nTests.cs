using ThreeDsTwoApple.Launcher.Core.Localization;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// 0.7.0 v2 minimal panel: every v2.* key exists in English and zh-Hans with
/// matching format placeholders, and the PC-free export copy states unified v4.
/// </summary>
public sealed class V2PanelL10nTests
{
    [Fact]
    public void V2KeysExistInBothLanguagesWithMatchingPlaceholders()
    {
        var en = LanguageCatalog.English.Where(pair => pair.Key.StartsWith("v2.", StringComparison.Ordinal)).ToList();
        var zh = LanguageCatalog.ChineseSimplified.Where(pair => pair.Key.StartsWith("v2.", StringComparison.Ordinal)).ToList();
        Assert.True(en.Count >= 30, "expected the v2 panel keys in English, got " + en.Count);
        Assert.Equal(en.Select(pair => pair.Key).OrderBy(key => key, StringComparer.Ordinal), zh.Select(pair => pair.Key).OrderBy(key => key, StringComparer.Ordinal));
        foreach (var pair in en)
        {
            Assert.False(string.IsNullOrWhiteSpace(pair.Value), "empty English text: " + pair.Key);
            var zhText = LanguageCatalog.ChineseSimplified[pair.Key];
            Assert.False(string.IsNullOrWhiteSpace(zhText), "empty zh-Hans text: " + pair.Key);
            Assert.Equal(
                LanguageCatalog.Placeholders(pair.Value).OrderBy(p => p, StringComparer.Ordinal),
                LanguageCatalog.Placeholders(zhText).OrderBy(p => p, StringComparer.Ordinal));
        }
    }

    [Fact]
    public void PcFreeExportCopyStatesUnifiedV4InBothLanguages()
    {
        foreach (var key in new[] { "library.export.formatPcFree", "library.export.warningsPcFree", "library.pcFree.exported", "library.pcFree.exportedWithPayload", "v2.pcFreeNote" })
        {
            var en = LanguageCatalog.English[key];
            var zh = LanguageCatalog.ChineseSimplified[key];
            Assert.Contains("v4", en, StringComparison.OrdinalIgnoreCase);
            Assert.Contains("v4", zh, StringComparison.OrdinalIgnoreCase);
        }
    }

    [Fact]
    public void V2PanelPromisesNoPasswordOrKeyLogging()
    {
        Assert.Contains("no password or key is logged", LanguageCatalog.English["v2.body"], StringComparison.OrdinalIgnoreCase);
        Assert.Contains("不记录密码或密钥", LanguageCatalog.ChineseSimplified["v2.body"], StringComparison.Ordinal);
    }
}
