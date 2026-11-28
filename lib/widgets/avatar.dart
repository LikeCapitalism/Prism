import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../theme/palette.dart';

class PrismAvatar extends StatefulWidget {
  const PrismAvatar({
    super.key,
    required this.name,
    required this.client,
    this.mxc,
    this.size = 44,
  });

  final String name;
  final Uri? mxc;
  final Client client;
  final double size;

  static final _cache = <String, Future<Uri>>{};

  @override
  State<PrismAvatar> createState() => _PrismAvatarState();
}

class _PrismAvatarState extends State<PrismAvatar> {
  String get name => widget.name;
  double get size => widget.size;
  Client get client => widget.client;

  Future<Uri>? _future() {
    final uri = widget.mxc;
    if (uri == null || !uri.isScheme('mxc')) return null;
    final px = (size * 3).round();
    return PrismAvatar._cache.putIfAbsent(
      '$uri@$px',
      () => uri.getThumbnailUri(
        client,
        width: px,
        height: px,
        method: ThumbnailMethod.crop,
      ),
    );
  }

  Color get _tint {
    final hash = name.codeUnits.fold<int>(
      0,
      (a, b) => (a * 31 + b) & 0x7fffffff,
    );
    return PrismAccent.all[hash % PrismAccent.all.length].color;
  }

  String get _initials {
    final clean = name.replaceAll(RegExp(r'^[@#!]'), '').trim();
    if (clean.isEmpty) return '?';
    final parts = clean.split(RegExp(r'[\s:._-]+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p.characters.first.toUpperCase());
    return letters.join();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HSLColor.fromColor(_tint).withLightness(0.68).toColor(),
            _tint,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          color: CupertinoColors.white,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.38,
        ),
      ),
    );

    final future = _future();
    if (future == null) return fallback;

    return FutureBuilder<Uri>(
      future: future,
      builder: (context, snapshot) {
        final http = snapshot.data;
        if (http == null) return fallback;
        return ClipOval(
          child: Image.network(
            http.toString(),
            width: size,
            height: size,
            fit: BoxFit.cover,
            headers: {
              if (client.accessToken != null)
                'authorization': 'Bearer ${client.accessToken}',
            },
            errorBuilder: (_, _, _) => fallback,
            frameBuilder: (context, child, frame, sync) =>
                frame == null ? fallback : child,
          ),
        );
      },
    );
  }
}
