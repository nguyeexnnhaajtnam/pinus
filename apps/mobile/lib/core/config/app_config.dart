import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The public OpenFreeMap tiles, which need no account or key.
const _openFreeMap = (
  tiles: 'https://tiles.openfreemap.org/planet',
  glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
);
const _openFreeMapCredit = 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap';

class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    this.googleServerClientId,
    this.appleSignInEnabled = false,
    this.mapTiles = _openFreeMap,
    this.mapAttribution = _openFreeMapCredit,
  });
  final Uri apiBaseUrl;
  final String? googleServerClientId;
  final bool appleSignInEnabled;

  /// Street map tiles in the OpenMapTiles schema, with the fonts for their
  /// labels.
  final ({String tiles, String glyphs}) mapTiles;

  /// Who made the map, shown on it as tile licenses require.
  final String mapAttribution;

  /// MapTiler asks for its logo on the map.
  bool get showMapTilerLogo =>
      Uri.tryParse(mapTiles.tiles)?.host == 'api.maptiler.com';

  factory AppConfig.fromEnvironment() => AppConfig.fromRaw(
    const String.fromEnvironment('API_BASE_URL'),
    googleServerClientId: const String.fromEnvironment(
      'GOOGLE_SERVER_CLIENT_ID',
    ),
    appleSignInEnabled: const bool.fromEnvironment('ENABLE_APPLE_SIGN_IN'),
    mapTilesUrl: const String.fromEnvironment('MAP_TILES_URL'),
    mapGlyphsUrl: const String.fromEnvironment('MAP_GLYPHS_URL'),
    mapAttribution: const String.fromEnvironment('MAP_ATTRIBUTION'),
  );

  factory AppConfig.fromRaw(
    String rawUrl, {
    String? googleServerClientId,
    bool appleSignInEnabled = false,
    String mapTilesUrl = '',
    String mapGlyphsUrl = '',
    String mapAttribution = '',
    bool requireHttps = kReleaseMode,
  }) {
    if (rawUrl.trim().isEmpty) {
      throw const FormatException('API_BASE_URL is required');
    }
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !uri.hasScheme ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme)) {
      throw const FormatException(
        'API_BASE_URL must be an absolute HTTP(S) URL',
      );
    }
    if (requireHttps && uri.scheme != 'https') {
      throw const FormatException('API_BASE_URL must use HTTPS in release');
    }
    final tiles = mapTilesUrl.trim();
    final glyphs = mapGlyphsUrl.trim();
    if (tiles.isNotEmpty || glyphs.isNotEmpty) {
      if (!tiles.startsWith('https://') || !glyphs.startsWith('https://')) {
        throw const FormatException(
          'MAP_TILES_URL and MAP_GLYPHS_URL must both be HTTPS URLs',
        );
      }
      if (!glyphs.contains('{fontstack}') || !glyphs.contains('{range}')) {
        throw const FormatException(
          'MAP_GLYPHS_URL must contain {fontstack} and {range}',
        );
      }
    }
    final attribution = mapAttribution.trim();
    final googleId = googleServerClientId?.trim();
    return AppConfig(
      apiBaseUrl: uri,
      googleServerClientId: googleId == null || googleId.isEmpty
          ? null
          : googleId,
      appleSignInEnabled: appleSignInEnabled,
      mapTiles: tiles.isEmpty ? _openFreeMap : (tiles: tiles, glyphs: glyphs),
      mapAttribution: tiles.isEmpty
          ? _openFreeMapCredit
          : attribution.isEmpty
          ? '© OpenStreetMap contributors'
          : attribution,
    );
  }
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => throw StateError('AppConfig must be supplied at startup'),
);
