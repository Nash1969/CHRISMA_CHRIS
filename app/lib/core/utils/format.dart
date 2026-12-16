import 'package:intl/intl.dart';

import '../data/models.dart';

abstract final class Fmt {
  static final _day = DateFormat('EEE, MMM d');
  static final _time = DateFormat('h:mm a');
  static final _dayTime = DateFormat("EEE, MMM d · h:mm a");

  static String day(DateTime d) => _day.format(d);
  static String time(DateTime d) => _time.format(d);
  static String dayTime(DateTime d) => _dayTime.format(d);

  /// "2h 14m", "3d 4h", "45s".
  static String duration(Duration d) {
    if (d.isNegative) return '0m';
    if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return '${d.inHours}h ${(d.inMinutes % 60).toString().padLeft(2, '0')}m';
    if (d.inMinutes >= 1) return '${d.inMinutes}m';
    return '${d.inSeconds}s';
  }

  /// HH:MM:SS for big countdowns (days folded into hours).
  static String clock(Duration d) {
    if (d.isNegative) d = Duration.zero;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  static String ago(DateTime d, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(d);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return day(d);
  }

  static String points(int p) => p > 0 ? '+$p' : '$p';

  static String rank(int r) {
    if (r % 100 >= 11 && r % 100 <= 13) return '${r}th';
    return '$r${switch (r % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';
  }

  static String evidence(EvidenceType t) => switch (t) {
        EvidenceType.photo => 'Photo',
        EvidenceType.video => 'Video',
        EvidenceType.voice => 'Voice note',
        EvidenceType.text => 'Text',
      };

  static String evidenceIcon(EvidenceType t) => switch (t) {
        EvidenceType.photo => 'camera',
        EvidenceType.video => 'film',
        EvidenceType.voice => 'mic',
        EvidenceType.text => 'pen',
      };

  static String reason(String r) => switch (r) {
        'task_approved' => 'Task approved',
        'correct_guess' => 'Correct guess revealed',
        'adjustment' => 'Organizer adjustment',
        _ => r,
      };

  static const categoryIcon = <String, String>{
    'Fun': 'smile', 'Creativity': 'sparkles', 'Music': 'music', 'Movies': 'film', 'Comedy': 'laugh', 'College life': 'cap',
    'Friendship': 'users', 'Photography': 'camera', 'Acting': 'drama', 'Singing': 'mic', 'Dancing': 'footprints', 'Drawing': 'brush',
    'Puzzles': 'puzzle', 'Engineering': 'wrench', 'Kindness': 'heartHandshake', 'Storytelling': 'book', 'General challenges': 'target',
  };
}
