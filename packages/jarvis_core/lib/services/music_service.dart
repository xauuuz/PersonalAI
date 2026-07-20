import 'package:url_launcher/url_launcher.dart';

/// Launches the on-device Spotify app via its URI scheme. There's no
/// Spotify Web API integration here (that would need your own Spotify
/// developer app + OAuth) — this just hands off track/search intents to
/// whatever Spotify app is already installed and signed in on the phone.
///
/// **Playing "in the background" isn't achievable this way.** Opening any
/// app-handled URI (via `url_launcher`'s `externalApplication` mode, the
/// only mode that actually triggers Spotify instead of an in-app webview)
/// foregrounds that app - that's Android's task-switching model, not a
/// library limitation `launchUrl` flags can route around. Genuine
/// background playback needs Spotify's App Remote SDK: a separate native
/// Android integration requiring a registered Spotify developer app,
/// OAuth, and platform-channel code - a project of its own, not a tweak to
/// this file. `spotify:search:` also only opens Spotify's search results,
/// not autoplay - resolving a query to a specific track that autoplays
/// on open needs the Spotify Web API's search endpoint (Client Credentials
/// OAuth, no user login required, but still a separate developer app).
class MusicService {
  static final RegExp _spotifyPattern = RegExp(
    r'(spotify:(?:track|album|artist|playlist|search):[^\s]+)'
    r'|(https?://open\.spotify\.com/[^\s]+)',
    caseSensitive: false,
  );

  static final RegExp _playIntentPattern = RegExp(
    r'^(?:hey jarvis[,.]?\s*)?'
    r'(?:play|put on|listen to|throw on)\s+(.+?)'
    r'(?:\s+on spotify)?[.!?]?$',
    caseSensitive: false,
  );

  /// Returns the first Spotify URI/link found in [text], or null.
  static String? findSpotifyLink(String text) {
    final match = _spotifyPattern.firstMatch(text);
    return match?.group(0);
  }

  /// If [text] reads like "play some jazz" / "put on Daft Punk", returns
  /// the extracted search query. There's no Spotify Web API wired in here
  /// (that needs your own Spotify developer app + OAuth), so this opens
  /// Spotify's search results rather than starting playback directly.
  static String? extractPlayIntent(String text) {
    final match = _playIntentPattern.firstMatch(text.trim());
    final query = match?.group(1)?.trim();
    if (query == null || query.isEmpty) return null;
    return query;
  }

  /// Opens Spotify to search for [query] (e.g. a song or artist name).
  static Future<bool> searchAndOpen(String query) {
    return _open('spotify:search:${Uri.encodeComponent(query)}');
  }

  /// Opens a specific Spotify URI or open.spotify.com link.
  static Future<bool> openLink(String link) => _open(link);

  /// Tries the native `spotify:` URI first (opens the installed app
  /// directly); falls back to the open.spotify.com web search if Spotify
  /// isn't installed or the URI scheme isn't handled on this device.
  static Future<bool> _open(String uri) async {
    try {
      final parsed = Uri.parse(uri);
      if (await canLaunchUrl(parsed)) {
        return await launchUrl(parsed, mode: LaunchMode.externalApplication);
      }
      final query = uri.replaceFirst(RegExp(r'^spotify:search:'), '');
      final fallback = Uri.parse('https://open.spotify.com/search/$query');
      if (await canLaunchUrl(fallback)) {
        return await launchUrl(fallback, mode: LaunchMode.externalApplication);
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
