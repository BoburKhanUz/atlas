import 'package:material_ui/material_ui.dart';

/// A Lucide icon (https://lucide.dev, ISC licence: Copyright (c) Lucide Icons
/// and Contributors; the licence text is in `assets/licenses/lucide.txt`).
/// The path data is copied unchanged from the official SVGs (24×24 box,
/// stroke 2, round caps and joins), so no icon package or font is needed.
@immutable
class LucideGlyph {
  const LucideGlyph._(this.name, this.paths, [this.circles = const [], this.rects = const []]) : filled = false;

  /// The same outline filled inside: a chosen state (an outfit
  /// saved), as the stroke-only Lucide set has no filled icons.
  const LucideGlyph._filled(this.name, this.paths) : circles = const [], rects = const [], filled = true;

  /// The Lucide name, as on lucide.dev.
  final String name;

  /// The `d` attribute of each `<path>`.
  final List<String> paths;

  /// Each `<circle>` as (cx, cy, r).
  final List<(double, double, double)> circles;

  /// Each `<rect>` as (x, y, width, height, rx).
  final List<(double, double, double, double, double)> rects;

  /// Filled inside as well as stroked.
  final bool filled;

  static const house = LucideGlyph._('house', [
    'M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8',
    'M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
  ]);

  static const shirt = LucideGlyph._('shirt', [
    'M20.38 3.46 16 2a4 4 0 0 1-8 0L3.62 3.46a2 2 0 0 0-1.34 2.23l.58 3.47a1 1 0 0 0 .99.84H6v10c0 1.1.9 2 2 2h8a2 2 0 0 0 2-2V10h2.15a1 1 0 0 0 .99-.84l.58-3.47a2 2 0 0 0-1.34-2.23',
  ]);

  static const layers = LucideGlyph._('layers', [
    'M12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83z',
    'M2 12a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 12',
    'M2 17a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 17',
  ]);

  static const userRound = LucideGlyph._('user-round', ['M20 21a8 8 0 0 0-16 0'], [(12, 8, 5)]);

  static const chevronLeft = LucideGlyph._('chevron-left', ['m15 18-6-6 6-6']);

  static const info = LucideGlyph._('info', ['M12 16v-4', 'M12 8h.01'], [(12, 12, 10)]);

  /// The app's language in the profile (M3).
  static const languages = LucideGlyph._('languages', [
    'm5 8 6 6',
    'm4 14 6-6 2-3',
    'M2 5h12',
    'M7 2h1',
    'm22 22-5-10-5 10',
    'M14 18h6',
  ]);

  static const messageCircle = LucideGlyph._('message-circle', ['M7.9 20A9 9 0 1 0 4 16.1L2 22Z']);

  static const clipboardPaste = LucideGlyph._(
    'clipboard-paste',
    [
      'M11 14h10',
      'M16 4h2a2 2 0 0 1 2 2v1.344',
      'm17 18 4-4-4-4',
      'M8 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 1.793-1.113',
    ],
    [],
    [(8, 2, 8, 4, 1)],
  );

  static const history = LucideGlyph._('history', [
    'M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8',
    'M3 3v5h5',
    'M12 7v5l4 2',
  ]);

  static const squarePen = LucideGlyph._('square-pen', [
    'M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7',
    'M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z',
  ]);

  static const ellipsis = LucideGlyph._('ellipsis', [], [(12, 12, 1), (19, 12, 1), (5, 12, 1)]);

  static const arrowUp = LucideGlyph._('arrow-up', ['m5 12 7-7 7 7', 'M12 19V5']);

  static const keyRound = LucideGlyph._(
    'key-round',
    [
      'M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z',
    ],
    [(16.5, 7.5, .5)],
  );

  static const sunMoon = LucideGlyph._('sun-moon', [
    'M12 2v2',
    'M13 8.129A4 4 0 0 1 15.873 11',
    'm19 5-1.256 1.256',
    'M20 12h2',
    'M9 8a5 5 0 1 0 7 7 7 7 0 1 1-7-7',
  ]);

