using System.Collections.ObjectModel;
using System.IO;
using ThreeDsTwoApple.Launcher.Core;
using ThreeDsTwoApple.Launcher.Core.BuildPipeline;
using ThreeDsTwoApple.Launcher.Core.Deploy;
using ThreeDsTwoApple.Launcher.Core.Localization;
using ThreeDsTwoApple.Launcher.Core.Signing;

namespace ThreeDsTwoApple.Launcher.App.ViewModels;

/// <summary>
/// 0.7.0 v2 minimal panel: Signing Inbox (.p12 push / result / cleanup) and F4b
/// device drafts (list / pull / PC sign + push / confirm + clean Export Here).
/// Uses the same services as the polished CLI; the signing identity comes from
/// PcFreeIdentityLocator (last signed IPA + plumesign key store), never from a
/// user-supplied PEM. The .p12 path, password and key material are never logged.
/// </summary>
public sealed partial class MainViewModel
{
    private const string DefaultV2BundleId = "com.kratos.3ds2apple.Y9G6H5HXCS";
    private string _v2BundleId = DefaultV2BundleId;
    private string _v2P12Path = string.Empty;
    private string _v2SigningStatus = string.Empty;
    private string _v2DraftsStatus = string.Empty;
    private string _v2Status = string.Empty;
    private bool _v2Busy;
    private string? _v2RequestId;
    private string? _v2SelectedDraftTitle;
    private PulledDraft? _v2PulledDraft;
    private string? _v2SignedPath;

    public ObservableCollection<string> V2DraftTitles { get; } = new();

    public AsyncRelayCommand V2PushP12Command { get; private set; } = null!;
    public AsyncRelayCommand V2WaitResultCommand { get; private set; } = null!;
    public AsyncRelayCommand V2CleanupInboxCommand { get; private set; } = null!;
    public AsyncRelayCommand V2RefreshDraftsCommand { get; private set; } = null!;
    public AsyncRelayCommand V2PullDraftCommand { get; private set; } = null!;
    public AsyncRelayCommand V2SignPushDraftCommand { get; private set; } = null!;
    public AsyncRelayCommand V2ConfirmCleanupCommand { get; private set; } = null!;

    /// <summary>Target app bundle id (production suffix by default; editable).</summary>
    public string V2BundleId
    {
        get => _v2BundleId;
        set => SetProperty(ref _v2BundleId, value ?? string.Empty);
    }

    /// <summary>Signing Inbox push/wait/cleanup status (no path/hash/password).</summary>
    public string V2SigningStatus
    {
        get => _v2SigningStatus;
        private set => SetProperty(ref _v2SigningStatus, value);
    }

    /// <summary>F4b draft list/pull/sign/push/confirm status (no key material).</summary>
    public string V2DraftsStatus
    {
        get => _v2DraftsStatus;
        private set => SetProperty(ref _v2DraftsStatus, value);
    }

    /// <summary>Last error/working line for the whole v2 panel.</summary>
    public string V2Status
    {
        get => _v2Status;
        private set => SetProperty(ref _v2Status, value);
    }

    public bool V2Busy => _v2Busy;

    /// <summary>Selected draft title id; populated by "List drafts" and editable.</summary>
    public string? V2SelectedDraftTitle
    {
        get => _v2SelectedDraftTitle;
        set => SetProperty(ref _v2SelectedDraftTitle, value);
    }

    /// <summary>Display name only (never the full .p12 path).</summary>
    public string V2P12FileLine => string.IsNullOrWhiteSpace(_v2P12Path)
        ? Loc.T("v2.p12None")
        : Loc.T("v2.p12Chosen", Path.GetFileName(_v2P12Path));

