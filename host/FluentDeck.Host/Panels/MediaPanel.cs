using System.Diagnostics;
using System.Text.Json.Nodes;
using FluentDeck.Core.Hosting;
using FluentDeck.Core.Panels;
using FluentDeck.Host.Interop;
using Microsoft.Extensions.Logging;
using Windows.Foundation;
using Windows.Media;
using Windows.Media.Control;
using Session = Windows.Media.Control.GlobalSystemMediaTransportControlsSession;
using SessionManager = Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager;

namespace FluentDeck.Host.Panels;

/// <summary>
/// Now Playing via Windows' System Media Transport Controls — the same source as the media flyout
/// in Quick Settings, so it works with Spotify, Apple Music, browsers, VLC, etc. with no per-app code.
/// </summary>
internal sealed class MediaPanel : PanelProvider, IDisposable
{
    private readonly AssetStore _assets;
    private readonly PodcastArtwork _podcastArt;
    private readonly ILogger<MediaPanel> _log;
    private readonly SemaphoreSlim _refreshLock = new(1, 1);
    private readonly Dictionary<string, string> _appNames = new(StringComparer.OrdinalIgnoreCase);

    private SessionManager? _manager;
    private Session? _session;
    private string? _pinnedAppId;
    private int _refreshQueued;
    private string? _artFor, _artPath;
    private int _artTries;
    private bool _artLookedUp;
    private System.Threading.Timer? _safetyPoll;

    // Stored so they can be unsubscribed (WinRT events are removed by delegate identity).
    private readonly TypedEventHandler<SessionManager, CurrentSessionChangedEventArgs> _onCurrentChanged;
    private readonly TypedEventHandler<SessionManager, SessionsChangedEventArgs> _onSessionsChanged;
    private readonly TypedEventHandler<Session, MediaPropertiesChangedEventArgs> _onProps;
    private readonly TypedEventHandler<Session, PlaybackInfoChangedEventArgs> _onPlayback;
    private readonly TypedEventHandler<Session, TimelinePropertiesChangedEventArgs> _onTimeline;

    public MediaPanel(AssetStore assets, PodcastArtwork podcastArt, ILogger<MediaPanel> log)
    {
        _assets = assets; _podcastArt = podcastArt; _log = log;
        _onCurrentChanged = (_, _) => QueueRefresh();
        _onSessionsChanged = (_, _) => QueueRefresh();
        _onProps = (_, _) => QueueRefresh();
        _onPlayback = (_, _) => QueueRefresh();
        _onTimeline = (_, _) => QueueRefresh();
    }

    public override PanelDescriptor Descriptor => BuiltInPanels.Media;

    public override async Task StartAsync(CancellationToken ct)
    {
        _manager = await SessionManager.RequestAsync();
        _manager.CurrentSessionChanged += _onCurrentChanged;
        _manager.SessionsChanged += _onSessionsChanged;
        await RefreshAsync();
        // Some players under-report events; a slow poll keeps everything honest.
        _safetyPoll = new System.Threading.Timer(_ => QueueRefresh(), null, TimeSpan.FromSeconds(5), TimeSpan.FromSeconds(5));
    }

    public override Task StopAsync() { Dispose(); return Task.CompletedTask; }

    public void Dispose()
    {
        _safetyPoll?.Dispose();
        Attach(null);
        if (_manager is not null)
        {
            _manager.CurrentSessionChanged -= _onCurrentChanged;
            _manager.SessionsChanged -= _onSessionsChanged;
            _manager = null;
        }
    }

    private void QueueRefresh()
    {
        if (Interlocked.Exchange(ref _refreshQueued, 1) == 1) return;
        _ = Task.Run(async () =>
        {
            await Task.Delay(60); // let bursts of events settle
            Volatile.Write(ref _refreshQueued, 0);
            try { await RefreshAsync(); }
            catch (Exception ex) { _log.LogDebug(ex, "Media refresh failed"); }
        });
    }

    private void Attach(Session? session)
    {
        if (ReferenceEquals(session, _session)) return;
        if (_session is not null)
        {
            _session.MediaPropertiesChanged -= _onProps;
            _session.PlaybackInfoChanged -= _onPlayback;
            _session.TimelinePropertiesChanged -= _onTimeline;
        }
        _session = session;
        if (session is not null)
        {
            session.MediaPropertiesChanged += _onProps;
            session.PlaybackInfoChanged += _onPlayback;
            session.TimelinePropertiesChanged += _onTimeline;
        }
    }

