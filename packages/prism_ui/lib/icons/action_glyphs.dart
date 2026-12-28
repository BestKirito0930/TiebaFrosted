import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:prism_ui/icons/glyph.dart';

/// Minimalist 24×24 single-stroke centerline icons for navigation, social
/// actions, toolbars, composers, and media players.
///
/// Replaces copied Material solid-outline paths so [GlyphPainter] renders crisp
/// single lines at `fill = 0` and clean solid/cutout states at `fill = 1`.
abstract final class ActionGlyphs {
  // ---------------------------------------------------------------------------
  // Navigation & shell
  // ---------------------------------------------------------------------------

  static const home = Glyph([
    GlyphPolyline([
      GlyphVertex(4.2, 10.6),
      GlyphVertex(12.0, 4.0, 1.4),
      GlyphVertex(19.8, 10.6),
      GlyphVertex(19.8, 18.6, 2.2),
      GlyphVertex(4.2, 18.6, 2.2),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(9.8, 14.4),
      GlyphVertex(14.2, 14.4),
    ], role: GlyphRole.detail),
  ]);

  static const explore = Glyph([
    GlyphCircle(12, 12, 8.4),
    GlyphPolyline([
      GlyphVertex(15.6, 8.4, 0.4),
      GlyphVertex(13.4, 13.4, 0.4),
      GlyphVertex(8.4, 15.6, 0.4),
      GlyphVertex(10.6, 10.6, 0.4),
    ], closed: true, role: GlyphRole.detail),
  ]);

  static const bell = Glyph([
    GlyphPath(
      'M12 3.8C8.6 3.8 6.2 6.3 6.2 9.8V13.4C6.2 14.4 5.8 15.3 5.0 16.0'
      'L4.3 16.6C3.9 17.0 4.2 17.6 4.7 17.6H19.3C19.8 17.6 20.1 17.0 19.7 16.6'
      'L19.0 16.0C18.2 15.3 17.8 14.4 17.8 13.4V9.8C17.8 6.3 15.4 3.8 12 3.8Z',
    ),
    GlyphArc(12, 17.8, 2.5, math.pi * 0.14, math.pi * 0.72, role: GlyphRole.line),
  ]);

