using ThreeDsTwoApple.Launcher.Core.Tools;
using Xunit;

namespace ThreeDsTwoApple.Launcher.Core.Tests;

/// <summary>
/// V2 CLI tool resolution (devpush / 3ds2apple-pack): explicit option wins, then
/// the launcher payload layout &lt;BaseDirectory&gt;/Bin/&lt;tool&gt;, then
/// &lt;BaseDirectory&gt;/&lt;tool&gt;, then the bare name on PATH.
/// </summary>
public sealed class V2CliToolResolutionTests
{
    private static string ToolFileName(string tool) => OperatingSystem.IsWindows() ? tool + ".exe" : tool;

    [Fact]
    public void ExplicitOptionWinsOverPayloadLayout()
    {
        using var temp = new TempDir();
        var bin = Directory.CreateDirectory(Path.Combine(temp.Path, "Bin"));
        File.WriteAllText(Path.Combine(bin.FullName, ToolFileName("devpush")), "stub");
        var options = new Dictionary<string, string?> { ["--devpush"] = "/custom/path/devpush" };

        var resolved = V2Cli.ResolveTool(options, "--devpush", "devpush", temp.Path);

        Assert.Equal("/custom/path/devpush", resolved);
    }

    [Fact]
    public void PayloadBinDirectoryIsPreferredOverLauncherDirectory()
    {
        using var temp = new TempDir();
        var bin = Directory.CreateDirectory(Path.Combine(temp.Path, "Bin"));
        var binTool = Path.Combine(bin.FullName, ToolFileName("3ds2apple-pack"));
        File.WriteAllText(binTool, "stub");
        File.WriteAllText(Path.Combine(temp.Path, ToolFileName("3ds2apple-pack")), "stub");

        var resolved = V2Cli.ResolveTool(new Dictionary<string, string?>(), "--pack-cli", "3ds2apple-pack", temp.Path);

        Assert.Equal(binTool, resolved);
    }

    [Fact]
    public void LauncherDirectoryIsUsedWhenBinIsAbsent()
    {
        using var temp = new TempDir();
        var flatTool = Path.Combine(temp.Path, ToolFileName("devpush"));
        File.WriteAllText(flatTool, "stub");

        var resolved = V2Cli.ResolveTool(new Dictionary<string, string?>(), "--devpush", "devpush", temp.Path);

        Assert.Equal(flatTool, resolved);
    }

    [Fact]
    public void BareToolNameIsReturnedWhenNothingExists()
    {
        using var temp = new TempDir();

        var devpush = V2Cli.ResolveTool(new Dictionary<string, string?>(), "--devpush", "devpush", temp.Path);
        var pack = V2Cli.ResolveTool(new Dictionary<string, string?>(), "--pack-cli", "3ds2apple-pack", temp.Path);

        Assert.Equal(ToolFileName("devpush"), devpush);
        Assert.Equal(ToolFileName("3ds2apple-pack"), pack);
    }

    [Fact]
    public void EmptyOptionValueIsTreatedAsUnset()
    {
        using var temp = new TempDir();
        var bin = Directory.CreateDirectory(Path.Combine(temp.Path, "Bin"));
        var binTool = Path.Combine(bin.FullName, ToolFileName("devpush"));
        File.WriteAllText(binTool, "stub");
        var options = new Dictionary<string, string?> { ["--devpush"] = "  " };

        var resolved = V2Cli.ResolveTool(options, "--devpush", "devpush", temp.Path);

        Assert.Equal(binTool, resolved);
    }
}
