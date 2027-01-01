import 'package:flutter_test/flutter_test.dart';
import 'package:pinus_mobile/core/config/app_config.dart';

void main() {
  test('accepts an absolute HTTP API URL', () {
    expect(AppConfig.fromRaw('http://localhost:3000').apiBaseUrl.port, 3000);
  });

  test('release builds require HTTPS', () {
    expect(
      () => AppConfig.fromRaw('http://pinus.example', requireHttps: true),
      throwsFormatException,
    );
    expect(
      AppConfig.fromRaw('https://pinus.example', requireHttps: true).apiBaseUrl,
      Uri.parse('https://pinus.example'),
    );
  });

  test('rejects missing API URL', () {
    expect(() => AppConfig.fromRaw(''), throwsFormatException);
  });

  test('rejects malformed API URL', () {
    expect(() => AppConfig.fromRaw('localhost:3000'), throwsFormatException);
  });

  test('map tiles are optional and need both addresses over HTTPS', () {
    AppConfig config(String tiles, String glyphs) => AppConfig.fromRaw(
      'http://localhost:3000',
      mapTilesUrl: tiles,
      mapGlyphsUrl: glyphs,
    );
    const glyphs = 'https://tiles.test/{fontstack}/{range}.pbf';
    expect(
      config('', '').mapTiles.tiles,
      startsWith('https://tiles.openfreemap'),
    );
    expect(config('', '').mapAttribution, contains('OpenFreeMap'));
    expect(
      config('https://tiles.test/t.json', glyphs).mapAttribution,
      contains('OpenStreetMap'),
    );
    expect(config('https://tiles.test/t.json', glyphs).mapTiles, (
      tiles: 'https://tiles.test/t.json',
      glyphs: glyphs,
    ));
    expect(config('', '').showMapTilerLogo, isFalse);
    expect(
      config('https://api.maptiler.com/t.json?key=k', glyphs).showMapTilerLogo,
      isTrue,
    );
    for (final (tiles, glyphs) in [
      ('https://tiles.test/t.json', ''),
      ('http://tiles.test/t.json', glyphs),
      ('https://tiles.test/t.json', 'https://tiles.test/fonts'),
    ]) {
      expect(() => config(tiles, glyphs), throwsFormatException);
    }
  });
}