  static const bellOff = Glyph([
    GlyphPath(
      'M9.4 4.3C10.2 4.0 11.1 3.8 12 3.8C15.4 3.8 17.8 6.3 17.8 9.8V13.4'
      'C17.8 13.8 17.8 14.1 17.9 14.4',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M6.2 9.8V13.4C6.2 14.4 5.8 15.3 5.0 16.0L4.3 16.6'
      'C3.9 17.0 4.2 17.6 4.7 17.6H15.2',
      role: GlyphRole.line,
    ),
    GlyphArc(12, 17.8, 2.5, math.pi * 0.14, math.pi * 0.72, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(3.8, 3.8),
      GlyphVertex(20.2, 20.2),
    ], role: GlyphRole.line),
  ]);

  static const person = Glyph([
    GlyphCircle(12, 7.8, 3.6),
    GlyphPath(
      'M5.2 18.8C5.2 15.5 8.1 13.8 12 13.8C15.9 13.8 18.8 15.5 18.8 18.8'
      'C18.8 19.6 18.1 20.2 17.3 20.2H6.7C5.9 20.2 5.2 19.6 5.2 18.8Z',
    ),
  ]);

  static const people = Glyph([
    GlyphCircle(9.2, 8.2, 3.1),
    GlyphPath(
      'M3.6 18.8C3.6 15.9 5.9 14.2 9.2 14.2C12.5 14.2 14.8 15.9 14.8 18.8'
      'C14.8 19.5 14.2 20.0 13.5 20.0H4.9C4.2 20.0 3.6 19.5 3.6 18.8Z',
    ),
    GlyphArc(15.6, 8.4, 2.6, -math.pi * 0.42, math.pi * 0.84, role: GlyphRole.line),
    GlyphPath(
      'M16.8 14.4C19.0 14.9 20.4 16.4 20.4 18.8',
      role: GlyphRole.line,
    ),
  ]);

  static const forum = Glyph([
    GlyphPath(
      'M4.0 7.0C4.0 5.3 5.3 4.0 7.0 4.0H17.0C18.7 4.0 20.0 5.3 20.0 7.0V13.8'
      'C20.0 15.5 18.7 16.8 17.0 16.8H9.8L5.4 19.8C4.7 20.3 4.0 19.8 4.0 19.0Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.4, 8.4),
      GlyphVertex(15.6, 8.4),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.4, 12.2),
      GlyphVertex(13.0, 12.2),
    ], role: GlyphRole.detail),
  ]);

  static const messages = Glyph([
    GlyphPath(
      'M4.0 7.0C4.0 5.3 5.3 4.0 7.0 4.0H17.0C18.7 4.0 20.0 5.3 20.0 7.0V13.8'
      'C20.0 15.5 18.7 16.8 17.0 16.8H14.4L10.0 19.8C9.3 20.3 8.6 19.8 8.6 19.0'
      'V16.8H7.0C5.3 16.8 4.0 15.5 4.0 13.8Z',
    ),
    GlyphCircle(8.6, 10.4, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(12.0, 10.4, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(15.4, 10.4, 0.9, role: GlyphRole.detail, solid: true),
  ]);

  static const newspaper = Glyph([
    GlyphBox(4.0, 4.0, 20.0, 20.0, 2.8),
    GlyphBox(7.6, 7.6, 16.4, 11.4, 1.0, role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(7.8, 14.4),
      GlyphVertex(16.2, 14.4),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(7.8, 17.2),
      GlyphVertex(13.2, 17.2),
    ], role: GlyphRole.detail),
  ]);

  // ---------------------------------------------------------------------------
  // Social & engagement
  // ---------------------------------------------------------------------------

  static const heart = Glyph([
    GlyphPath(
      'M12 19.6C12 19.6 3.6 14.3 3.6 8.8C3.6 6.1 5.7 4.2 8.2 4.2'
      'C9.9 4.2 11.2 5.0 12 6.3C12.8 5.0 14.1 4.2 15.8 4.2'
      'C18.3 4.2 20.4 6.1 20.4 8.8C20.4 14.3 12 19.6 12 19.6Z',
    ),
  ]);

  static const heartOutline = Glyph([
    GlyphPath(
      'M12 19.6C12 19.6 3.6 14.3 3.6 8.8C3.6 6.1 5.7 4.2 8.2 4.2'
      'C9.9 4.2 11.2 5.0 12 6.3C12.8 5.0 14.1 4.2 15.8 4.2'
      'C18.3 4.2 20.4 6.1 20.4 8.8C20.4 14.3 12 19.6 12 19.6Z',
      role: GlyphRole.line,
    ),
  ]);

  static const thumbUp = Glyph([
    GlyphPath(
      'M4.8 10.8H8.6L11.8 4.6C12.3 3.8 13.5 3.9 13.9 4.8'
      'C14.1 5.4 14.1 6.1 13.9 6.8L13.1 9.8H17.8C19.3 9.8 20.4 11.2 20.1 12.7'
      'L18.9 18.0C18.6 19.2 17.6 20.0 16.4 20.0H6.0C5.3 20.0 4.8 19.5 4.8 18.8Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.8, 13.0),
      GlyphVertex(8.8, 17.0),
    ], role: GlyphRole.detail),
  ]);

  static const thumbDown = Glyph([
    GlyphPath(
      'M4.8 13.2H8.6L11.8 19.4C12.3 20.2 13.5 20.1 13.9 19.2'
      'C14.1 18.6 14.1 17.9 13.9 17.2L13.1 14.2H17.8C19.3 14.2 20.4 12.8 20.1 11.3'
      'L18.9 6.0C18.6 4.8 17.6 4.0 16.4 4.0H6.0C5.3 4.0 4.8 4.5 4.8 5.2Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.8, 7.0),
      GlyphVertex(8.8, 11.0),
    ], role: GlyphRole.detail),
  ]);

  static const upvote = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 5.4, 1.3),
      GlyphVertex(19.6, 17.4, 1.5),
      GlyphVertex(4.4, 17.4, 1.5),
    ], closed: true),
  ]);

  static const downvote = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 18.6, 1.3),
      GlyphVertex(4.4, 6.6, 1.5),
      GlyphVertex(19.6, 6.6, 1.5),
    ], closed: true),
  ]);

  static const comment = Glyph([
    GlyphPath(
      'M4.0 7.2C4.0 5.4 5.4 4.0 7.2 4.0H16.8C18.6 4.0 20.0 5.4 20.0 7.2V13.6'
      'C20.0 15.4 18.6 16.8 16.8 16.8H9.8L5.4 20.0C4.7 20.5 4.0 20.0 4.0 19.2Z',
    ),
  ]);

  static const repost = Glyph([
    GlyphPolyline([
      GlyphVertex(16.8, 4.6),
      GlyphVertex(19.8, 7.6, 0.4),
      GlyphVertex(16.8, 10.6),
    ], role: GlyphRole.line),
    GlyphPath(
      'M4.4 11.4V10.0C4.4 8.7 5.5 7.6 6.8 7.6H19.4',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(7.2, 19.4),
      GlyphVertex(4.2, 16.4, 0.4),
      GlyphVertex(7.2, 13.4),
    ], role: GlyphRole.line),
    GlyphPath(
      'M19.6 12.6V14.0C19.6 15.3 18.5 16.4 17.2 16.4H4.6',
      role: GlyphRole.line,
    ),
  ]);

  static const bookmark = Glyph([
    GlyphPolyline([
      GlyphVertex(5.8, 4.2, 2.0),
      GlyphVertex(18.2, 4.2, 2.0),
      GlyphVertex(18.2, 19.6, 0.7),
      GlyphVertex(12.0, 15.4, 1.0),
      GlyphVertex(5.8, 19.6, 0.7),
    ], closed: true),
  ]);

  static const bookmarkOutline = Glyph([
    GlyphPolyline([
      GlyphVertex(5.8, 4.2, 2.0),
      GlyphVertex(18.2, 4.2, 2.0),
      GlyphVertex(18.2, 19.6, 0.7),
      GlyphVertex(12.0, 15.4, 1.0),
      GlyphVertex(5.8, 19.6, 0.7),
    ], closed: true, role: GlyphRole.line),
  ]);

  static const star = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 3.8, 0.8),
      GlyphVertex(14.5, 9.0, 0.6),
      GlyphVertex(20.2, 9.8, 0.8),
      GlyphVertex(16.1, 13.8, 0.6),
      GlyphVertex(17.1, 19.6, 0.8),
      GlyphVertex(12.0, 16.9, 0.7),
      GlyphVertex(6.9, 19.6, 0.8),
      GlyphVertex(7.9, 13.8, 0.6),
      GlyphVertex(3.8, 9.8, 0.8),
      GlyphVertex(9.5, 9.0, 0.6),
    ], closed: true),
  ]);

  static const share = Glyph([
    GlyphCircle(17.6, 6.2, 2.4, role: GlyphRole.line),
    GlyphCircle(6.4, 12.0, 2.4, role: GlyphRole.line),
    GlyphCircle(17.6, 17.8, 2.4, role: GlyphRole.line),
    GlyphLink(Offset(6.4, 12.0), Offset(17.6, 6.2), 2.4),
    GlyphLink(Offset(6.4, 12.0), Offset(17.6, 17.8), 2.4),
  ]);

  static const send = Glyph([
    GlyphPath(
      'M20.2 3.8L10.2 13.8M20.2 3.8L13.8 20.0C13.5 20.7 12.6 20.6 12.4 19.9'
      'L10.2 13.8L4.1 11.6C3.4 11.3 3.3 10.4 4.0 10.1L20.2 3.8Z',
      role: GlyphRole.line,
    ),
  ]);

  static const paperPlane = send;

  // ---------------------------------------------------------------------------
  // General actions & tools
  // ---------------------------------------------------------------------------

  static const refresh = Glyph([
    GlyphArc(12, 12, 7.6, math.pi * 0.12, math.pi * 1.63, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.8, 6.7),
      GlyphVertex(17.5, 6.7, 0.4),
      GlyphVertex(17.5, 3.0),
    ], role: GlyphRole.line),
  ]);

  static const moreHorizontal = Glyph([
    GlyphCircle(5.0, 12.0, 1.65, role: GlyphRole.line, solid: true),
    GlyphCircle(12.0, 12.0, 1.65, role: GlyphRole.line, solid: true),
    GlyphCircle(19.0, 12.0, 1.65, role: GlyphRole.line, solid: true),
  ]);

  static const delete = Glyph([
    GlyphPolyline([
      GlyphVertex(4.4, 6.8),
      GlyphVertex(19.6, 6.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.0, 6.8),
      GlyphVertex(9.0, 4.4, 1.0),
      GlyphVertex(15.0, 4.4, 1.0),
      GlyphVertex(15.0, 6.8),
    ], role: GlyphRole.line),
    GlyphPath(
      'M6.6 6.8L7.4 17.8C7.5 19.1 8.6 20.0 9.9 20.0H14.1'
      'C15.4 20.0 16.5 19.1 16.6 17.8L17.4 6.8',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(10.3, 11.0),
      GlyphVertex(10.3, 16.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.7, 11.0),
      GlyphVertex(13.7, 16.2),
    ], role: GlyphRole.line),
  ]);

  static const link = Glyph([
    GlyphPath(
      'M10.2 13.8A4.2 4.2 0 0 0 16.2 13.8L18.4 11.6A4.2 4.2 0 0 0 12.4 5.6L11.1 6.9',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M13.8 10.2A4.2 4.2 0 0 0 7.8 10.2L5.6 12.4A4.2 4.2 0 0 0 11.6 18.4L12.9 17.1',
      role: GlyphRole.line,
    ),
  ]);

  static const openExternal = Glyph([
    GlyphPath(
      'M11.6 5.2H7.0C5.4 5.2 4.2 6.4 4.2 8.0V17.0C4.2 18.6 5.4 19.8 7.0 19.8'
      'H16.0C17.6 19.8 18.8 18.6 18.8 17.0V12.4',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(10.8, 13.2),
      GlyphVertex(19.6, 4.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14.4, 4.4),
      GlyphVertex(19.6, 4.4, 0.4),
      GlyphVertex(19.6, 9.6),
    ], role: GlyphRole.line),
  ]);

  static const download = Glyph([
    GlyphPolyline([
      GlyphVertex(4.8, 15.2),
      GlyphVertex(4.8, 17.4, 2.0),
      GlyphVertex(19.2, 17.4, 2.0),
      GlyphVertex(19.2, 15.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.0, 4.4),
      GlyphVertex(12.0, 14.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.0, 10.2),
      GlyphVertex(12.0, 14.2, 0.4),
      GlyphVertex(16.0, 10.2),
    ], role: GlyphRole.line),
  ]);

  static const filter = Glyph([
    GlyphPolyline([
      GlyphVertex(4.2, 7.0),
      GlyphVertex(19.8, 7.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.2, 12.0),
      GlyphVertex(16.8, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.2, 17.0),
      GlyphVertex(13.8, 17.0),
    ], role: GlyphRole.line),
  ]);

  static const list = Glyph([
    GlyphCircle(5.0, 7.0, 1.0, role: GlyphRole.line, solid: true),
    GlyphCircle(5.0, 12.0, 1.0, role: GlyphRole.line, solid: true),
    GlyphCircle(5.0, 17.0, 1.0, role: GlyphRole.line, solid: true),
    GlyphPolyline([
      GlyphVertex(9.2, 7.0),
      GlyphVertex(19.8, 7.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 12.0),
      GlyphVertex(19.8, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 17.0),
      GlyphVertex(19.8, 17.0),
    ], role: GlyphRole.line),
  ]);

  static const grid = Glyph([
    GlyphBox(3.8, 3.8, 10.4, 10.4, 2.2, role: GlyphRole.line),
    GlyphBox(13.6, 3.8, 20.2, 10.4, 2.2, role: GlyphRole.line),
    GlyphBox(3.8, 13.6, 10.4, 20.2, 2.2, role: GlyphRole.line),
    GlyphBox(13.6, 13.6, 20.2, 20.2, 2.2, role: GlyphRole.line),
  ]);

  static const arrowUp = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 19.2),
      GlyphVertex(12.0, 5.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(6.2, 10.8),
      GlyphVertex(12.0, 5.0, 0.4),
      GlyphVertex(17.8, 10.8),
    ], role: GlyphRole.line),
  ]);

  static const arrowForward = Glyph([
    GlyphPolyline([
      GlyphVertex(4.8, 12.0),
      GlyphVertex(18.8, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.2, 6.2),
      GlyphVertex(19.0, 12.0, 0.4),
      GlyphVertex(13.2, 17.8),
    ], role: GlyphRole.line),
  ], matchTextDirection: true);

  static const block = Glyph([
    GlyphCircle(12, 12, 8.2, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(6.3, 6.3),
      GlyphVertex(17.7, 17.7),
    ], role: GlyphRole.line),
  ]);

  static const logout = Glyph([
    GlyphPath(
      'M9.8 4.4H7.0C5.5 4.4 4.4 5.5 4.4 7.0V17.0C4.4 18.5 5.5 19.6 7.0 19.6H9.8',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(10.0, 12.0),
      GlyphVertex(19.4, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.6, 8.0),
      GlyphVertex(19.6, 12.0, 0.4),
      GlyphVertex(15.6, 16.0),
    ], role: GlyphRole.line),
  ], matchTextDirection: true);

  static const wrench = Glyph([
    GlyphPath(
      'M14.7 6.3A1 1 0 0 0 14.7 7.7L16.3 9.3A1 1 0 0 0 17.7 9.3L20.1 6.9'
      'A4.8 4.8 0 0 1 13.7 13.2L7.3 19.6A1.9 1.9 0 0 1 4.4 16.7L10.8 10.3'
      'A4.8 4.8 0 0 1 17.1 3.9L14.7 6.3Z',
      role: GlyphRole.line,
    ),
  ]);

  static const clock = Glyph([
    GlyphCircle(12, 12, 8.4),
    GlyphPolyline([
      GlyphVertex(12.0, 7.6),
      GlyphVertex(12.0, 12.2, 0.4),
      GlyphVertex(15.4, 14.2),
    ], role: GlyphRole.detail),
  ]);

  static const info = Glyph([
    GlyphCircle(12, 12, 8.4),
    GlyphCircle(12, 8.0, 0.95, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12.0, 11.4),
      GlyphVertex(12.0, 16.2),
    ], role: GlyphRole.detail),
  ]);

  static const key = Glyph([
    GlyphCircle(8.0, 12.0, 4.0, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.0, 12.0),
      GlyphVertex(20.4, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.6, 12.0),
      GlyphVertex(16.6, 15.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20.0, 12.0),
      GlyphVertex(20.0, 15.0),
    ], role: GlyphRole.line),
  ]);

  static const phone = Glyph([
    GlyphBox(6.6, 3.2, 17.4, 20.8, 2.8, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.2, 17.4),
      GlyphVertex(13.8, 17.4),
    ], role: GlyphRole.line),
  ]);

  static const qrCode = Glyph([
    GlyphBox(4.0, 4.0, 10.2, 10.2, 1.5, role: GlyphRole.line),
    GlyphBox(13.8, 4.0, 20.0, 10.2, 1.5, role: GlyphRole.line),
    GlyphBox(4.0, 13.8, 10.2, 20.0, 1.5, role: GlyphRole.line),
    GlyphCircle(14.8, 14.8, 1.1, role: GlyphRole.line, solid: true),
    GlyphCircle(19.0, 14.8, 1.1, role: GlyphRole.line, solid: true),
    GlyphCircle(14.8, 19.0, 1.1, role: GlyphRole.line, solid: true),
    GlyphCircle(19.0, 19.0, 1.1, role: GlyphRole.line, solid: true),
  ]);

  static const flame = Glyph([
    GlyphPath(
      'M12.0 3.2C12.0 3.2 15.8 6.8 15.8 10.0C16.8 9.2 17.4 8.0 17.4 8.0'
      'C18.6 9.6 19.2 11.4 19.2 13.4A7.2 7.2 0 0 1 4.8 13.4'
      'C4.8 9.2 8.8 6.4 12.0 3.2Z',
    ),
  ]);

  static const signIn = Glyph([
    GlyphPath(
      'M14.2 4.4H17.0C18.5 4.4 19.6 5.5 19.6 7.0V17.0C19.6 18.5 18.5 19.6 17.0 19.6H14.2',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(4.4, 12.0),
      GlyphVertex(14.0, 12.0),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.2, 8.0),
      GlyphVertex(14.2, 12.0, 0.4),
      GlyphVertex(10.2, 16.0),
    ], role: GlyphRole.line),
  ], matchTextDirection: true);

  // ---------------------------------------------------------------------------
  // Content, composer & metadata
  // ---------------------------------------------------------------------------

  static const image = Glyph([
    GlyphBox(3.6, 4.6, 20.4, 19.4, 3.2),
    GlyphCircle(8.6, 9.2, 1.35, role: GlyphRole.detail, solid: true),
    GlyphPath(
      'M5.2 17.4L9.2 13.4C9.9 12.7 11.0 12.7 11.7 13.4L13.5 15.2'
      'L15.6 12.6C16.2 11.9 17.2 11.9 17.8 12.6L19.0 14.0',
      role: GlyphRole.detail,
    ),
  ]);

  static const camera = Glyph([
    GlyphPath(
      'M3.6 9.8C3.6 8.3 4.8 7.2 6.2 7.2H8.0L9.4 5.0C9.7 4.5 10.2 4.2 10.8 4.2'
      'H13.2C13.8 4.2 14.3 4.5 14.6 5.0L16.0 7.2H17.8C19.2 7.2 20.4 8.3 20.4 9.8'
      'V16.6C20.4 18.1 19.2 19.4 17.8 19.4H6.2C4.8 19.4 3.6 18.1 3.6 16.6Z',
    ),
    GlyphCircle(12.0, 13.0, 3.2, role: GlyphRole.detail),
  ]);

  static const emoji = Glyph([
    GlyphCircle(12, 12, 8.4),
    GlyphCircle(9.0, 10.0, 1.0, role: GlyphRole.detail, solid: true),
    GlyphCircle(15.0, 10.0, 1.0, role: GlyphRole.detail, solid: true),
    GlyphArc(12, 12.4, 4.0, math.pi * 0.2, math.pi * 0.6, role: GlyphRole.detail),
  ]);

  static const at = Glyph([
    GlyphCircle(12.0, 12.0, 3.4, role: GlyphRole.line),
    GlyphPath(
      'M15.4 8.8V13.4A2.3 2.3 0 0 0 20.0 13.4V12.0A8.0 8.0 0 1 0 16.2 18.8',
      role: GlyphRole.line,
    ),
  ]);

  static const hash = Glyph([
    GlyphPolyline([
      GlyphVertex(4.8, 9.2),
      GlyphVertex(19.6, 9.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4.4, 14.8),
      GlyphVertex(19.2, 14.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.2, 4.2),
      GlyphVertex(8.2, 19.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.8, 4.2),
      GlyphVertex(13.8, 19.8),
    ], role: GlyphRole.line),
  ]);

  static const voice = Glyph([
    GlyphBox(9.2, 3.6, 14.8, 13.4, 2.8),
    GlyphArc(12.0, 10.8, 5.4, 0, math.pi, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.0, 16.2),
      GlyphVertex(12.0, 20.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.8, 20.2),
      GlyphVertex(15.2, 20.2),
    ], role: GlyphRole.line),
  ]);

  /// Poll / Vote: rounded frame with three weighted horizontal bars.
  static const vote = Glyph([
    GlyphBox(3.8, 4.6, 20.2, 19.4, 3.0),
    GlyphPolyline([
      GlyphVertex(7.6, 8.6),
      GlyphVertex(16.4, 8.6),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(7.6, 12.0),
      GlyphVertex(13.0, 12.0),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(7.6, 15.4),
      GlyphVertex(14.8, 15.4),
    ], role: GlyphRole.detail),
  ]);

  static const rule = Glyph([
    GlyphBox(4.8, 3.6, 19.2, 20.4, 2.8),
    GlyphPolyline([
      GlyphVertex(8.6, 8.4),
      GlyphVertex(15.4, 8.4),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.6, 12.0),
      GlyphVertex(15.4, 12.0),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.6, 15.6),
      GlyphVertex(12.8, 15.6),
    ], role: GlyphRole.detail),
  ]);

  static const draft = Glyph([
    GlyphPath(
      'M12.4 4.8H6.8C5.2 4.8 4.0 6.0 4.0 7.6V17.2C4.0 18.8 5.2 20.0 6.8 20.0'
      'H16.4C18.0 20.0 19.2 18.8 19.2 17.2V11.6',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(10.0, 14.0),
      GlyphVertex(19.6, 4.4),
    ], role: GlyphRole.line),
  ]);

  static const longImage = Glyph([
    GlyphBox(6.8, 3.2, 17.2, 20.8, 2.6, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.8, 7.6),
      GlyphVertex(14.2, 7.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.8, 11.4),
      GlyphVertex(14.2, 11.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.8, 15.2),
      GlyphVertex(12.6, 15.2),
    ], role: GlyphRole.line),
  ]);

  static const tag = Glyph([
    GlyphPath(
      'M4.2 11.0V5.8C4.2 4.9 4.9 4.2 5.8 4.2H11.0C11.5 4.2 12.0 4.4 12.4 4.8'
      'L19.4 11.8C20.2 12.6 20.2 13.8 19.4 14.6L14.6 19.4'
      'C13.8 20.2 12.6 20.2 11.8 19.4L4.8 12.4C4.4 12.0 4.2 11.5 4.2 11.0Z',
    ),
    GlyphCircle(8.6, 8.6, 1.1, role: GlyphRole.detail, solid: true),
  ]);

  static const location = Glyph([
    GlyphPath(
      'M12.0 3.6C8.1 3.6 5.2 6.5 5.2 10.2C5.2 14.8 10.2 19.0 11.4 20.0'
      'C11.8 20.3 12.2 20.3 12.6 20.0C13.8 19.0 18.8 14.8 18.8 10.2'
      'C18.8 6.5 15.9 3.6 12.0 3.6Z',
    ),
    GlyphCircle(12.0, 10.1, 2.3, role: GlyphRole.detail),
  ]);

  static const trending = Glyph([
    GlyphPolyline([
      GlyphVertex(3.8, 16.6),
      GlyphVertex(9.4, 11.0, 0.5),
      GlyphVertex(13.2, 14.8, 0.5),
      GlyphVertex(20.0, 7.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14.8, 7.6),
      GlyphVertex(20.2, 7.6, 0.4),
      GlyphVertex(20.2, 13.0),
    ], role: GlyphRole.line),
  ]);

  /// Weibo Super Topic minimal double-loop diamond spiral (legible down to 10dp).
  static const superTopic = Glyph([
    GlyphPolyline([
      GlyphVertex(12.0, 15.2, 0.5),
      GlyphVertex(6.8, 10.0, 0.6),
      GlyphVertex(8.8, 7.6, 0.5),
      GlyphVertex(15.2, 7.6, 0.5),
      GlyphVertex(17.2, 10.0, 0.6),
      GlyphVertex(10.0, 17.2, 0.7),
      GlyphVertex(3.2, 10.0, 0.8),
      GlyphVertex(7.0, 4.6, 0.8),
      GlyphVertex(17.0, 4.6, 0.8),
      GlyphVertex(20.8, 10.0, 0.8),
      GlyphVertex(12.0, 19.4, 0.8),
    ], role: GlyphRole.line),
  ]);

  /// Apple/Weibo Live Photo concentric mark.
  static const livePhoto = Glyph([
    GlyphCircle(12.0, 12.0, 2.1, role: GlyphRole.line, solid: true),
    GlyphCircle(12.0, 12.0, 5.2, role: GlyphRole.line),
    GlyphCircle(12.0, 3.2, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(16.4, 4.38, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(19.62, 7.6, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(20.8, 12.0, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(19.62, 16.4, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(16.4, 19.62, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(12.0, 20.8, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(7.6, 19.62, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(4.38, 16.4, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(3.2, 12.0, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(4.38, 7.6, 0.85, role: GlyphRole.line, solid: true),
    GlyphCircle(7.6, 4.38, 0.85, role: GlyphRole.line, solid: true),
  ]);

  // ---------------------------------------------------------------------------
  // Video & media player
  // ---------------------------------------------------------------------------

  static const play = Glyph([
    GlyphPolyline([
      GlyphVertex(7.4, 5.0, 1.4),
      GlyphVertex(19.4, 12.0, 1.4),
      GlyphVertex(7.4, 19.0, 1.4),
    ], closed: true),
  ]);

  static const pause = Glyph([
    GlyphBox(6.2, 4.8, 10.2, 19.2, 1.6),
    GlyphBox(13.8, 4.8, 17.8, 19.2, 1.6),
  ]);

  static const fastForward = Glyph([
    GlyphPolyline([
      GlyphVertex(3.8, 6.8, 1.0),
      GlyphVertex(11.4, 12.0, 1.0),
      GlyphVertex(3.8, 17.2, 1.0),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(13.2, 6.8, 1.0),
      GlyphVertex(20.6, 12.0, 1.0),
      GlyphVertex(13.2, 17.2, 1.0),
    ], closed: true),
  ]);

  static const volumeOn = Glyph([
    GlyphPolyline([
      GlyphVertex(4.0, 9.4, 1.0),
      GlyphVertex(7.6, 9.4, 0.4),
      GlyphVertex(12.2, 5.4, 0.8),
      GlyphVertex(12.2, 18.6, 0.8),
      GlyphVertex(7.6, 14.6, 0.4),
      GlyphVertex(4.0, 14.6, 1.0),
    ], closed: true),
    GlyphArc(12.4, 12.0, 3.8, -math.pi * 0.28, math.pi * 0.56, role: GlyphRole.line),
    GlyphArc(12.4, 12.0, 7.2, -math.pi * 0.30, math.pi * 0.60, role: GlyphRole.line),
  ]);

  static const volumeOff = Glyph([
    GlyphPolyline([
      GlyphVertex(4.0, 9.4, 1.0),
      GlyphVertex(7.6, 9.4, 0.4),
      GlyphVertex(12.2, 5.4, 0.8),
      GlyphVertex(12.2, 18.6, 0.8),
      GlyphVertex(7.6, 14.6, 0.4),
      GlyphVertex(4.0, 14.6, 1.0),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(15.8, 9.4),
      GlyphVertex(20.2, 14.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20.2, 9.4),
      GlyphVertex(15.8, 14.6),
    ], role: GlyphRole.line),
  ]);

  static const fullscreen = Glyph([
    GlyphPolyline([
      GlyphVertex(4.4, 9.2),
      GlyphVertex(4.4, 4.4, 1.6),
      GlyphVertex(9.2, 4.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14.8, 4.4),
      GlyphVertex(19.6, 4.4, 1.6),
      GlyphVertex(19.6, 9.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(19.6, 14.8),
      GlyphVertex(19.6, 19.6, 1.6),
      GlyphVertex(14.8, 19.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 19.6),
      GlyphVertex(4.4, 19.6, 1.6),
      GlyphVertex(4.4, 14.8),
    ], role: GlyphRole.line),
  ]);

  static const fullscreenExit = Glyph([
    GlyphPolyline([
      GlyphVertex(9.2, 4.4),
      GlyphVertex(9.2, 9.2, 1.6),
      GlyphVertex(4.4, 9.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14.8, 4.4),
      GlyphVertex(14.8, 9.2, 1.6),
      GlyphVertex(19.6, 9.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(19.6, 14.8),
      GlyphVertex(14.8, 14.8, 1.6),
      GlyphVertex(14.8, 19.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4.4, 14.8),
      GlyphVertex(9.2, 14.8, 1.6),
      GlyphVertex(9.2, 19.6),
    ], role: GlyphRole.line),
  ]);

  static const brightness = Glyph([
    GlyphCircle(12.0, 12.0, 4.0),
    GlyphPolyline([GlyphVertex(12.0, 3.6), GlyphVertex(12.0, 5.4)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(12.0, 18.6), GlyphVertex(12.0, 20.4)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(3.6, 12.0), GlyphVertex(5.4, 12.0)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(18.6, 12.0), GlyphVertex(20.4, 12.0)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(6.1, 6.1), GlyphVertex(7.4, 7.4)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(16.6, 16.6), GlyphVertex(17.9, 17.9)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(17.9, 6.1), GlyphVertex(16.6, 7.4)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(7.4, 16.6), GlyphVertex(6.1, 17.9)], role: GlyphRole.line),
  ]);

  static const hd = Glyph([
    GlyphBox(3.2, 5.8, 20.8, 18.2, 3.0, role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(7.0, 9.2), GlyphVertex(7.0, 14.8)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(10.6, 9.2), GlyphVertex(10.6, 14.8)], role: GlyphRole.line),
    GlyphPolyline([GlyphVertex(7.0, 12.0), GlyphVertex(10.6, 12.0)], role: GlyphRole.line),
    GlyphPath(
      'M13.6 9.2V14.8H14.9A2.8 2.8 0 0 0 14.9 9.2H13.6Z',
      role: GlyphRole.line,
    ),
  ]);

  static const lock = Glyph([
    GlyphBox(5.2, 10.6, 18.8, 19.8, 2.8),
    GlyphPath(
      'M8.2 10.6V8.0A3.8 3.8 0 0 1 15.8 8.0V10.6',
      role: GlyphRole.line,
    ),
    GlyphCircle(12.0, 15.0, 1.05, role: GlyphRole.detail, solid: true),
  ]);

  static const lockOpen = Glyph([
    GlyphBox(5.2, 10.6, 18.8, 19.8, 2.8),
    GlyphPath(
      'M8.2 10.6V7.8A3.8 3.8 0 0 1 15.6 6.8',
      role: GlyphRole.line,
    ),
    GlyphCircle(12.0, 15.0, 1.05, role: GlyphRole.detail, solid: true),
  ]);

  static const repeat = Glyph([
    GlyphPolyline([
      GlyphVertex(16.6, 4.4),
      GlyphVertex(19.4, 7.2, 0.4),
      GlyphVertex(16.6, 10.0),
    ], role: GlyphRole.line),
    GlyphPath(
      'M4.4 11.4V10.2C4.4 8.5 5.7 7.2 7.4 7.2H19.0',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(7.4, 19.6),
      GlyphVertex(4.6, 16.8, 0.4),
      GlyphVertex(7.4, 14.0),
    ], role: GlyphRole.line),
    GlyphPath(
      'M19.6 12.6V13.8C19.6 15.5 18.3 16.8 16.6 16.8H5.0',
      role: GlyphRole.line,
    ),
  ]);

  static const pip = Glyph([
    GlyphBox(3.2, 5.0, 20.8, 19.0, 2.8, role: GlyphRole.line),
    GlyphBox(11.6, 11.6, 17.6, 15.8, 1.2, role: GlyphRole.line),
  ]);

  /// Complete ordered catalog of action glyphs for visual previews and QA.
  static const List<(String name, Glyph glyph)> catalog = [
    ('home', home),
    ('explore', explore),
    ('bell', bell),
    ('bellOff', bellOff),
    ('person', person),
    ('people', people),
    ('forum', forum),
    ('messages', messages),
    ('newspaper', newspaper),
    ('heart', heart),
    ('heartOutline', heartOutline),
    ('thumbUp', thumbUp),
    ('thumbDown', thumbDown),
    ('upvote', upvote),
    ('downvote', downvote),
    ('comment', comment),
    ('repost', repost),
    ('bookmark', bookmark),
    ('bookmarkOutline', bookmarkOutline),
    ('star', star),
    ('share', share),
    ('send', send),
    ('refresh', refresh),
    ('moreHorizontal', moreHorizontal),
    ('delete', delete),
    ('link', link),
    ('openExternal', openExternal),
    ('download', download),
    ('filter', filter),
    ('list', list),
    ('grid', grid),
    ('arrowUp', arrowUp),
    ('arrowForward', arrowForward),
    ('block', block),
    ('logout', logout),
    ('wrench', wrench),
    ('clock', clock),
    ('info', info),
    ('key', key),
    ('phone', phone),
    ('qrCode', qrCode),
    ('flame', flame),
    ('signIn', signIn),
    ('image', image),
    ('camera', camera),
    ('emoji', emoji),
    ('at', at),
    ('hash', hash),
    ('voice', voice),
    ('vote', vote),
    ('rule', rule),
    ('draft', draft),
    ('longImage', longImage),
    ('tag', tag),
    ('location', location),
    ('trending', trending),
    ('superTopic', superTopic),
    ('livePhoto', livePhoto),
    ('play', play),
    ('pause', pause),
    ('fastForward', fastForward),
    ('volumeOn', volumeOn),
    ('volumeOff', volumeOff),
    ('fullscreen', fullscreen),
    ('fullscreenExit', fullscreenExit),
    ('brightness', brightness),
    ('hd', hd),
    ('lock', lock),
    ('lockOpen', lockOpen),
    ('repeat', repeat),
    ('pip', pip),
  ];
}