  static const flag = LucideGlyph._('flag', [
    'M4 22V4a1 1 0 0 1 .4-.8A6 6 0 0 1 8 2c3 0 5 2 7.333 2q2 0 3.067-.8A1 1 0 0 1 20 4v10a1 1 0 0 1-.4.8A6 6 0 0 1 16 16c-3 0-5-2-8-2a6 6 0 0 0-4 1.528',
  ]);

  static const plus = LucideGlyph._('plus', ['M5 12h14', 'M12 5v14']);

  static const chevronRight = LucideGlyph._('chevron-right', ['m9 18 6-6-6-6']);

  static const chevronUp = LucideGlyph._('chevron-up', ['m18 15-6-6-6 6']);

  static const chevronDown = LucideGlyph._('chevron-down', ['m6 9 6 6 6-6']);

  static const mapPin = LucideGlyph._(
    'map-pin',
    ['M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0'],
    [(12, 10, 3)],
  );

  static const locateFixed = LucideGlyph._(
    'locate-fixed',
    ['M2 12h3', 'M19 12h3', 'M12 2v3', 'M12 19v3'],
    [(12, 12, 7), (12, 12, 3)],
  );

  static const briefcase = LucideGlyph._(
    'briefcase',
    ['M16 20V4a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16'],
    [],
    [(2, 6, 20, 14, 2)],
  );

  static const calendar = LucideGlyph._('calendar', ['M8 2v3', 'M16 2v3', 'M3 9h18'], [], [(3, 3, 18, 18, 2)]);

  static const refresh = LucideGlyph._('refresh-cw', [
    'M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8',
    'M21 3v5h-5',
    'M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16',
    'M8 16H3v5',
  ]);

  static const search = LucideGlyph._('search', ['m21 21-4.34-4.34'], [(11, 11, 8)]);

  static const palette = LucideGlyph._(
    'palette',
    ['M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z'],
    [(13.5, 6.5, .5), (17.5, 10.5, .5), (6.5, 12.5, .5), (8.5, 7.5, .5)],
  );

  static const _bookmark = [
    'M17 3a2 2 0 0 1 2 2v15a1 1 0 0 1-1.496.868l-4.512-2.578a2 2 0 0 0-1.984 0l-4.512 2.578A1 1 0 0 1 5 20V5a2 2 0 0 1 2-2z',
  ];
  static const bookmark = LucideGlyph._('bookmark', _bookmark);
  static const bookmarkFilled = LucideGlyph._filled('bookmark', _bookmark);

  static const bookmarkPlus = LucideGlyph._('bookmark-plus', [
    'M12 7v6',
    'M15 10H9',
    'M17 3a2 2 0 0 1 2 2v15a1 1 0 0 1-1.496.868l-4.512-2.578a2 2 0 0 0-1.984 0l-4.512 2.578A1 1 0 0 1 5 20V5a2 2 0 0 1 2-2z',
  ]);

  static const gem = LucideGlyph._('gem', ['M6 3h12l4 6-10 13L2 9Z', 'M11 3 8 9l4 13 4-13-3-6', 'M2 9h20']);

  static const heart = LucideGlyph._('heart', [
    'M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5',
  ]);

  static const plane = LucideGlyph._('plane', [
    'M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2',
  ]);

  static const sun = LucideGlyph._(
    'sun',
    [
      'M12 2v2',
      'M12 20v2',
      'm4.93 4.93 1.41 1.41',
      'm17.66 17.66 1.41 1.41',
      'M2 12h2',
      'M20 12h2',
      'm6.34 17.66-1.41 1.41',
      'm19.07 4.93-1.41 1.41',
    ],
    [(12, 12, 4)],
  );