    private Session? Pick(IReadOnlyList<Session> sessions)
    {
        if (_pinnedAppId is not null && sessions.FirstOrDefault(s => s.SourceAppUserModelId == _pinnedAppId) is { } pinned) return pinned;
        return _manager?.GetCurrentSession() ?? sessions.FirstOrDefault();
    }

    private async Task RefreshAsync()
    {
        if (_manager is null) return;
        await _refreshLock.WaitAsync();
        try
        {
            var sessions = _manager.GetSessions();
            var sources = sessions
                .Select(s => s.SourceAppUserModelId)
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .Select(id => new MediaSource(id, AppName(id)))
                .ToList();

            var session = Pick(sessions);
            // Session objects are re-projected per call; match on app id to keep our subscription stable.
            if (session is not null && _session is not null && session.SourceAppUserModelId == _session.SourceAppUserModelId)
                session = _session;
            Attach(session);

            if (session is null) { Publish(MediaState.None(sources)); return; }

            GlobalSystemMediaTransportControlsSessionMediaProperties? props = null;
            try { props = await session.TryGetMediaPropertiesAsync(); }
            catch (Exception ex) { _log.LogDebug(ex, "TryGetMediaPropertiesAsync failed"); }

            var playback = session.GetPlaybackInfo();
            var timeline = session.GetTimelineProperties();
            var controls = playback.Controls;

            var status = playback.PlaybackStatus switch
            {
                GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing => "playing",
                GlobalSystemMediaTransportControlsSessionPlaybackStatus.Paused => "paused",
                GlobalSystemMediaTransportControlsSessionPlaybackStatus.Stopped => "stopped",
                GlobalSystemMediaTransportControlsSessionPlaybackStatus.Changing => "changing",
                GlobalSystemMediaTransportControlsSessionPlaybackStatus.Opened => "stopped",
                _ => "closed",
            };

            var duration = Math.Max(0, (timeline.EndTime - timeline.StartTime).TotalSeconds);
            var position = Math.Max(0, (timeline.Position - timeline.StartTime).TotalSeconds);
            if (status == "playing" && timeline.LastUpdatedTime.Year > 2000)
                position += Math.Max(0, (DateTimeOffset.Now - timeline.LastUpdatedTime).TotalSeconds);
            if (duration > 0) position = Math.Min(position, duration);

            var appId = session.SourceAppUserModelId;
            var appName = AppName(appId);
            var podcast = PodcastArtwork.IsPodcastApp(appId, appName);
            var artKey = $"{appId}|{props?.Title}|{props?.Artist}|{props?.AlbumTitle}";
            if (artKey != _artFor)
            {
                _artFor = artKey;
                _artPath = null;
                _artTries = 0;
                _artLookedUp = false;
            }
            // Browsers (and web apps installed from them) send the title first and the picture a
            // moment later, under the same title: keep reading until one arrives.
            if (_artPath is null && props?.Thumbnail is not null && _artTries < 4)
            {
                _artTries++;
                _artPath = await ReadThumbnailAsync(props);
            }
            // A podcast player that gives Windows no picture: the show's art from Apple's directory.
            if (_artPath is null && podcast && !_artLookedUp && (_artTries >= 2 || props?.Thumbnail is null))
            {
                _artLookedUp = true;
                var key = artKey;
                var show = NullIfEmpty(props?.Artist) ?? NullIfEmpty(props?.AlbumTitle) ?? NullIfEmpty(props?.AlbumArtist);
                var episode = NullIfEmpty(props?.Title);
                _ = Task.Run(async () =>
                {
                    var found = await _podcastArt.FindAsync(show, episode);
                    if (found is not null && _artFor == key && _artPath is null)
                    {
                        _artPath = found;
                        QueueRefresh();
                    }
                });
            }

            var canSeek = controls.IsPlaybackPositionEnabled && duration > 0;

            Publish(new MediaState(
                HasSession: true,
                Source: new MediaSource(appId, appName),
                Title: NullIfEmpty(props?.Title),
                Artist: NullIfEmpty(props?.Artist) ?? NullIfEmpty(props?.AlbumArtist),
                Album: NullIfEmpty(props?.AlbumTitle),
                Artwork: _artPath,
                Status: status,
                Position: Math.Round(position, 2),
                Duration: Math.Round(duration, 2),
                PositionAt: DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(),
                CanPlay: controls.IsPlayEnabled,
                CanPause: controls.IsPauseEnabled,
                CanNext: controls.IsNextEnabled,
                CanPrevious: controls.IsPreviousEnabled,
                CanSeek: canSeek,
                CanShuffle: controls.IsShuffleEnabled,
                CanRepeat: controls.IsRepeatEnabled,
                Shuffle: playback.IsShuffleActive,
                Repeat: playback.AutoRepeatMode switch
                {
                    MediaPlaybackAutoRepeatMode.Track => "track",
                    MediaPlaybackAutoRepeatMode.List => "list",
                    MediaPlaybackAutoRepeatMode.None => "none",
                    _ => null,
                },
                Sessions: sources,
                IsPodcast: podcast,
                CanSkip: canSeek || controls.IsRewindEnabled || controls.IsFastForwardEnabled,
                CanChangeRate: controls.IsPlaybackRateEnabled,
                Rate: playback.PlaybackRate));
        }
        finally
        {
            _refreshLock.Release();
        }
    }

