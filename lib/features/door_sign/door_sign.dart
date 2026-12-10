import 'dart:ui';

/// A sign the user hangs on their home screen.
class DoorSign {
  const DoorSign({
    required this.id,
    required this.emoji,
    required this.title,
    required this.board,
  });

  final String id;
  final String emoji;
  final String title;

  /// Board color of the drawn sign. It is part of the picture, not of the app
  /// theme, so the app and the widget show the same colors.
  final Color board;

  static const all = [
    DoorSign(
      id: 'tree',
      emoji: '🎄',
      title: 'Decorating the tree',
      board: Color(0xFF1E7A46),
    ),
    DoorSign(
      id: 'gifts',
      emoji: '🎁',
      title: "Wrapping gifts. Don't peek!",
      board: Color(0xFFC0392B),
    ),
    DoorSign(
      id: 'olivier',
      emoji: '🥗',
      title: 'Chopping Olivier salad',
      board: Color(0xFFA86A12),
    ),
    DoorSign(
      id: 'asleep',
      emoji: '😴',
      title: 'Asleep till January 2',
      board: Color(0xFF5B4B8A),
    ),
    DoorSign(
      id: 'open',
      emoji: '🥂',
      title: 'Come in! Happy New Year',
      board: Color(0xFF0E6E80),
    ),
  ];

  static DoorSign? byId(String? id) {
    for (final sign in all) {
      if (sign.id == id) return sign;
    }
    return null;
  }
}