  static const cloudSun = LucideGlyph._('cloud-sun', [
    'M12 2v2',
    'm4.93 4.93 1.41 1.41',
    'M20 12h2',
    'm19.07 4.93-1.41 1.41',
    'M15.947 12.65a4 4 0 0 0-5.925-4.128',
    'M13 22H7a5 5 0 1 1 4.9-6H13a3 3 0 0 1 0 6',
  ]);

  static const cloud = LucideGlyph._('cloud', ['M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9']);

  static const cloudRain = LucideGlyph._('cloud-rain', [
    'M4 14.899A7 7 0 1 1 15.71 8h1.79a4.5 4.5 0 0 1 2.5 8.242',
    'M16 14v6',
    'M8 14v6',
    'M12 16v6',
  ]);

  static const cloudLightning = LucideGlyph._('cloud-lightning', [
    'M6 16.326A7 7 0 1 1 15.71 8h1.79a4.5 4.5 0 0 1 .5 8.973',
    'm13 12-3 5h4l-3 5',
  ]);

  static const snowflake = LucideGlyph._('snowflake', [
    'm10 20-1.25-2.5L6 18',
    'M10 4 8.75 6.5 6 6',
    'm14 20 1.25-2.5L18 18',
    'm14 4 1.25 2.5L18 6',
    'm17 21-3-6h-4',
    'm17 3-3 6 1.5 3',
    'M2 12h6.5L10 9',
    'm20 10-1.5 2 1.5 2',
    'M22 12h-6.5L14 15',
    'm4 10 1.5 2L4 14',
    'm7 21 3-6-1.5-3',
    'm7 3 3 6h4',
  ]);

  static const cloudFog = LucideGlyph._('cloud-fog', [
    'M4 14.899A7 7 0 1 1 15.71 8h1.79a4.5 4.5 0 0 1 2.5 8.242',
    'M16 17H7',
    'M17 21H9',
  ]);

  static const thermometer = LucideGlyph._('thermometer', ['M14 4v10.54a4 4 0 1 1-4 0V4a2 2 0 0 1 4 0']);

  static const contrast = LucideGlyph._('contrast', ['M12 18a6 6 0 0 0 0-12z'], [(12, 12, 10)]);

  static const wind = LucideGlyph._('wind', [
    'M12.8 19.6A2 2 0 1 0 14 16H2',
    'M17.5 8a2.5 2.5 0 1 1 2 4H2',
    'M9.8 4.4A2 2 0 1 1 11 8H2',
  ]);

  static const shield = LucideGlyph._('shield', [
    'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
  ]);

  static const fileText = LucideGlyph._('file-text', [
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M14 2v5a1 1 0 0 0 1 1h5',
    'M10 9H8',
    'M16 13H8',
    'M16 17H8',
  ]);

  static const fileQuestionMark = LucideGlyph._('file-question-mark', [
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M9 9.5a3 2.5 0 0 1 6 0c0 2-2 2-3 3.5',
    'M12 17h.01',
  ]);

  static const searchX = LucideGlyph._('search-x', ['m13.5 8.5-5 5', 'm8.5 8.5 5 5', 'm21 21-4.3-4.3'], [(11, 11, 8)]);

  static const wifiOff = LucideGlyph._('wifi-off', [
    'M12 20h.01',
    'M8.5 16.429a5 5 0 0 1 7 0',
    'M5 12.859a10 10 0 0 1 5.17-2.69',
    'M19 12.859a10 10 0 0 0-2.007-1.523',
    'M2 8.82a15 15 0 0 1 4.177-2.643',
    'M22 8.82a15 15 0 0 0-11.288-3.764',
    'm2 2 20 20',
  ]);

  static const cloudOff = LucideGlyph._('cloud-off', [
    'M10.94 5.274A7 7 0 0 1 15.71 10h1.79a4.5 4.5 0 0 1 4.222 6.057',
    'M18.796 18.81A4.5 4.5 0 0 1 17.5 19H9A7 7 0 0 1 5.79 5.78',
    'm2 2 20 20',
  ]);