    private async Task<string?> ReadThumbnailAsync(GlobalSystemMediaTransportControlsSessionMediaProperties? props)
    {
        if (props?.Thumbnail is null) return null;
        try
        {
            using var stream = await props.Thumbnail.OpenReadAsync();
            await using var input = stream.AsStreamForRead();
            using var ms = new MemoryStream();
            await input.CopyToAsync(ms);
            return _assets.Put(ms.ToArray(), string.IsNullOrEmpty(stream.ContentType) ? null : stream.ContentType);
        }
        catch (Exception ex)
        {
            _log.LogDebug(ex, "Couldn't read album art");
            return null;
        }
    }

    public override async Task<object?> InvokeAsync(string action, JsonObject args, CancellationToken ct)
    {
        var s = _session;

        // With no media session, fall back to the hardware media keys so play/next still do something.
        if (s is null)
        {
            switch (action)
            {
                case "playPause" or "play" or "pause": KeyInput.Tap(KeyInput.VK_MEDIA_PLAY_PAUSE); return null;
                case "next": KeyInput.Tap(KeyInput.VK_MEDIA_NEXT_TRACK); return null;
                case "previous": KeyInput.Tap(KeyInput.VK_MEDIA_PREV_TRACK); return null;
                case "selectSession": break;
                default: throw new PanelActionException("Nothing is playing on the PC.");
            }
        }

        bool ok;
        switch (action)
        {
            case "playPause": ok = await s!.TryTogglePlayPauseAsync(); break;
            case "play": ok = await s!.TryPlayAsync(); break;
            case "pause": ok = await s!.TryPauseAsync(); break;
            case "next": ok = await s!.TrySkipNextAsync(); break;
            case "previous": ok = await s!.TrySkipPreviousAsync(); break;
            case "seek":
                var start = s!.GetTimelineProperties().StartTime;
                ok = await s.TryChangePlaybackPositionAsync((start + TimeSpan.FromSeconds(Math.Max(0, args.Double("seconds")))).Ticks);
                break;
            case "skip":
                ok = await SkipAsync(s!, args.Double("seconds"));
                break;
            case "rate":
                ok = await s!.TryChangePlaybackRateAsync(Math.Clamp(args.Double("rate"), 0.5, 3.0));
                break;
            case "shuffle":
                ok = await s!.TryChangeShuffleActiveAsync(args.Bool("on", !(s.GetPlaybackInfo().IsShuffleActive ?? false)));
                break;
            case "repeat":
                var mode = args.OptionalString("mode") switch
                {
                    "track" => MediaPlaybackAutoRepeatMode.Track,
                    "list" => MediaPlaybackAutoRepeatMode.List,
                    "none" => MediaPlaybackAutoRepeatMode.None,
                    _ => s!.GetPlaybackInfo().AutoRepeatMode switch
                    {
                        MediaPlaybackAutoRepeatMode.None => MediaPlaybackAutoRepeatMode.List,
                        MediaPlaybackAutoRepeatMode.List => MediaPlaybackAutoRepeatMode.Track,
                        _ => MediaPlaybackAutoRepeatMode.None,
                    },
                };
                ok = await s!.TryChangeAutoRepeatModeAsync(mode);
                break;
            case "selectSession":
                _pinnedAppId = args.String("appId");
                ok = true;
                break;
            default:
                throw UnknownAction(action);
        }

        QueueRefresh();
        if (!ok) throw new PanelActionException($"{AppName(s?.SourceAppUserModelId ?? "The player")} didn't accept that command.");
        return null;
    }

