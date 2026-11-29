import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

abstract final class MatrixBootstrap {
  static bool encryptionAvailable = false;

  static Future<Client> createClient() async {
    try {
      await vod.init();
      encryptionAvailable = true;
    } catch (e) {
      Logs().w('Vodozemac unavailable, encryption disabled', e);
    }

    final directory = await getApplicationSupportDirectory();
    final path = p.join(directory.path, 'prism.sqlite');

    final useFfi = Platform.isWindows || Platform.isLinux;
    late final ffi.Database database;
    ffi.DatabaseFactory? factory;
    if (useFfi) {
      ffi.sqfliteFfiInit();
      factory = ffi.databaseFactoryFfi;
      database = await factory.openDatabase(path);
    } else {
      database = await sqflite.openDatabase(path);
    }

    final client = Client(
      'Prism',
      database: await MatrixSdkDatabase.init(
        'prism',
        database: database,
        sqfliteFactory: factory,
        fileStorageLocation: Uri.directory(p.join(directory.path, 'media')),
        deleteFilesAfterDuration: const Duration(days: 30),
      ),
      nativeImplementations: encryptionAvailable
          ? NativeImplementationsIsolate(
              compute,
              vodozemacInit: () => vod.init(),
            )
          : NativeImplementations.dummy,
      verificationMethods: {
        KeyVerificationMethod.emoji,
        KeyVerificationMethod.numbers,
      },
      supportedLoginTypes: {
        AuthenticationTypes.password,
        AuthenticationTypes.sso,
        AuthenticationTypes.token,
      },
      logLevel: kReleaseMode ? Level.warning : Level.info,
    );

    try {
      await client.init(waitForFirstSync: false);
    } catch (e, s) {
      Logs().e('Unable to restore session', e, s);
    }
    return client;
  }

  static String deviceName() {
    if (Platform.isIOS) return 'Prism for iOS';
    if (Platform.isAndroid) return 'Prism for Android';
    if (Platform.isMacOS) return 'Prism for macOS';
    if (Platform.isWindows) return 'Prism for Windows';
    if (Platform.isLinux) return 'Prism for Linux';
    return 'Prism';
  }
}