  static const fileWarning = LucideGlyph._('file-warning', [
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M12 9v4',
    'M12 17h.01',
  ]);

  static const slidersHorizontal = LucideGlyph._('sliders-horizontal', [
    'M10 5H3',
    'M12 19H3',
    'M14 3v4',
    'M16 17v4',
    'M21 12h-9',
    'M21 19h-5',
    'M21 5h-7',
    'M8 10v4',
    'M8 12H3',
  ]);

  static const sparkles = LucideGlyph._('sparkles', [
    'M9.937 15.5A2 2 0 0 0 8.5 14.063l-6.135-1.582a.5.5 0 0 1 0-.962L8.5 9.936A2 2 0 0 0 9.937 8.5l1.582-6.135a.5.5 0 0 1 .963 0L14.063 8.5A2 2 0 0 0 15.5 9.937l6.135 1.581a.5.5 0 0 1 0 .964L15.5 14.063a2 2 0 0 0-1.437 1.437l-1.582 6.135a.5.5 0 0 1-.963 0z',
    'M20 3v4',
    'M22 5h-4',
    'M4 17v2',
    'M5 18H3',
  ]);

  static const smartphone = LucideGlyph._('smartphone', ['M12 18h.01'], [], [(6, 2, 12, 20, 2)]);

  static const _phone = [
    'M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.6l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384',
  ];
  static const phone = LucideGlyph._('phone', _phone);

  static const logOut = LucideGlyph._('log-out', [
    'm16 17 5-5-5-5',
    'M21 12H9',
    'M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4',
  ]);

  static const send = LucideGlyph._('send', [
    'M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z',
    'm21.854 2.147-10.94 10.939',
  ]);

  /// Lucide `share-2`: the outfit picture's share button (R2).
  static const share = LucideGlyph._(
    'share-2',
    ['M8.59 13.51 15.42 17.49', 'M15.41 6.51 8.59 10.49'],
    [(18, 5, 3), (6, 12, 3), (18, 19, 3)],
  );

  static const mail = LucideGlyph._('mail', ['m22 7-8.991 5.727a2 2 0 0 1-2.009 0L2 7'], [], [(2, 4, 20, 16, 2)]);

  static const circleHelp = LucideGlyph._(
    'circle-question-mark',
    ['M9 9.5a3 2.5 0 0 1 6 0c0 2-2 2-3 3.5', 'M12 17h.01'],
    [(12, 12, 10)],
  );

  static const shieldCheck = LucideGlyph._('shield-check', [
    'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
    'm9 12 2 2 4-4',
  ]);

  static const check = LucideGlyph._('check', ['M20 6 9 17l-5-5']);

  static const x = LucideGlyph._('x', ['M18 6 6 18', 'm6 6 12 12']);

  static const circleAlert = LucideGlyph._('circle-alert', ['M12 8v4', 'M12 16h.01'], [(12, 12, 10)]);

  static const triangleAlert = LucideGlyph._('triangle-alert', [
    'm21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3',
    'M12 9v4',
    'M12 17h.01',
  ]);

  static const _thumbsUp = [
    'M7 10v12',
    'M15 5.88 14 10h5.83a2 2 0 0 1 1.92 2.56l-2.33 8A2 2 0 0 1 17.5 22H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h2.76a2 2 0 0 0 1.79-1.11L12 2a3.13 3.13 0 0 1 3 3.88Z',
  ];
  static const thumbsUp = LucideGlyph._('thumbs-up', _thumbsUp);
  // The gap sits just right of the cuff line (x 7, stroke 2).
  static const _thumbsDown = [
    'M17 14V2',
    'M9 18.12 10 14H4.17a2 2 0 0 1-1.92-2.56l2.33-8A2 2 0 0 1 6.5 2H20a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2.76a2 2 0 0 0-1.79 1.11L12 22a3.13 3.13 0 0 1-3-3.88Z',
  ];
  static const thumbsDown = LucideGlyph._('thumbs-down', _thumbsDown);
  // The gap sits just left of the cuff line (x 17, stroke 2).
  static const circleCheck = LucideGlyph._('circle-check', ['m9 12 2 2 4-4'], [(12, 12, 10)]);

