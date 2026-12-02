using System.Collections.Concurrent;
using System.Net.Http.Headers;
using System.Text.Json;
using FluentDeck.Core.Hosting;
using Microsoft.Extensions.Logging;

namespace FluentDeck.Core.Panels;

/// <summary>Podcast players, and artwork for those that don't hand Windows a picture (Apple
/// Podcasts installed from the web, for one). The show's art comes from Apple's public podcast
/// directory (the iTunes Search API): only the show's name is sent, and each show is looked up
/// once.</summary>
public sealed class PodcastArtwork(AssetStore assets, ILogger<PodcastArtwork> log)
{
    private static readonly HttpClient Http = CreateClient();
    private readonly ConcurrentDictionary<string, Task<string?>> _cache = new(StringComparer.OrdinalIgnoreCase);

    private static HttpClient CreateClient()
    {
        var http = new HttpClient { Timeout = TimeSpan.FromSeconds(8) };
        http.DefaultRequestHeaders.UserAgent.Add(new ProductInfoHeaderValue("FluentDeck", "1.0"));
        return http;
    }

    /// <summary>A player whose name says it plays podcasts: Apple Podcasts, Pocket Casts, Podcasts…</summary>
    public static bool IsPodcastApp(string? appId, string? appName) =>
        (appName?.Contains("podcast", StringComparison.OrdinalIgnoreCase) ?? false)
        || (appId?.Contains("podcast", StringComparison.OrdinalIgnoreCase) ?? false);

    /// <summary>The asset path of the show's artwork, or null. <paramref name="show"/> is what the
    /// player reports as artist or album; without it the episode title is searched instead.</summary>
    public Task<string?> FindAsync(string? show, string? episode)
    {
        var (term, entity) = !string.IsNullOrWhiteSpace(show) ? (show.Trim(), "podcast")
            : !string.IsNullOrWhiteSpace(episode) ? (episode.Trim(), "podcastEpisode")
            : ("", "");
        if (term.Length == 0) return Task.FromResult<string?>(null);
        var key = entity + "|" + term;
        var task = _cache.GetOrAdd(key, _ => LookupAsync(term, entity));
        // A failed lookup (offline, say) is tried again next time.
        _ = task.ContinueWith(t => { if (t.Result is null) _cache.TryRemove(key, out _); }, TaskScheduler.Default);
        return task;
    }

    private async Task<string?> LookupAsync(string term, string entity)
    {
        try
        {
            var url = $"https://itunes.apple.com/search?media=podcast&entity={entity}&limit=5&term={Uri.EscapeDataString(term)}";
            using var doc = JsonDocument.Parse(await Http.GetStringAsync(url));
            if (!doc.RootElement.TryGetProperty("results", out var results) || results.GetArrayLength() == 0) return null;
            var nameField = entity == "podcast" ? "collectionName" : "trackName";
            var best = results.EnumerateArray()
                .FirstOrDefault(r => r.TryGetProperty(nameField, out var n) && string.Equals(n.GetString(), term, StringComparison.OrdinalIgnoreCase));
            if (best.ValueKind == JsonValueKind.Undefined) best = results[0];
            var art = Field(best, "artworkUrl600") ?? Field(best, "artworkUrl160") ?? Field(best, "artworkUrl100");
            if (art is null) return null;
            var bytes = await Http.GetByteArrayAsync(art);
            return assets.Put(bytes, "image/jpeg");
        }
        catch (Exception ex)
        {
            log.LogDebug(ex, "Podcast artwork lookup for {Term} failed", term);
            return null;
        }
    }

    private static string? Field(JsonElement e, string name) =>
        e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
}