    private void InitializeV2()
    {
        _v2Status = Loc.T("v2.status.idle");
        _v2SigningStatus = Loc.T("v2.status.idle");
        _v2DraftsStatus = Loc.T("v2.status.idle");
        V2PushP12Command = new AsyncRelayCommand(() => V2PushP12Async(), () => !_v2Busy, OnV2Error);
        V2WaitResultCommand = new AsyncRelayCommand(() => V2WaitResultAsync(), () => !_v2Busy, OnV2Error);
        V2CleanupInboxCommand = new AsyncRelayCommand(() => V2CleanupInboxAsync(), () => !_v2Busy, OnV2Error);
        V2RefreshDraftsCommand = new AsyncRelayCommand(() => V2RefreshDraftsAsync(), () => !_v2Busy, OnV2Error);
        V2PullDraftCommand = new AsyncRelayCommand(() => V2PullDraftAsync(), () => !_v2Busy, OnV2Error);
        V2SignPushDraftCommand = new AsyncRelayCommand(() => V2SignPushDraftAsync(), () => !_v2Busy, OnV2Error);
        V2ConfirmCleanupCommand = new AsyncRelayCommand(() => V2ConfirmCleanupAsync(), () => !_v2Busy, OnV2Error);
    }

    /// <summary>Set from the view's .p12 picker; only the file name is shown.</summary>
    public void SetV2P12Path(string? path)
    {
        _v2P12Path = path ?? string.Empty;
        OnPropertyChanged(nameof(V2P12FileLine));
    }

    private string V2TargetBundleId() => string.IsNullOrWhiteSpace(_v2BundleId) ? DefaultV2BundleId : _v2BundleId.Trim();

    private void OnV2Error(Exception exception)
    {
        V2Status = Loc.T("v2.status.error", V2SafeError(exception));
        Log("[v2] error: " + V2SafeError(exception));
    }

    /// <summary>Never put the .p12 path or a key path into status/logs.</summary>
    private string V2SafeError(Exception exception)
    {
        var message = exception.Message;
        if (!string.IsNullOrWhiteSpace(_v2P12Path))
        {
            message = message.Replace(_v2P12Path, "<p12>", StringComparison.Ordinal);
        }
        return message;
    }

    private void SetV2Busy(bool busy)
    {
        _v2Busy = busy;
        OnPropertyChanged(nameof(V2Busy));
        V2PushP12Command.RaiseCanExecuteChanged();
        V2WaitResultCommand.RaiseCanExecuteChanged();
        V2CleanupInboxCommand.RaiseCanExecuteChanged();
        V2RefreshDraftsCommand.RaiseCanExecuteChanged();
        V2PullDraftCommand.RaiseCanExecuteChanged();
        V2SignPushDraftCommand.RaiseCanExecuteChanged();
        V2ConfirmCleanupCommand.RaiseCanExecuteChanged();
    }

    private SigningInboxService? V2InboxService()
    {
        if (_services.DevPush is not { } devpush)
        {
            V2SigningStatus = Loc.T("v2.status.noDevPush");
            V2Status = Loc.T("v2.status.noDevPush");
            return null;
        }
        return new SigningInboxService(devpush, LogV2);
    }

    private DeviceDraftService? V2DraftService()
    {
        if (_services.DevPush is not { } devpush)
        {
            V2DraftsStatus = Loc.T("v2.status.noDevPush");
            V2Status = Loc.T("v2.status.noDevPush");
            return null;
        }
        var packPath = _services.Pack?.ExecutablePath;
        if (string.IsNullOrWhiteSpace(packPath))
        {
            V2DraftsStatus = Loc.T("v2.status.noPack");
            V2Status = Loc.T("v2.status.noPack");
            return null;
        }
        return new DeviceDraftService(devpush, _services.Runner, packPath, LogV2);
    }

    private void LogV2(string message) => Log("[v2] " + message);

    /// <summary>Re-evaluate the computed v2 labels after a language switch.</summary>
    private void RefreshV2Labels()
    {
        OnPropertyChanged(nameof(V2P12FileLine));
        if (_v2RequestId is null && _v2PulledDraft is null)
        {
            V2SigningStatus = Loc.T("v2.status.idle");
            V2DraftsStatus = Loc.T("v2.status.idle");
            V2Status = Loc.T("v2.status.idle");
        }
    }