  /// "Shikoyat qilish" (R4): a pennant on its pole.
  static const flagTriangleRight = LucideGlyph._('flag-triangle-right', [
    'M6 22V2.8a.8.8 0 0 1 1.17-.71l11.38 5.69a.8.8 0 0 1 0 1.44L6 15.5',
  ]);

  static const pencil = LucideGlyph._('pencil', [
    'M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z',
    'm15 5 4 4',
  ]);

  static const trash = LucideGlyph._('trash', [
    'M10 11v6',
    'M14 11v6',
    'M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6',
    'M3 6h18',
    'M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2',
  ]);

  static const lock = LucideGlyph._('lock', ['M7 11V7a5 5 0 0 1 10 0v4'], [], [(3, 11, 18, 11, 2)]);

  static const eye = LucideGlyph._(
    'eye',
    ['M2.062 12.348a1 1 0 0 1 0-.696 10.75 10.75 0 0 1 19.876 0 1 1 0 0 1 0 .696 10.75 10.75 0 0 1-19.876 0'],
    [(12, 12, 3)],
  );

  static const eyeOff = LucideGlyph._('eye-off', [
    'M10.733 5.076a10.744 10.744 0 0 1 11.205 6.575 1 1 0 0 1 0 .696 10.747 10.747 0 0 1-1.444 2.49',
    'M14.084 14.158a3 3 0 0 1-4.242-4.242',
    'M17.479 17.499a10.75 10.75 0 0 1-15.417-5.151 1 1 0 0 1 0-.696 10.75 10.75 0 0 1 4.446-5.143',
    'm2 2 20 20',
  ]);

  static const camera = LucideGlyph._(
    'camera',
    [
      'M13.997 4a2 2 0 0 1 1.76 1.05l.486.9A2 2 0 0 0 18.003 7H20a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2h1.997a2 2 0 0 0 1.759-1.048l.489-.904A2 2 0 0 1 10.004 4z',
    ],
    [(12, 13, 3)],
  );

  static const image = LucideGlyph._('image', ['m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21'], [(9, 9, 2)], [
    (3, 3, 18, 18, 2),
  ]);

  /// The maintenance screen (lucide-react 0.525.0).
  static const wrench = LucideGlyph._('wrench', [
    'M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z',
  ]);

  // The SVG's <line> elements are written as paths (same points).
  static const imageOff = LucideGlyph._('image-off', [
    'M2 2L22 22',
    'M10.41 10.41a2 2 0 1 1-2.83-2.83',
    'M13.5 13.5L6 21',
    'M18 12L21 15',
    'M3.59 3.59A1.99 1.99 0 0 0 3 5v14a2 2 0 0 0 2 2h14c.55 0 1.052-.22 1.41-.59',
    'M21 15V5a2 2 0 0 0-2-2H9',
  ]);

  static const chartColumn = LucideGlyph._('chart-column', [
    'M3 3v16a2 2 0 0 0 2 2h16',
    'M18 17V9',
    'M13 17V5',
    'M8 17v-3',
  ]);

  static const lightbulb = LucideGlyph._('lightbulb', [
    'M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5',
    'M9 18h6',
    'M10 22h4',
  ]);

  static const bell = LucideGlyph._('bell', [
    'M10.268 21a2 2 0 0 0 3.464 0',
    'M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326',
  ]);

