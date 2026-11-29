import 'dart:io';

import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../widgets/prism_mascot.dart';

abstract final class AppIcon {
  static const _channel = MethodChannel('prism/app_icon');

  static const moods = [
    MascotMood.happy,
    MascotMood.excited,
    MascotMood.wink,
    MascotMood.love,
    MascotMood.cool,
  ];

  static String label(MascotMood mood) => switch (mood) {
    MascotMood.happy => 'Happy',
    MascotMood.excited => 'Excited',
    MascotMood.wink => 'Wink',
    MascotMood.love => 'Love',
    MascotMood.cool => 'Cool',
    MascotMood.curious => 'Curious',
    MascotMood.sad => 'Sad',
  };

  static String key(String accent, MascotMood mood) =>
      '${accent.toLowerCase()}_${mood.name}';

  static String asset(String accent, MascotMood mood) =>
      'assets/app_icons/${key(accent, mood)}.png';

  static Future<void> apply(String accent, MascotMood mood) async {
    final name = key(accent, mood);
    final isDefault = name == 'mono_happy';
    try {
      if (Platform.isIOS || Platform.isAndroid) {
        await _channel.invokeMethod<void>('set', {
          'name': isDefault ? null : name,
        });
      } else {
        final png = isDefault
            ? null
            : (await rootBundle.load(asset(accent, mood))).buffer.asUint8List();
        await _channel.invokeMethod<void>('set', {'png': png});
      }
    } catch (e) {
      Logs().w('Could not change the app icon', e);
    }
  }
}
