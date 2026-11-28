import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import 'matrix_bootstrap.dart';

class OAuthCancelled implements Exception {}

abstract final class OAuthSignIn {
  static final clientUri = Uri.https('prism.likecapitalism.de');
  static const _scheme = 'de.likecapitalism.prism';
  static const _loopbackPort = 45773;

  static bool get _loopback => Platform.isWindows || Platform.isLinux;

  static Uri get redirectUri => _loopback
      ? Uri.parse('http://localhost:$_loopbackPort/callback')
      : Uri.parse('$_scheme:/callback');

  static String get _callbackScheme =>
      _loopback ? 'http://localhost:$_loopbackPort' : _scheme;

  static Future<bool> isAvailable(Client client) async {
    try {
      await client.getAuthMetadata();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> run(AppState state, {required bool signUp}) async {
    final client = state.client;
    final metadata = await client.getAuthMetadata();
    final information = OidcClientInformation(
      clientName: 'Prism',
      clientUri: clientUri,
      logoUri: null,
      tosUri: null,
      policyUri: null,
    );

    final cacheKey = '${metadata.issuer}|$redirectUri';
    final cachedId = state.oauthClientId(cacheKey);
    final OidcClientData clientData;
    if (cachedId != null) {
      clientData = OidcClientData(
        clientId: cachedId,
        clientIdIssuedAt: null,
        clientInformation: information,
        additionalProperties: const {},
      );
    } else {
      clientData = await client.registerOidcClient(
        redirectUris: [redirectUri],
        applicationType: OidcApplicationType.native,
        clientInformation: information,
      );
      await state.saveOauthClientId(cacheKey, clientData.clientId);
    }

    final session = await client.initOidcLoginSession(
      oidcClientData: clientData,
      redirectUri: redirectUri,
      prompt: signUp ? 'create' : null,
    );

    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(
        url: session.authenticationUri.toString(),
        callbackUrlScheme: _callbackScheme,
        options: const FlutterWebAuth2Options(
          useWebview: false,
          landingPageHtml: _landingPage,
        ),
      );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') throw OAuthCancelled();
      rethrow;
    }

    final returned = Uri.parse(result);
    final params = returned.queryParameters.isNotEmpty
        ? returned.queryParameters
        : Uri.splitQueryString(returned.fragment);
    final error = params['error'];
    if (error != null) {
      if (error == 'access_denied') throw OAuthCancelled();
      if (error == 'invalid_client' || error == 'unauthorized_client') {
        await state.prefs.remove('oauth_client:$cacheKey');
      }
      throw OidcException(
        error: error,
        errorDescription: params['error_description'],
      );
    }
    final code = params['code'];
    final returnedState = params['state'];
    if (code == null || returnedState == null) {
      throw OidcException(
        error: 'invalid_response',
        errorDescription: 'The server did not return a code.',
      );
    }

    await client.oidcLogin(session: session, code: code, state: returnedState);

    final deviceId = client.deviceID;
    if (deviceId != null) {
      try {
        await client.updateDevice(
          deviceId,
          displayName: MatrixBootstrap.deviceName(),
        );
      } catch (_) {}
    }
  }

  static const _landingPage = '''<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Prism</title>
<style>
body{margin:0;height:100vh;display:flex;align-items:center;justify-content:center;
background:#000;color:#fff;font:17px -apple-system,system-ui,sans-serif;text-align:center}
h1{font-size:28px;margin:0 0 8px}p{color:#8e8e93;margin:0}
</style></head>
<body><div><h1>You're in</h1><p>Head back to Prism to start chatting.</p></div></body></html>''';
}