  static const clock = LucideGlyph._('clock', ['M12 6v6l4 2'], [(12, 12, 10)]);
  static const shoppingBag = LucideGlyph._('shopping-bag', [
    'M16 10a4 4 0 0 1-8 0',
    'M3.103 6.034h17.794',
    'M3.4 5.467a2 2 0 0 0-.4 1.2V20a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6.667a2 2 0 0 0-.4-1.2l-2-2.667A2 2 0 0 0 17 2H7a2 2 0 0 0-1.6.8z',
  ]);
  static const circle = LucideGlyph._('circle', [], [(12, 12, 10)]);
  static const circleX = LucideGlyph._('circle-x', ['m15 9-6 6', 'm9 9 6 6'], [(12, 12, 10)]);
  static const puzzle = LucideGlyph._('puzzle', [
    'M15.39 4.39a1 1 0 0 0 1.68-.474 2.5 2.5 0 1 1 3.014 3.015 1 1 0 0 0-.474 1.68l1.683 1.682a2.414 2.414 0 0 1 0 3.414L19.61 15.39a1 1 0 0 1-1.68-.474 2.5 2.5 0 1 0-3.014 3.015 1 1 0 0 1 .474 1.68l-1.683 1.682a2.414 2.414 0 0 1-3.414 0L8.61 19.61a1 1 0 0 0-1.68.474 2.5 2.5 0 1 1-3.014-3.015 1 1 0 0 0 .474-1.68l-1.683-1.682a2.414 2.414 0 0 1 0-3.414L4.39 8.61a1 1 0 0 1 1.68.474 2.5 2.5 0 1 0 3.014-3.015 1 1 0 0 1-.474-1.68l1.683-1.682a2.414 2.414 0 0 1 3.414 0z',
  ]);
  static const copy = LucideGlyph._(
    'copy',
    ['M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2'],
    [],
    [(8, 8, 14, 14, 2)],
  );
  static const footprints = LucideGlyph._('footprints', [
    'M4 16v-2.38C4 11.5 2.97 10.5 3 8c.03-2.72 1.49-6 4.5-6C9.37 2 10 3.8 10 5.5c0 3.11-2 5.66-2 8.68V16a2 2 0 1 1-4 0Z',
    'M20 20v-2.38c0-2.12 1.03-3.12 1-5.62-.03-2.72-1.49-6-4.5-6C14.63 6 14 7.8 14 9.5c0 3.11 2 5.66 2 8.68V20a2 2 0 1 0 4 0Z',
    'M16 17h4',
    'M4 13h4',
  ]);
  static const crop = LucideGlyph._('crop', ['M6 2v14a2 2 0 0 0 2 2h14', 'M18 22V8a2 2 0 0 0-2-2H2']);
  static const loaderCircle = LucideGlyph._('loader-circle', ['M21 12a9 9 0 1 1-6.219-8.56']);

  /// The whole drawing in the 24×24 box (cached: the data never changes).
  Path get outline => _outlines.putIfAbsent(name, () {
    final p = Path();
    for (final d in paths) {
      p.addPath(svgPath(d), Offset.zero);
    }
    for (final (x, y, r) in circles) {
      p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    }
    for (final (x, y, w, h, r) in rects) {
      p.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)));
    }
    return p;
  });

  static final _outlines = <String, Path>{};

  @override
  String toString() => 'LucideGlyph($name${filled ? ', filled' : ''})';
}

/// Draws a [LucideGlyph] as Lucide does: a [size] square, strokes scaled
/// from 2 in the 24 box, round caps and joins. Decorative (the label next
/// to it is what screen readers read).
class LucideIcon extends StatelessWidget {
  const LucideIcon(this.glyph, {super.key, this.size = 24, required this.color, this.fill, this.stroke = 2});

  final LucideGlyph glyph;
  final double size;
  final Color color;

  /// Paints the inside of the shapes under the lines (the open tab).
  final Color? fill;

  /// The width of the lines in the 24 box.
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _LucidePainter(glyph, color, fill, stroke)),
    );
  }
}

