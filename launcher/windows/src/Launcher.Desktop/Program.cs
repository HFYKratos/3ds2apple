// 3ds2apple Windows launcher entry point.
//
// Two modes:
//   (no arguments)   graphical launcher (Avalonia).
//   --self-test      host-side self check without a window: verifies the pinned
//                    Impactor bundle, optional tool CLIs and the device-bridge
//                    contract parser, prints a report and exits non-zero on a
//                    real failure. This is what CI / WSL can run.
//   --ui-smoke       developer/Xvfb smoke run: load the XAML window, render, exit.
using System;
using Avalonia;
using ThreeDsTwoApple.Launcher.Core;

namespace ThreeDsTwoApple.Launcher.App;

internal static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        if (ThreeDsTwoApple.Launcher.Core.Updates.UpdateCli.IsUpdateCommand(args))
        {
            return ThreeDsTwoApple.Launcher.Core.Updates.UpdateCli.Run(args, Console.Out, Console.Error);
        }
        if (ThreeDsTwoApple.Launcher.Core.Tools.V2Cli.IsCommand(args))
        {
            return ThreeDsTwoApple.Launcher.Core.Tools.V2Cli.Run(args, Console.Out, Console.Error);
        }
        if (Array.Exists(args, a => a == "--self-test"))
        {
            return SelfTest.Run(Console.Out, Console.Error);
        }
        if (Array.Exists(args, a => a == "--linux-device-test") || Array.Exists(args, a => a == "--linux-aot-test"))
        {
            return LinuxDeviceTest.RunAsync(args).GetAwaiter().GetResult();
        }
        if (Array.Exists(args, a => a == "--version"))
        {
            Console.WriteLine(LauncherInfo.VersionLine);
            return 0;
        }
        if (Array.Exists(args, a => a == "--ui-smoke"))
        {
            // Surface Avalonia binding/theme warnings on the console during the smoke run.
            System.Diagnostics.Trace.Listeners.Add(new System.Diagnostics.ConsoleTraceListener());
        }
        if (Array.Exists(args, a => a == "--ui-smoke"))
        {
            Console.Out.WriteLine("ui-smoke: starting Avalonia (software=" + (Environment.GetEnvironmentVariable("THREEDS2APPLE_WIN32_SOFTWARE") ?? "0") + ", args=" + string.Join(" ", args) + ")");
            Console.Out.Flush();
        }
        BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
        return 0;
    }

    public static AppBuilder BuildAvaloniaApp()
    {
        var builder = AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .LogToTrace();
        // Dev/VM screenshot escape hatch: force Avalonia's software renderer with the
        // redirection-surface composition. Some GPU-less Windows VMs hang while creating
        // ANGLE/D3D11/WinUIComposition resources before a window appears; the default
        // shipping behaviour is unchanged unless this env var is explicitly set.
        if (Environment.GetEnvironmentVariable("THREEDS2APPLE_WIN32_SOFTWARE") == "1")
        {
            builder = builder.With(new Win32PlatformOptions
            {
                RenderingMode = new[] { Win32RenderingMode.Software },
                CompositionMode = new[] { Win32CompositionMode.RedirectionSurface },
                ShouldRenderOnUIThread = true,
            });
        }
        return builder;
    }
}