    /// <summary>Jump back or ahead: by position where the player allows it, otherwise with its own
    /// rewind / fast-forward (which jump by however much the player decides).</summary>
    private async Task<bool> SkipAsync(Session s, double seconds)
    {
        var timeline = s.GetTimelineProperties();
        var playback = s.GetPlaybackInfo();
        var controls = playback.Controls;
        if (controls.IsPlaybackPositionEnabled && timeline.EndTime > timeline.StartTime)
        {
            var position = timeline.Position;
            if (playback.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing && timeline.LastUpdatedTime.Year > 2000)
                position += DateTimeOffset.Now - timeline.LastUpdatedTime;
            var target = position + TimeSpan.FromSeconds(seconds);
            if (target < timeline.StartTime) target = timeline.StartTime;
            if (target > timeline.EndTime) target = timeline.EndTime;
            return await s.TryChangePlaybackPositionAsync(target.Ticks);
        }
        if (seconds < 0 && controls.IsRewindEnabled) return await s.TryRewindAsync();
        if (seconds > 0 && controls.IsFastForwardEnabled) return await s.TryFastForwardAsync();
        throw new PanelActionException($"{AppName(s.SourceAppUserModelId)} doesn't let Windows jump within what's playing.");
    }

    /// <summary>"SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify" → "Spotify"; "msedge.exe" → "Microsoft Edge";
    /// a web app installed from Edge or Chrome → its Start menu name ("Apple Podcasts").</summary>
    private string AppName(string appId)
    {
        lock (_appNames)
        {
            if (_appNames.TryGetValue(appId, out var cached)) return cached;
            return _appNames[appId] = ResolveAppName(appId);
        }
    }

    private static string ResolveAppName(string appId)
    {
        try
        {
            var info = Windows.ApplicationModel.AppInfo.GetFromAppUserModelId(appId);
            if (!string.IsNullOrWhiteSpace(info?.DisplayInfo?.DisplayName)) return info.DisplayInfo.DisplayName;
        }
        catch { /* not a packaged app */ }

        if (StartMenuName(appId) is { } listed) return listed;

        var exe = appId.Contains('!') ? appId[(appId.LastIndexOf('!') + 1)..] : appId;
        exe = Path.GetFileNameWithoutExtension(exe);
        try
        {
            foreach (var p in Process.GetProcessesByName(exe))
            {
                using (p)
                {
                    var path = Native.ProcessImagePath((uint)p.Id);
                    var description = path is null ? null : FileVersionInfo.GetVersionInfo(path).FileDescription;
                    if (!string.IsNullOrWhiteSpace(description)) return description!;
                }
            }
        }
        catch { }
        return exe.Length > 0 ? char.ToUpperInvariant(exe[0]) + exe[1..] : appId;
    }

    private static Dictionary<string, string>? _startApps;
    private static DateTime _startAppsAt;

    /// <summary>The name Start shows for an app id. Web apps installed from Edge or Chrome are
    /// listed there under their own name, though the browser plays their media.</summary>
    private static string? StartMenuName(string appId)
    {
        try
        {
            if (_startApps is null || (!_startApps.ContainsKey(appId) && DateTime.UtcNow - _startAppsAt > TimeSpan.FromMinutes(5)))
            {
                var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                var type = Type.GetTypeFromProgID("Shell.Application");
                if (type is null) return null;
                dynamic shell = Activator.CreateInstance(type)!;
                dynamic folder = shell.NameSpace("shell:AppsFolder");
                foreach (dynamic item in folder.Items())
                {
                    string? path = item.Path, name = item.Name;
                    if (!string.IsNullOrEmpty(path) && !string.IsNullOrEmpty(name)) map[path] = name;
                }
                _startApps = map;
                _startAppsAt = DateTime.UtcNow;
            }
            return _startApps.TryGetValue(appId, out var found) ? found : null;
        }
        catch { return null; }
    }

    private static string? NullIfEmpty(string? s) => string.IsNullOrWhiteSpace(s) ? null : s;
}
