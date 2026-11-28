import 'dart:math';

import 'package:matrix/matrix.dart';

import '../services/matrix_bootstrap.dart';

abstract final class Stages {
  static const dummy = 'm.login.dummy';
  static const terms = 'm.login.terms';
  static const token = 'm.login.registration_token';
  static const email = 'm.login.email.identity';
  static const captcha = 'm.login.recaptcha';

  static const native = {dummy, terms, token, email};
  static const known = {...native, captcha};
}

class Policy {
  const Policy(this.name, this.url);

  final String name;
  final Uri url;
}

class StageFailure implements Exception {
  StageFailure(this.message);

  final String message;
}

class Registration {
  Registration({
    required this.client,
    required this.username,
    required this.password,
  });

  final Client client;
  final String username;
  final String password;

  String? session;
  List<String> plan = const [];
  Set<String> completed = {};
  Map<String, Object?> params = const {};
  String? email;
  String? _sid;
  int _sendAttempt = 0;

  final String clientSecret = _randomSecret();

  static String _randomSecret() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }

  String? get nextStage {
    for (final stage in plan) {
      if (!completed.contains(stage)) return stage;
    }
    return null;
  }

  List<String> get visibleStages =>
      plan.where((s) => s != Stages.dummy).toList(growable: false);

  double get progress {
    final visible = visibleStages;
    if (visible.isEmpty) return 1;
    return visible.where(completed.contains).length / visible.length;
  }

  Future<bool> start() => _send(null);

  Future<bool> completeDummy() =>
      _send(AuthenticationData(type: Stages.dummy, session: session));

  Future<bool> acceptTerms() =>
      _send(AuthenticationData(type: Stages.terms, session: session));

  Future<bool> submitToken(String token) async {
    final valid = await client.registrationTokenValidity(token);
    if (!valid) throw StageFailure('That invite code isn’t valid.');
    return _send(
      AuthenticationData(
        type: Stages.token,
        session: session,
        additionalFields: {'token': token},
      ),
    );
  }

  Future<void> sendEmail(String address) async {
    if (address != email) {
      email = address;
      _sendAttempt = 0;
    }
    _sendAttempt++;
    final response = await client.requestTokenToRegisterEmail(
      clientSecret,
      address,
      _sendAttempt,
    );
    _sid = response.sid;
  }

  bool get emailSent => _sid != null;

  Future<bool> confirmEmail() {
    final sid = _sid;
    if (sid == null) throw StageFailure('Send the email first.');
    return _send(
      AuthenticationData(
        type: Stages.email,
        session: session,
        additionalFields: {
          'threepid_creds': {'sid': sid, 'client_secret': clientSecret},
        },
      ),
    );
  }

  Future<bool> confirmFallback() => _send(AuthenticationData(session: session));

  Uri fallbackUri(String stage) {
    final base = client.homeserver!;
    return base.replace(
      path:
          '${base.path.replaceAll(RegExp(r'/+$'), '')}/_matrix/client/v3/auth/${Uri.encodeComponent(stage)}/fallback/web',
      queryParameters: {'session': session ?? ''},
    );
  }

  List<Policy> get policies {
    final terms = params[Stages.terms];
    if (terms is! Map) return const [];
    final policies = terms['policies'];
    if (policies is! Map) return const [];
    final result = <Policy>[];
    for (final entry in policies.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final localized = value['en'] is Map
          ? value['en'] as Map
          : value.values.whereType<Map>().firstOrNull;
      final url = localized?['url'];
      if (url is! String) continue;
      result.add(
        Policy(
          (localized?['name'] as String?) ?? entry.key.toString(),
          Uri.parse(url),
        ),
      );
    }
    return result;
  }

  Future<bool> _send(AuthenticationData? auth) async {
    try {
      await client.register(
        username: username,
        password: password,
        initialDeviceDisplayName: MatrixBootstrap.deviceName(),
        auth: auth,
      );
      return true;
    } on MatrixException catch (e) {
      final flows = e.authenticationFlows;
      if (flows == null || e.session == null) rethrow;
      session = e.session;
      completed = e.completedAuthenticationFlows.toSet();
      params = e.authenticationParams ?? const {};
      if (plan.isEmpty) plan = _pick(flows);
      if (auth != null && e.raw['errcode'] != null) {
        throw StageFailure(_stageMessage(auth.type, e));
      }
      if (nextStage == Stages.dummy) return completeDummy();
      return false;
    }
  }

  String _stageMessage(String? type, MatrixException e) {
    if (type == Stages.email) {
      return 'Not confirmed yet. Tap the link in the email, then try again.';
    }
    if (type == null) {
      return 'That step isn’t finished yet. Open it again and complete it.';
    }
    return e.errorMessage;
  }

  static List<String> _pick(List<AuthenticationFlow> flows) {
    int score(AuthenticationFlow f) {
      final unknown = f.stages.where((s) => !Stages.known.contains(s)).length;
      final web = f.stages.where((s) => !Stages.native.contains(s)).length;
      return unknown * 100 + web * 10 + f.stages.length;
    }

    final sorted = [...flows]..sort((a, b) => score(a).compareTo(score(b)));
    return sorted.first.stages;
  }
}
