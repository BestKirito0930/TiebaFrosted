import 'dart:math' as math;

import 'package:prism_ui/icons/glyph.dart';

/// Minimalist 24×24 single-stroke centerline icons dedicated to settings pages.
///
/// Every path traces stroke centerlines (never filled outer contours) so
/// [GlyphPainter] renders crisp, uniform 1.8px lines at 16–24dp without
/// double-stroke blurring.
abstract final class SettingsGlyphs {
  // ---------------------------------------------------------------------------
  // Primary (level-1) settings entries (15)
  // ---------------------------------------------------------------------------

  /// Account card / Account management.
  static const account = Glyph([
    GlyphCircle(12, 7.8, 3.6),
    GlyphPath(
      'M5.2 18.8C5.2 15.5 8.1 13.8 12 13.8C15.9 13.8 18.8 15.5 18.8 18.8'
      'C18.8 19.6 18.1 20.2 17.3 20.2H6.7C5.9 20.2 5.2 19.6 5.2 18.8Z',
    ),
  ]);

  /// Theme & appearance (MD Glass): layered translucent squircle cards.
  static const appearance = Glyph([
    GlyphBox(3.8, 6.2, 16.4, 19.8, 3.4),
    GlyphPolyline([
      GlyphVertex(7.8, 6.2),
      GlyphVertex(7.8, 4.4, 2.2),
      GlyphVertex(20.2, 4.4, 2.8),
      GlyphVertex(20.2, 15.8, 2.6),
      GlyphVertex(16.4, 15.8),
    ], role: GlyphRole.line),
  ]);

  /// Background & profile cover: squircle frame, gentle hill, sun dot.
  static const wallpaper = Glyph([
    GlyphBox(3.6, 4.6, 20.4, 19.4, 3.2),
    GlyphCircle(8.6, 9.2, 1.35, role: GlyphRole.detail, solid: true),
    GlyphPath(
      'M5.2 17.4L9.2 13.4C9.9 12.7 11.0 12.7 11.7 13.4L13.5 15.2'
      'L15.6 12.6C16.2 11.9 17.2 11.9 17.8 12.6L19.0 14.0',
      role: GlyphRole.detail,
    ),
  ]);

