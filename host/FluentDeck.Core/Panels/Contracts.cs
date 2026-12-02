namespace FluentDeck.Core.Panels;

// State shapes for the built-in topics. The Windows host and the DevHost simulators both publish
// these exact records, so the iPad can be developed against either. Serialized camelCase.

public static class BuiltInPanels
{
    public static readonly PanelDescriptor Media = new("media", "Media", "music.note", 2,
        ["playPause", "play", "pause", "next", "previous", "seek", "skip", "rate", "shuffle", "repeat", "selectSession"]);

    public static readonly PanelDescriptor Audio = new("audio", "Audio", "speaker.wave.2", 1,
        ["setVolume", "toggleMute", "setMicVolume", "toggleMicMute", "setSessionVolume", "toggleSessionMute", "setDefaultDevice"]);

    public static readonly PanelDescriptor System = new("system", "System", "cpu", 2,
        ["lock", "sleep", "displayOff", "details"]);

    public static readonly PanelDescriptor Theme = new("theme", "Theme", "paintpalette", 1, []);

    public static readonly PanelDescriptor Desktops = new("desktops", "Desktops", "rectangle.split.3x1", 2,
        ["switch", "next", "previous", "configure"]);

    public static readonly PanelDescriptor Apps = new("apps", "Apps", "macwindow", 1, ["focus"]);

    public static readonly PanelDescriptor Network = new("network", "Network", "network", 1, []);

    public static readonly PanelDescriptor Clipboard = new("clipboard", "Clipboard", "doc.on.clipboard", 1, ["setText", "getText"]);
}

public sealed record MediaSource(string AppId, string Name);

public sealed record MediaState(
    bool HasSession,
    MediaSource? Source,
    string? Title,
    string? Artist,
    string? Album,
    string? Artwork,
    // playing | paused | stopped | changing | closed
    string Status,
    double Position,
    double Duration,
    long PositionAt,
    bool CanPlay,
    bool CanPause,
    bool CanNext,
    bool CanPrevious,
    bool CanSeek,
    bool CanShuffle,
    bool CanRepeat,
    bool? Shuffle,
    // none | track | list
    string? Repeat,
    IReadOnlyList<MediaSource> Sessions,
    // A podcast player: the iPad shows skip back / ahead instead of previous / next.
    bool IsPodcast = false,
    // Jumping back or ahead works (by position, or the player's own rewind / fast-forward).
    bool CanSkip = false,
    bool CanChangeRate = false,
    double? Rate = null)
{
    public static MediaState None(IReadOnlyList<MediaSource>? sessions = null) => new(
        false, null, null, null, null, null, "closed", 0, 0, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(),
        false, false, false, false, false, false, false, null, null, sessions ?? []);
}

public sealed record AudioEndpointState(string Id, string Name, double Volume, bool Muted);
public sealed record AudioDevice(string Id, string Name, bool IsDefault);
public sealed record AudioAppState(string Id, string Name, string? Icon, double Volume, bool Muted, bool Active);

public sealed record AudioState(
    AudioEndpointState? Output,
    AudioEndpointState? Input,
    IReadOnlyList<AudioDevice> Devices,
    IReadOnlyList<AudioAppState> Sessions);

public sealed record BatteryState(int Percent, bool Charging);

public sealed record SystemState(
    string HostName,
    double Cpu,
    double Memory,
    double MemoryUsedGb,
    double MemoryTotalGb,
    BatteryState? Battery,
    long UptimeSeconds);

/// <summary>One of Windows' virtual desktops. <paramref name="Index"/> counts from 1, left to right.</summary>
public sealed record DesktopInfo(int Index, string Name);

/// <summary>The virtual desktops and which one is showing (<paramref name="Current"/> counts from 1;
/// 0 when Windows doesn't say), and the keys pressed to release a remote desktop's keyboard grab.</summary>
public sealed record DesktopsState(int Current, IReadOnlyList<DesktopInfo> Desktops, string ReleaseKeys = "");

/// <summary>An app with a window open on the PC. <paramref name="Exe"/> is the lower-case file name
/// ("code.exe"), which is what boards and keys match on; <paramref name="Path"/> starts it again.</summary>
public sealed record RunningApp(string Exe, string Name, string? Path, string? Icon);

/// <summary>The app in front on the PC, and every app with a window. No window titles: they can
/// carry document names and message previews.</summary>
public sealed record AppsState(RunningApp? Foreground, IReadOnlyList<RunningApp> Running);

/// <summary>Throughput of the PC's main network connection, in bytes per second, with the last
/// minute of samples (oldest first) for a sparkline, and its fixed disks.</summary>
public sealed record NetworkState(
    string? Adapter,
    string? Address,
    double DownBps,
    double UpBps,
    IReadOnlyList<double> DownHistory,
    IReadOnlyList<double> UpHistory,
    IReadOnlyList<DiskInfo> Disks);

public sealed record ThemeState(
    bool IsDark,
    string Accent,
    string AccentLight1, string AccentLight2, string AccentLight3,
    string AccentDark1, string AccentDark2, string AccentDark3)
{
    /// <summary>Windows 11 default blue.</summary>
    public static readonly ThemeState Default = new(true, "#0078D4", "#0093F9", "#60CCFE", "#98ECFE", "#005FB8", "#004275", "#001A68");
}
