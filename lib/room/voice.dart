import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoiceRecorderBar extends StatefulWidget {
  const VoiceRecorderBar({
    super.key,
    required this.room,
    required this.onClose,
    this.threadRootEventId,
  });

  final Room room;
  final VoidCallback onClose;
  final String? threadRootEventId;

  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar> {
  final _recorder = AudioRecorder();
  final _levels = <double>[];
  StreamSubscription<Amplitude>? _amplitude;
  Timer? _ticker;
  final _watch = Stopwatch();
  String? _path;
  String _mime = 'audio/mp4';
  String _ext = 'm4a';
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) {
        setState(() => _error = 'Allow microphone access to record.');
        return;
      }
      var encoder = AudioEncoder.aacLc;
      if (!await _recorder.isEncoderSupported(encoder)) {
        if (await _recorder.isEncoderSupported(AudioEncoder.opus)) {
          encoder = AudioEncoder.opus;
          _mime = 'audio/ogg';
          _ext = 'ogg';
        } else {
          encoder = AudioEncoder.wav;
          _mime = 'audio/wav';
          _ext = 'wav';
        }
      }
      final dir = await getTemporaryDirectory();
      _path = p.join(
        dir.path,
        'voice-${DateTime.now().millisecondsSinceEpoch}.$_ext',
      );
      await _recorder.start(
        RecordConfig(encoder: encoder, numChannels: 1),
        path: _path!,
      );
      HapticFeedback.mediumImpact();
      _watch.start();
      _amplitude = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 120))
          .listen((a) {
            final level = ((a.current + 50) / 50).clamp(0.05, 1.0);
            setState(() => _levels.add(level));
          });
      _ticker = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
    } catch (e) {
      setState(() => _error = 'Recording isn’t available here.');
    }
  }

  List<int> _waveform() {
    if (_levels.isEmpty) return List.filled(30, 100);
    const points = 40;
    return List.generate(points, (i) {
      final start = (i * _levels.length / points).floor();
      final end = math.max(
        start + 1,
        ((i + 1) * _levels.length / points).floor(),
      );
      final slice = _levels.sublist(start, math.min(end, _levels.length));
      final avg = slice.isEmpty
          ? 0.05
          : slice.reduce((a, b) => a + b) / slice.length;
      return (avg * 1024).round();
    });
  }

  Future<void> _cancel() async {
    await _cleanup();
    final path = _path;
    if (path != null) File(path).delete().catchError((_) => File(path));
    widget.onClose();
  }

  Future<void> _cleanup() async {
    _ticker?.cancel();
    await _amplitude?.cancel();
    _watch.stop();
    try {
      await _recorder.stop();
    } catch (_) {}
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    final duration = _watch.elapsedMilliseconds;
    await _cleanup();
    final path = _path;
    if (path == null || duration < 500) {
      widget.onClose();
      return;
    }
    try {
      final bytes = await File(path).readAsBytes();
      final file = MatrixAudioFile(
        bytes: bytes,
        name: 'Voice message.$_ext',
        mimeType: _mime,
        duration: duration,
      );
      widget.onClose();
      await widget.room.sendFileEvent(
        file,
        threadRootEventId: widget.threadRootEventId,
        extraContent: {
          'info': {'duration': duration, 'mimetype': _mime},
          'org.matrix.msc1767.audio': {
            'duration': duration,
            'waveform': _waveform(),
          },
          'org.matrix.msc3245.voice': <String, Object?>{},
        },
      );
    } catch (_) {
      widget.onClose();
    } finally {
      File(path).delete().catchError((_) => File(path));
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _amplitude?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  String get _time {
    final s = _watch.elapsed.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoTheme.of(context).primaryColor;
    return Row(
      children: [
        CupertinoButton(
          padding: const EdgeInsets.all(4),
          minimumSize: const Size(36, 36),
          onPressed: _sending ? null : _cancel,
          child: const Icon(
            CupertinoIcons.trash,
            color: CupertinoColors.systemRed,
            semanticLabel: 'Discard',
          ),
        ),
        Expanded(
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(context),
              borderRadius: BorderRadius.circular(19),
            ),
            child: _error != null
                ? Center(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        fontSize: 14,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      const Icon(
                        CupertinoIcons.circle_fill,
                        size: 10,
                        color: CupertinoColors.systemRed,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _time,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Waveform(
                          levels: _levels.length > 60
                              ? _levels.sublist(_levels.length - 60)
                              : _levels,
                          color: accent,
                          progress: 1,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(width: 6),
        CupertinoButton(
          padding: const EdgeInsets.all(2),
          minimumSize: const Size(36, 36),
          onPressed: _error != null || _sending ? null : _send,
          child: Icon(
            CupertinoIcons.arrow_up_circle_fill,
            size: 34,
            color: accent,
            semanticLabel: 'Send voice message',
          ),
        ),
      ],
    );
  }
}

class Waveform extends StatelessWidget {
  const Waveform({
    super.key,
    required this.levels,
    required this.color,
    required this.progress,
  });

  final List<double> levels;
  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(double.infinity, 26),
      painter: _WavePainter(levels, color, progress),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.levels, this.color, this.progress);

  final List<double> levels;
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    const gap = 2.0;
    final count = levels.length;
    final width = math.max(2.0, (size.width - gap * (count - 1)) / count);
    for (var i = 0; i < count; i++) {
      final h = math.max(3.0, levels[i] * size.height);
      final x = i * (width + gap);
      if (x > size.width) break;
      final played = (i + 0.5) / count <= progress;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, width, h),
          const Radius.circular(2),
        ),
        Paint()..color = played ? color : color.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.levels != levels || old.progress != progress || old.color != color;
}

class AudioMessage extends StatefulWidget {
  const AudioMessage({super.key, required this.event, required this.color});

  final Event event;
  final Color color;

  @override
  State<AudioMessage> createState() => _AudioMessageState();
}

class _AudioMessageState extends State<AudioMessage> {
  AudioPlayer? _player;
  String? _file;
  bool _loading = false;
  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration? _total;
  final _subs = <StreamSubscription<Object?>>[];

  List<double> get _levels {
    final audio = widget.event.content.tryGetMap<String, Object?>(
      'org.matrix.msc1767.audio',
    );
    final raw = audio?['waveform'];
    if (raw is List && raw.isNotEmpty) {
      return [for (final v in raw) ((v as num) / 1024).clamp(0.05, 1.0)];
    }
    return List.generate(30, (i) => 0.3 + 0.4 * ((i * 7) % 5) / 5);
  }

  Duration? get _declared {
    final info = widget.event.infoMap;
    final ms =
        (info['duration'] as num?) ??
        (widget.event.content.tryGetMap<String, Object?>(
              'org.matrix.msc1767.audio',
            )?['duration']
            as num?);
    return ms == null ? null : Duration(milliseconds: ms.toInt());
  }

  Future<void> _toggle() async {
    final player = _player ??= AudioPlayer();
    if (_state == PlayerState.playing) {
      await player.pause();
      return;
    }
    if (_file == null) {
      setState(() => _loading = true);
      try {
        final file = await widget.event.downloadAndDecryptAttachment();
        final dir = await getTemporaryDirectory();
        final ext = p.extension(file.name).isEmpty
            ? '.m4a'
            : p.extension(file.name);
        final path = p.join(
          dir.path,
          'audio-${widget.event.eventId.hashCode}$ext',
        );
        await File(path).writeAsBytes(file.bytes);
        _file = path;
        _subs.addAll([
          player.onPlayerStateChanged.listen((s) {
            if (mounted) setState(() => _state = s);
          }),
          player.onPositionChanged.listen((d) {
            if (mounted) setState(() => _position = d);
          }),
          player.onDurationChanged.listen((d) {
            if (mounted) setState(() => _total = d);
          }),
          player.onPlayerComplete.listen((_) {
            if (mounted) setState(() => _position = Duration.zero);
          }),
        ]);
      } catch (_) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (mounted) setState(() => _loading = false);
    }
    await player.play(DeviceFileSource(_file!));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final total = _total ?? _declared ?? Duration.zero;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : _position.inMilliseconds / total.inMilliseconds;
    final playing = _state == PlayerState.playing;
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          GestureDetector(
            onTap: _loading ? null : _toggle,
            child: SizedBox(
              width: 32,
              height: 32,
              child: _loading
                  ? CupertinoActivityIndicator(color: widget.color)
                  : Icon(
                      playing
                          ? CupertinoIcons.pause_circle_fill
                          : CupertinoIcons.play_circle_fill,
                      size: 32,
                      color: widget.color,
                      semanticLabel: playing ? 'Pause' : 'Play',
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Waveform(
              levels: _levels,
              color: widget.color,
              progress: playing || _position > Duration.zero ? progress : 1,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _fmt(playing || _position > Duration.zero ? _position : total),
            style: TextStyle(
              fontSize: 12,
              color: widget.color.withValues(alpha: 0.8),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
