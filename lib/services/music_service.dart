import 'package:url_launcher/url_launcher.dart';

class MusicService {
  /// Opens Spotify search for the given query.
  /// If [query] is null or empty, opens Spotify app (or store) without a search.
  static Future<void> playSearch(String? query) async {
    if (query == null || query.trim().isEmpty) {
      await _launchSpotify('spotify:');
      return;
    }
    final encodedQuery = Uri.encodeComponent(query.trim());
    final spotifyUri = 'spotify:search:$encodedQuery';
    await _launchSpotify(spotifyUri);
  }

  /// Opens a Spotify track/album/playlist URI or URL.
  static Future<void> openUri(String uri) async {
    await _launchSpotify(uri);
  }

  static Future<void> _launchSpotify(String uri) async {
    final spotifyUrl = Uri.tryParse(uri);
    if (spotifyUrl == null) return;
    if (await canLaunchUrl(spotifyUrl)) {
      await launchUrl(spotifyUrl, mode: LaunchMode.externalApplication);
    } else {
      // Fallback to Spotify app on Play Store / App Store
      final fallbackUrl = Uri.parse('https://open.spotify.com/search/${Uri.encodeComponent(uri.replaceFirst('spotify:search:', ''))}');
      if (await canLaunchUrl(fallbackUrl)) {
        await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
      }
    }
  }
}
