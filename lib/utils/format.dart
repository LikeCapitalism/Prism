import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';

abstract final class PrismFormat {
  static final _i18n = MatrixDefaultLocalizations();

  static MatrixLocalizations get i18n => _i18n;

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String listTime(DateTime time) {
    final now = DateTime.now();
    if (sameDay(time, now)) return DateFormat.Hm().format(time);
    final yesterday = now.subtract(const Duration(days: 1));
    if (sameDay(time, yesterday)) return 'Yesterday';
    if (now.difference(time).inDays < 7) return DateFormat.EEEE().format(time);
    if (time.year == now.year) return DateFormat.MMMd().format(time);
    return DateFormat.yMd().format(time);
  }

  static String dayHeader(DateTime time) {
    final now = DateTime.now();
    final clock = DateFormat.Hm().format(time);
    if (sameDay(time, now)) return 'Today $clock';
    if (sameDay(time, now.subtract(const Duration(days: 1)))) {
      return 'Yesterday $clock';
    }
    if (now.difference(time).inDays < 7) {
      return '${DateFormat.EEEE().format(time)} $clock';
    }
    return '${DateFormat.yMMMEd().format(time)} $clock';
  }

  static String clock(DateTime time) => DateFormat.Hm().format(time);

  static String lastSeen(DateTime time) {
    final ago = DateTime.now().difference(time);
    if (ago.inMinutes < 5) return 'Active now';
    if (ago.inMinutes < 60) return 'Active ${ago.inMinutes} min ago';
    if (ago.inHours < 24) {
      return 'Active ${ago.inHours} ${ago.inHours == 1 ? 'hour' : 'hours'} ago';
    }
    if (ago.inDays < 7) {
      return 'Active ${ago.inDays} ${ago.inDays == 1 ? 'day' : 'days'} ago';
    }
    return 'Last active ${DateFormat.yMMMd().format(time)}';
  }

  static String snippet(Event event) => event
      .calcLocalizedBody(
        i18n,
        hideReply: true,
        hideEdit: true,
        plaintextBody: true,
        removeMarkdown: true,
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String preview(Room room) {
    if (room.membership == Membership.invite) return 'Invited you to chat';
    final event = room.lastEvent;
    if (event == null) return 'No messages yet';
    final body = event.calcLocalizedBody(
      i18n,
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
      removeMarkdown: true,
    );
    final own = event.senderId == room.client.userID;
    if (own && event.type == EventTypes.Message) return 'You: $body';
    if (!room.isDirectChat && event.type == EventTypes.Message) {
      final name = event.senderFromMemoryOrFallback.calcDisplayname();
      return '$name: $body';
    }
    return body;
  }
}