  /// Typography & font scale: clean geometric "Tt" centerlines.
  static const typography = Glyph([
    GlyphPolyline([
      GlyphVertex(3.6, 6.2),
      GlyphVertex(13.6, 6.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.6, 6.2),
      GlyphVertex(8.6, 18.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(17.2, 9.8),
      GlyphVertex(17.2, 17.0, 1.8),
      GlyphVertex(19.4, 18.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.2, 12.6),
      GlyphVertex(19.4, 12.6),
    ], role: GlyphRole.line),
  ]);

  /// Layout & navigation: screen with side rail divider and floating dock pill.
  static const layout = Glyph([
    GlyphBox(3.4, 4.6, 20.6, 19.4, 3.0, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.8, 4.8),
      GlyphVertex(8.8, 19.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.2, 15.8),
      GlyphVertex(17.2, 15.8),
    ], role: GlyphRole.line),
  ]);

  /// Browsing & display: open symmetric book pages.
  static const reading = Glyph([
    GlyphPath(
      'M12 6.8C10.1 5.4 7.4 4.8 4.4 5.2C3.8 5.3 3.4 5.8 3.4 6.4V17.4'
      'C3.4 18.1 4.0 18.6 4.7 18.5C7.6 18.1 10.1 18.6 12 19.8Z',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M12 6.8C13.9 5.4 16.6 4.8 19.6 5.2C20.2 5.3 20.6 5.8 20.6 6.4V17.4'
      'C20.6 18.1 20.0 18.6 19.3 18.5C16.4 18.1 13.9 18.6 12 19.8Z',
      role: GlyphRole.line,
    ),
  ]);

  /// Comment style: speech bubble with two balanced short lines.
  static const commentStyle = Glyph([
    GlyphPath(
      'M4.0 7.2C4.0 5.4 5.4 4.0 7.2 4.0H16.8C18.6 4.0 20.0 5.4 20.0 7.2V13.6'
      'C20.0 15.4 18.6 16.8 16.8 16.8H9.8L5.4 20.0C4.7 20.5 4.0 20.0 4.0 19.2Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.4, 8.8),
      GlyphVertex(15.6, 8.8),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.4, 12.2),
      GlyphVertex(13.2, 12.2),
    ], role: GlyphRole.detail),
  ]);

  /// Interaction & habits: stacked minimalist toggle pills.
  static const interaction = Glyph([
    GlyphBox(3.8, 4.6, 20.2, 10.2, 2.8, role: GlyphRole.line),
    GlyphCircle(17.2, 7.4, 1.35, role: GlyphRole.line, solid: true),
    GlyphBox(3.8, 13.8, 20.2, 19.4, 2.8, role: GlyphRole.line),
    GlyphCircle(6.8, 16.6, 1.35, role: GlyphRole.line, solid: true),
  ]);

  /// Blocklist & content shield: curved shield with subtle check detail.
  static const shield = Glyph([
    GlyphPath(
      'M12 3.4L19.0 6.1C19.5 6.3 19.8 6.8 19.8 7.3V11.6'
      'C19.8 15.8 16.7 19.1 12 20.6C7.3 19.1 4.2 15.8 4.2 11.6V7.3'
      'C4.2 6.8 4.5 6.3 5.0 6.1L12 3.4Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.9, 12.1),
      GlyphVertex(11.1, 14.3, 0.4),
      GlyphVertex(15.4, 9.8),
    ], role: GlyphRole.detail),
  ]);

  /// Auto check-in: calendar with top pegs and centered checkmark.
  static const checkIn = Glyph([
    GlyphBox(3.8, 5.8, 20.2, 19.8, 3.0),
    GlyphPolyline([
      GlyphVertex(8.4, 3.4),
      GlyphVertex(8.4, 5.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.6, 3.4),
      GlyphVertex(15.6, 5.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.6, 13.0),
      GlyphVertex(11.0, 15.4, 0.4),
      GlyphVertex(15.6, 10.4),
    ], role: GlyphRole.detail),
  ]);

  /// Notifications: rounded dome bell + clapper arc.
  static const notification = Glyph([
    GlyphPath(
      'M12 3.8C8.6 3.8 6.2 6.3 6.2 9.8V13.4C6.2 14.4 5.8 15.3 5.0 16.0'
      'L4.3 16.6C3.9 17.0 4.2 17.6 4.7 17.6H19.3C19.8 17.6 20.1 17.0 19.7 16.6'
      'L19.0 16.0C18.2 15.3 17.8 14.4 17.8 13.4V9.8C17.8 6.3 15.4 3.8 12 3.8Z',
    ),
    GlyphArc(12, 17.8, 2.5, math.pi * 0.14, math.pi * 0.72, role: GlyphRole.line),
  ]);

  /// Storage, cache & data: three-tier database stack.
  static const storage = Glyph([
    GlyphOval(4.6, 3.8, 19.4, 9.0, role: GlyphRole.line),
    GlyphPath(
      'M4.6 6.4V17.4C4.6 18.8 7.9 20.0 12 20.0C16.1 20.0 19.4 18.8 19.4 17.4V6.4',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M4.6 11.9C4.6 13.3 7.9 14.5 12 14.5C16.1 14.5 19.4 13.3 19.4 11.9',
      role: GlyphRole.line,
    ),
  ]);

  /// App update: balanced circular badge with centered upward arrow.
  static const update = Glyph([
    GlyphCircle(12, 12, 8.4, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 16.0),
      GlyphVertex(12, 8.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.8, 11.4),
      GlyphVertex(12, 8.2, 0.4),
      GlyphVertex(15.2, 11.4),
    ], role: GlyphRole.line),
  ]);

  /// About & guide: circle with centered info dot and stem.
  static const about = Glyph([
    GlyphCircle(12, 12, 8.4),
    GlyphCircle(12, 8.0, 0.95, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12, 11.4),
      GlyphVertex(12, 16.2),
    ], role: GlyphRole.detail),
  ]);

  /// Support / Donate: balanced minimal heart.
  static const support = Glyph([
    GlyphPath(
      'M12 19.6C12 19.6 3.6 14.3 3.6 8.8C3.6 6.1 5.7 4.2 8.2 4.2'
      'C9.9 4.2 11.2 5.0 12 6.3C12.8 5.0 14.1 4.2 15.8 4.2'
      'C18.3 4.2 20.4 6.1 20.4 8.8C20.4 14.3 12 19.6 12 19.6Z',
    ),
  ]);

  // ---------------------------------------------------------------------------
  // Secondary (level-2) settings entries (15)
  // ---------------------------------------------------------------------------

  /// Generic settings gear: clean rounded 6-lobe outline + inner ring.
  static const settings = Glyph([
    GlyphPath(
      'M10.4 3.4H13.6L14.2 5.8C14.8 6.0 15.4 6.3 15.9 6.7L18.2 5.9L19.8 8.7'
      'L18.0 10.4C18.1 11.0 18.1 11.6 18.1 12.0C18.1 12.4 18.1 13.0 18.0 13.6'
      'L19.8 15.3L18.2 18.1L15.9 17.3C15.4 17.7 14.8 18.0 14.2 18.2L13.6 20.6'
      'H10.4L9.8 18.2C9.2 18.0 8.6 17.7 8.1 17.3L5.8 18.1L4.2 15.3L6.0 13.6'
      'C5.9 13.0 5.9 12.4 5.9 12.0C5.9 11.6 5.9 11.0 6.0 10.4L4.2 8.7L5.8 5.9'
      'L8.1 6.7C8.6 6.3 9.2 6.0 9.8 5.8L10.4 3.4Z',
    ),
    GlyphCircle(12, 12, 3.0, role: GlyphRole.detail),
  ]);

  /// Dark mode / AMOLED black: plump minimal crescent moon.
  static const darkMode = Glyph([
    GlyphPath(
      'M19.2 14.6A7.8 7.8 0 1 1 9.4 4.8A6.3 6.3 0 0 0 19.2 14.6Z',
    ),
  ]);

  /// Contrast level: circle split with filled right half.
  static const contrast = Glyph([
    GlyphCircle(12, 12, 8.2, role: GlyphRole.line),
    GlyphPath('M12 3.8A8.2 8.2 0 0 1 12 20.2Z', role: GlyphRole.line, solid: true),
  ]);

  /// Color swatch / Accent color: clean droplet with inner glint.
  static const colorSwatch = Glyph([
    GlyphPath(
      'M12 3.6C12 3.6 5.6 10.4 5.6 14.4A6.4 6.4 0 0 0 18.4 14.4'
      'C18.4 10.4 12 3.6 12 3.6Z',
    ),
    GlyphArc(12, 14.4, 3.4, math.pi * 0.62, math.pi * 0.34, role: GlyphRole.detail),
  ]);

  /// Liquid glass / M3 frosted glass: squircle pane with diagonal sheen lines.
  static const glass = Glyph([
    GlyphBox(4.0, 4.0, 20.0, 20.0, 4.0, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.8, 13.0),
      GlyphVertex(13.0, 7.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(11.6, 16.4),
      GlyphVertex(16.4, 11.6),
    ], role: GlyphRole.line),
  ]);

  /// Corner radius: right-angle frame whose upper-right corner smoothly rounds.
  static const corners = Glyph([
    GlyphPath(
      'M4.8 19.2V11.2C4.8 7.6 7.6 4.8 11.2 4.8H19.2',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(11.2, 19.2),
      GlyphVertex(19.2, 19.2),
      GlyphVertex(19.2, 11.2),
    ], role: GlyphRole.line),
    GlyphCircle(11.2, 11.2, 1.35, role: GlyphRole.line, solid: true),
  ]);

  /// Motion / Reduce motion: moving orb with two concentric trail arcs.
  static const motion = Glyph([
    GlyphCircle(15.4, 12.0, 4.4),
    GlyphArc(11.0, 12.0, 4.4, math.pi * 0.66, math.pi * 0.68, role: GlyphRole.line),
    GlyphArc(7.6, 12.0, 4.4, math.pi * 0.68, math.pi * 0.64, role: GlyphRole.line),
  ]);

  /// Tablet mode: landscape tablet frame with side rail divider.
  static const tablet = Glyph([
    GlyphBox(3.0, 4.8, 21.0, 19.2, 3.0, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.6, 5.0),
      GlyphVertex(8.6, 19.0),
    ], role: GlyphRole.line),
  ]);

  /// Dock layout style: screen outline with floating bottom pill.
  static const dock = Glyph([
    GlyphBox(3.2, 5.0, 20.8, 19.0, 3.0, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.4, 15.2),
      GlyphVertex(16.6, 15.2),
    ], role: GlyphRole.line),
  ]);

  /// Predictive back gesture: left screen edge with inward swipe arrow.
  static const gestureBack = Glyph([
    GlyphPolyline([
      GlyphVertex(4.4, 5.0),
      GlyphVertex(4.4, 19.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(19.4, 12.0),
      GlyphVertex(9.4, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.4, 8.0),
      GlyphVertex(9.4, 12.0, 0.4),
      GlyphVertex(13.4, 16.0),
    ], role: GlyphRole.line),
  ], matchTextDirection: true);

  /// Data saver / No-image mode: image frame with peak crossed by a slash.
  static const mediaSaver = Glyph([
    GlyphPath(
      'M9.0 4.8H17.2C18.9 4.8 20.2 6.1 20.2 7.8V16.0',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M16.2 19.2H6.8C5.1 19.2 3.8 17.9 3.8 16.2V8.8',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M4.4 16.8L8.4 12.8C9.0 12.2 10.0 12.2 10.6 12.8L12.6 14.8',
      role: GlyphRole.line,
    ),
    GlyphCircle(15.2, 9.2, 1.1, role: GlyphRole.line, solid: true),
    GlyphPolyline([
      GlyphVertex(3.6, 3.6),
      GlyphVertex(20.4, 20.4),
    ], role: GlyphRole.line),
  ]);

  /// Network / Diagnostics: clean globe with equator and meridian ellipse.
  static const network = Glyph([
    GlyphCircle(12, 12, 8.4, role: GlyphRole.line),
    GlyphOval(8.4, 3.6, 15.6, 20.4, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(3.8, 12.0),
      GlyphVertex(20.2, 12.0),
    ], role: GlyphRole.line),
  ]);

  /// Local backup & restore: archive box with lid and subtle handle line.
  static const backup = Glyph([
    GlyphBox(3.4, 4.4, 20.6, 8.6, 1.6, role: GlyphRole.line),
    GlyphPath(
      'M5.0 8.6V17.4C5.0 18.8 6.2 20.0 7.6 20.0H16.4C17.8 20.0 19.0 18.8 19.0 17.4V8.6',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(9.6, 13.2),
      GlyphVertex(14.4, 13.2),
    ], role: GlyphRole.line),
  ]);

  /// Incognito reading / browsing: brimmed hat over minimal spectacles.
  static const incognito = Glyph([
    GlyphPolyline([
      GlyphVertex(3.2, 11.4),
      GlyphVertex(20.8, 11.4),
    ], role: GlyphRole.line),
    GlyphPath(
      'M6.2 11.4L7.4 6.2C7.6 5.2 8.5 4.6 9.5 4.6H14.5C15.5 4.6 16.4 5.2 16.6 6.2L17.8 11.4',
      role: GlyphRole.line,
    ),
    GlyphCircle(7.6, 16.8, 2.6, role: GlyphRole.line),
    GlyphCircle(16.4, 16.8, 2.6, role: GlyphRole.line),
    GlyphArc(12.0, 17.0, 2.0, math.pi * 1.15, math.pi * 0.70, role: GlyphRole.line),
  ]);

  /// Desktop app icon selector: 2×2 grid with one circular tile.
  static const appIcon = Glyph([
    GlyphBox(4.0, 4.0, 10.6, 10.6, 2.0, role: GlyphRole.line),
    GlyphCircle(16.7, 7.3, 3.3, role: GlyphRole.line),
    GlyphBox(4.0, 13.4, 10.6, 20.0, 2.0, role: GlyphRole.line),
    GlyphBox(13.4, 13.4, 20.0, 20.0, 2.0, role: GlyphRole.line),
  ]);

  /// Complete ordered catalog of all 30 settings icons for previews and QA.
  static const List<(String name, Glyph glyph)> catalog = [
    ('account', account),
    ('appearance', appearance),
    ('wallpaper', wallpaper),
    ('typography', typography),
    ('layout', layout),
    ('reading', reading),
    ('commentStyle', commentStyle),
    ('interaction', interaction),
    ('shield', shield),
    ('checkIn', checkIn),
    ('notification', notification),
    ('storage', storage),
    ('update', update),
    ('about', about),
    ('support', support),
    ('settings', settings),
    ('darkMode', darkMode),
    ('contrast', contrast),
    ('colorSwatch', colorSwatch),
    ('glass', glass),
    ('corners', corners),
    ('motion', motion),
    ('tablet', tablet),
    ('dock', dock),
    ('gestureBack', gestureBack),
    ('mediaSaver', mediaSaver),
    ('network', network),
    ('backup', backup),
    ('incognito', incognito),
    ('appIcon', appIcon),
  ];
}
