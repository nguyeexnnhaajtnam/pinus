import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';

const mapFont = ['Noto Sans Regular'];
const mapBoldFont = ['Noto Sans Bold'];

/// Color as a MapLibre style value.
String mapColor(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// The flat Pinus map as a MapLibre style document.
///
/// [tiles] is a street map in the OpenMapTiles schema. Without it the style
/// draws the country shapes of MapLibre's public demo tiles.
String mapStyle(
  Brightness brightness, {
  ({String tiles, String glyphs})? tiles,
  String language = 'en',
}) {
  final colors = CherryMilk.map(brightness);
  return jsonEncode({
    'version': 8,
    'sources': {
      'base': {
        'type': 'vector',
        'url':
            tiles?.tiles ?? 'https://demotiles.maplibre.org/tiles/tiles.json',
      },
    },
    'glyphs':
        tiles?.glyphs ??
        'https://demotiles.maplibre.org/font/{fontstack}/{range}.pbf',
    'layers': tiles == null ? _countries(colors) : _streets(colors, language),
  });
}

Map<String, Object> _layer(
  String id,
  String type,
  String source, {
  required Map<String, Object> paint,
  Map<String, Object>? layout,
  Object? filter,
  double? from,
}) => {
  'id': id,
  'type': type,
  'source': 'base',
  'source-layer': source,
  'paint': paint,
  'layout': ?layout,
  'filter': ?filter,
  'minzoom': ?from,
};

Map<String, Object> _background(Color color) => {
  'id': 'background',
  'type': 'background',
  'paint': {'background-color': mapColor(color)},
};

/// A value that grows with the zoom level, as pairs of zoom and value.
List<Object> _byZoom(List<num> stops) => [
  'interpolate',
  ['exponential', 1.4],
  ['zoom'],
  ...stops,
];

Map<String, Object> _labelPaint(MapColors colors) => {
  'text-color': mapColor(colors.label),
  'text-halo-color': mapColor(colors.halo),
  'text-halo-width': 1.4,
};

List<Object> _countries(MapColors colors) => [
  _background(colors.water),
  _layer(
    'land',
    'fill',
    'countries',
    paint: {'fill-color': mapColor(colors.land)},
  ),
  _layer(
    'borders',
    'line',
    'countries',
    paint: {
      'line-color': mapColor(colors.border),
      'line-width': _byZoom([1, 0.5, 6, 1.5]),
    },
  ),
  _layer(
    'country-names',
    'symbol',
    'centroids',
    from: 2,
    layout: {
      'text-field': ['get', 'NAME'],
      'text-font': mapFont,
      'text-size': _byZoom([2, 11, 6, 16]),
      'text-max-width': 8,
    },
    paint: _labelPaint(colors),
  ),
];

List<Object> _streets(MapColors colors, String language) {
  final name = [
    'coalesce',
    ['get', 'name:$language'],
    ['get', 'name:latin'],
    ['get', 'name'],
  ];
  List<Object> kind(List<String> values) => [
    'match',
    ['get', 'class'],
    values,
    true,
    false,
  ];
  Map<String, Object> road(
    String id,
    List<String> values,
    Color color,
    double from,
    List<num> width,
  ) => _layer(
    id,
    'line',
    'transportation',
    from: from,
    filter: kind(values),
    layout: {'line-cap': 'round', 'line-join': 'round'},
    paint: {'line-color': mapColor(color), 'line-width': _byZoom(width)},
  );
  Map<String, Object> places(
    String id,
    List<String> values,
    double from,
    List<num> size, {
    bool bold = false,
  }) => _layer(
    id,
    'symbol',
    'place',
    from: from,
    filter: kind(values),
    layout: {
      'text-field': name,
      'text-font': bold ? mapBoldFont : mapFont,
      'text-size': _byZoom(size),
      'text-max-width': 8,
      'symbol-sort-key': [
        'coalesce',
        ['get', 'rank'],
        99,
      ],
    },
    paint: _labelPaint(colors),
  );
  return [
    _background(colors.land),
    _layer(
      'landcover',
      'fill',
      'landcover',
      filter: kind(['wood', 'grass', 'farmland', 'wetland']),
      paint: {'fill-color': mapColor(colors.green)},
    ),
    _layer(
      'built-up',
      'fill',
      'landuse',
      filter: kind(['residential', 'commercial', 'industrial', 'retail']),
      paint: {'fill-color': mapColor(colors.built), 'fill-opacity': 0.6},
    ),
    _layer(
      'parks',
      'fill',
      'park',
      paint: {'fill-color': mapColor(colors.green)},
    ),
    _layer(
      'water',
      'fill',
      'water',
      paint: {'fill-color': mapColor(colors.water)},
    ),
    _layer(
      'rivers',
      'line',
      'waterway',
      from: 8,
      paint: {
        'line-color': mapColor(colors.water),
        'line-width': _byZoom([8, 0.5, 18, 6]),
      },
    ),
    _layer(
      'buildings',
      'fill',
      'building',
      from: 14,
      paint: {'fill-color': mapColor(colors.built)},
    ),
    road(
      'paths',
      ['path', 'track', 'service'],
      colors.road,
      14,
      [14, 0.5, 18, 5],
    ),
    road('streets', ['minor'], colors.road, 12, [12, 0.5, 18, 14]),
    road(
      'avenues',
      ['secondary', 'tertiary'],
      colors.road,
      9,
      [9, 0.5, 18, 20],
    ),
    road(
      'main-roads',
      ['motorway', 'trunk', 'primary'],
      colors.mainRoad,
      5,
      [5, 0.5, 18, 24],
    ),
    _layer(
      'regions',
      'line',
      'boundary',
      from: 4,
      filter: [
        '==',
        ['get', 'admin_level'],
        4,
      ],
      paint: {
        'line-color': mapColor(colors.border),
        'line-width': 0.6,
        'line-dasharray': [3, 2],
      },
    ),
    _layer(
      'borders',
      'line',
      'boundary',
      filter: [
        'all',
        [
          '==',
          ['get', 'admin_level'],
          2,
        ],
        [
          '!=',
          ['get', 'maritime'],
          1,
        ],
      ],
      paint: {
        'line-color': mapColor(colors.border),
        'line-width': _byZoom([1, 0.5, 8, 1.8]),
      },
    ),
    _layer(
      'street-names',
      'symbol',
      'transportation_name',
      from: 14,
      layout: {
        'symbol-placement': 'line',
        'text-field': name,
        'text-font': mapFont,
        'text-size': 11,
      },
      paint: _labelPaint(colors),
    ),
    _layer(
      'water-names',
      'symbol',
      'water_name',
      layout: {
        'text-field': name,
        'text-font': mapFont,
        'text-size': 11,
        'text-max-width': 6,
      },
      paint: _labelPaint(colors),
    ),
    places(
      'areas',
      ['suburb', 'quarter', 'neighbourhood', 'village', 'hamlet'],
      11,
      [11, 10, 16, 14],
    ),
    places('towns', ['town'], 8, [8, 11, 14, 17]),
    places('cities', ['city'], 4, [4, 11, 12, 20], bold: true),
    places('countries', ['country'], 1, [1, 10, 7, 18], bold: true),
  ];
}