    private async Task V2PushP12Async()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2InboxService() is not { } inbox) return;
            if (string.IsNullOrWhiteSpace(_v2P12Path))
            {
                V2SigningStatus = Loc.T("v2.status.noP12");
                return;
            }
            if (!File.Exists(_v2P12Path))
            {
                V2SigningStatus = Loc.T("v2.status.p12Missing");
                return;
            }
            V2SigningStatus = Loc.T("v2.status.working");
            var request = await inbox.PushAsync(V2TargetBundleId(), _v2P12Path).ConfigureAwait(true);
            _v2RequestId = request.RequestId;
            V2SigningStatus = Loc.T("v2.signing.pushed", request.RequestId, request.Bytes);
            LogV2("signing inbox: pushed request " + request.RequestId + " (" + request.Bytes + " bytes)");
        }
        catch (Exception exception)
        {
            V2SigningStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("signing inbox push failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2WaitResultAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2InboxService() is not { } inbox) return;
            if (string.IsNullOrWhiteSpace(_v2RequestId))
            {
                V2SigningStatus = Loc.T("v2.status.noRequest");
                return;
            }
            V2SigningStatus = Loc.T("v2.status.working");
            var result = await inbox.WaitForResultAsync(V2TargetBundleId(), _v2RequestId, TimeSpan.FromSeconds(180), TimeSpan.FromSeconds(2)).ConfigureAwait(true);
            if (result.IsImported)
            {
                var cert = result.CertificateSha256 is { Length: >= 12 } hash ? hash[..12] + "…" : "?…";
                V2SigningStatus = Loc.T("v2.signing.imported", result.RequestId, result.TeamId ?? "?", cert);
            }
            else if (result.State == "failed")
            {
                V2SigningStatus = Loc.T("v2.signing.failed", result.RequestId, result.Error ?? "?");
            }
            else
            {
                V2SigningStatus = Loc.T("v2.signing.state", result.RequestId, result.State);
            }
            LogV2("signing inbox: result " + result.RequestId + " " + result.State);
        }
        catch (Exception exception)
        {
            V2SigningStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("signing inbox wait failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2CleanupInboxAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2InboxService() is not { } inbox) return;
            await inbox.CleanupInboxAsync(V2TargetBundleId()).ConfigureAwait(true);
            var cleared = await inbox.IsInboxClearedAsync(V2TargetBundleId()).ConfigureAwait(true);
            V2SigningStatus = Loc.T("v2.signing.cleaned", cleared ? "true" : "false");
            LogV2("signing inbox: cleaned (cleared=" + (cleared ? "true" : "false") + ")");
        }
        catch (Exception exception)
        {
            V2SigningStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("signing inbox cleanup failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2RefreshDraftsAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2DraftService() is not { } service) return;
            V2DraftsStatus = Loc.T("v2.status.working");
            var titles = await service.ListDraftTitlesAsync(V2TargetBundleId()).ConfigureAwait(true);
            V2DraftTitles.Clear();
            foreach (var title in titles) V2DraftTitles.Add(title);
            if (titles.Count == 0)
            {
                V2SelectedDraftTitle = null;
                V2DraftsStatus = Loc.T("v2.drafts.empty");
            }
            else
            {
                V2SelectedDraftTitle = titles[0];
                V2DraftsStatus = Loc.T("v2.drafts.listed", string.Join(", ", titles));
            }
            LogV2("device draft: list returned " + titles.Count + " title(s)");
        }
        catch (Exception exception)
        {
            V2DraftsStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("device draft list failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2PullDraftAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2DraftService() is not { } service) return;
            var titleId = (_v2SelectedDraftTitle ?? string.Empty).Trim();
            if (titleId.Length == 0)
            {
                V2DraftsStatus = Loc.T("v2.status.noDraftTitle");
                return;
            }
            V2DraftsStatus = Loc.T("v2.status.working");
            var localRoot = Path.Combine(_services.Workspace.Root, "v2", "drafts");
            Directory.CreateDirectory(localRoot);
            var pulled = await service.PullAsync(V2TargetBundleId(), titleId, localRoot).ConfigureAwait(true);
            _v2PulledDraft = pulled;
            _v2SignedPath = null;
            var draft = pulled.Receipt.DraftSha256.Length >= 12 ? pulled.Receipt.DraftSha256[..12] + "…" : "…";
            V2DraftsStatus = Loc.T("v2.drafts.pulled", pulled.TitleId, pulled.Receipt.UnsignedBytes, draft);
            LogV2("device draft: pulled " + pulled.TitleId + " (" + pulled.Receipt.UnsignedBytes + " bytes, draft " + draft + ")");
        }
        catch (Exception exception)
        {
            V2DraftsStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("device draft pull failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2SignPushDraftAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2DraftService() is not { } service) return;
            if (_v2PulledDraft is not { } pulled)
            {
                V2DraftsStatus = Loc.T("v2.status.noPulled");
                return;
            }
            if (!PcFreeIdentityLocator.TryLocate(_services.Workspace, out var identity, out var identityError) || identity is null)
            {
                V2DraftsStatus = Loc.T("v2.status.identityUnavailable", identityError ?? PcFreeIdentityLocator.NoIdentityMessage);
                return;
            }
            try
            {
                V2DraftsStatus = Loc.T("v2.status.working");
                var outputDirectory = Path.Combine(_services.Workspace.Root, "v2", "signed");
                Directory.CreateDirectory(outputDirectory);
                var outputPath = Path.Combine(outputDirectory, pulled.TitleId + "-f4b.32a");
                var outcome = await service.SignDraftAsync(pulled, identity, outputPath).ConfigureAwait(true);
                var remote = await service.PushSignedAsync(V2TargetBundleId(), outcome.SignedPath).ConfigureAwait(true);
                _v2SignedPath = outcome.SignedPath;
                var sha = outcome.Sha256.Length >= 12 ? outcome.Sha256[..12] + "…" : "…";
                V2DraftsStatus = Loc.T("v2.drafts.signedPushed", outcome.TitleId, outcome.Bytes, sha, remote);
                LogV2("device draft: signed " + outcome.TitleId + " (" + outcome.Bytes + " bytes, " + sha + "), pushed to Import Here");
            }
            finally
            {
                DeleteV2IdentityTemp(identity);
            }
        }
        catch (Exception exception)
        {
            V2DraftsStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("device draft sign/push failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    private async Task V2ConfirmCleanupAsync()
    {
        if (_v2Busy) return;
        SetV2Busy(true);
        try
        {
            if (V2DraftService() is not { } service) return;
            if (_v2PulledDraft is not { } pulled)
            {
                V2DraftsStatus = Loc.T("v2.status.noPulled");
                return;
            }
            V2DraftsStatus = Loc.T("v2.status.working");
            var confirmed = await service.ConfirmAndCleanupAsync(V2TargetBundleId(), pulled).ConfigureAwait(true);
            if (confirmed)
            {
                _v2PulledDraft = null;
                _v2SignedPath = null;
                V2DraftsStatus = Loc.T("v2.drafts.confirmed");
            }
            else
            {
                V2DraftsStatus = Loc.T("v2.drafts.notConfirmed");
            }
            LogV2("device draft: confirm=" + (confirmed ? "true" : "false"));
        }
        catch (Exception exception)
        {
            V2DraftsStatus = Loc.T("v2.status.error", V2SafeError(exception));
            LogV2("device draft confirm failed: " + V2SafeError(exception));
        }
        finally
        {
            SetV2Busy(false);
        }
    }

    /// <summary>The locator materializes a temporary cert+key PEM under the workspace work dir.</summary>
    private static void DeleteV2IdentityTemp(PcFreeSigningIdentity identity)
    {
        try
        {
            if (!string.IsNullOrWhiteSpace(identity.TemporaryDirectory) && Directory.Exists(identity.TemporaryDirectory))
            {
                Directory.Delete(identity.TemporaryDirectory, recursive: true);
            }
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
        }
    }
}