class _LucidePainter extends CustomPainter {
  _LucidePainter(this.glyph, this.color, this.fill, this.stroke);
  final LucideGlyph glyph;
  final Color color;
  final Color? fill;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas
      ..save()
      ..scale(scale);
    if (fill case final fill?) {
      canvas.drawPath(
        glyph.outline,
        Paint()
          ..color = fill
          ..isAntiAlias = true,
      );
    }
    if (glyph.filled) {
      canvas.drawPath(
        glyph.outline,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
    }
    canvas.drawPath(
      glyph.outline,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LucidePainter old) =>
      old.glyph != glyph || old.color != color || old.fill != fill || old.stroke != stroke;
}

/// A [Path] from SVG path data (the `d` attribute): M, L, H, V, C, Q, A and Z
/// (all the Lucide icons used here need), absolute and relative, with SVG's compact number forms
/// (".5", "1-1", arc flags without spaces). Anything else is a
/// [FormatException], never a wrong drawing.
Path svgPath(String d) {
  final path = Path();
  final reader = _PathReader(d);
  var cmd = '';
  var current = Offset.zero;
  var start = Offset.zero;

  while (reader.skipSpace()) {
    if (reader.atCommand) {
      cmd = reader.command();
    } else if (cmd.isEmpty) {
      throw FormatException('SVG path must start with a command', d);
    } else if (cmd == 'M') {
      cmd = 'L'; // numbers after a moveto are linetos
    } else if (cmd == 'm') {
      cmd = 'l';
    } else if (cmd == 'Z' || cmd == 'z') {
      throw FormatException('numbers after Z', d);
    }
    final rel = cmd == cmd.toLowerCase();
    Offset pt(double x, double y) => rel ? current + Offset(x, y) : Offset(x, y);
    switch (cmd.toUpperCase()) {
      case 'M':
        current = pt(reader.number(), reader.number());
        start = current;
        path.moveTo(current.dx, current.dy);
      case 'L':
        current = pt(reader.number(), reader.number());
        path.lineTo(current.dx, current.dy);
      case 'H':
        final x = reader.number();
        current = Offset(rel ? current.dx + x : x, current.dy);
        path.lineTo(current.dx, current.dy);
      case 'V':
        final y = reader.number();
        current = Offset(current.dx, rel ? current.dy + y : y);
        path.lineTo(current.dx, current.dy);
      case 'C':
        final c1 = pt(reader.number(), reader.number());
        final c2 = pt(reader.number(), reader.number());
        final end = pt(reader.number(), reader.number());
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        current = end;
      case 'Q':
        final c = pt(reader.number(), reader.number());
        final end = pt(reader.number(), reader.number());
        path.quadraticBezierTo(c.dx, c.dy, end.dx, end.dy);
        current = end;
      case 'A':
        final rx = reader.number().abs();
        final ry = reader.number().abs();
        final rotation = reader.number();
        final largeArc = reader.flag();
        final sweep = reader.flag();
        final end = pt(reader.number(), reader.number());
        // On screen (y down) SVG's positive-angle sweep is clockwise.
        path.arcToPoint(
          end,
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
        current = end;
      case 'Z':
        path.close();
        current = start;
      default:
        throw FormatException('unsupported SVG path command "$cmd"', d);
    }
  }
  return path;
}

class _PathReader {
  _PathReader(this.d);
  final String d;
  int i = 0;

  static final _number = RegExp(r'[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?');

  /// Skips spaces and commas; false at the end.
  bool skipSpace() {
    while (i < d.length && ' ,\t\n\r'.contains(d[i])) {
      i++;
    }
    return i < d.length;
  }

  bool get atCommand => RegExp('[A-Za-z]').hasMatch(d[i]);

  String command() => d[i++];

  double number() {
    skipSpace();
    final m = _number.matchAsPrefix(d, i);
    if (m == null) throw FormatException('expected a number', d, i);
    i = m.end;
    return double.parse(m[0]!);
  }

  /// An arc flag: a single "0" or "1", which may touch the next number.
  bool flag() {
    skipSpace();
    if (i >= d.length || (d[i] != '0' && d[i] != '1')) throw FormatException('expected an arc flag', d, i);
    return d[i++] == '1';
  }
}
