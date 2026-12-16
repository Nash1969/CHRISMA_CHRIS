import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../config/env.dart';
import '../data/game_repository.dart';
import '../router/app_router.dart';

/// Firebase Cloud Messaging: registers this device with the backend and opens notification deep links.
/// Inactive (and harmless) when the build has no Firebase client configuration.
class PushService {
  PushService(this._repo, this._router, this._messenger);
  final GameRepository _repo;
  final GoRouter _router;
  final GlobalKey<ScaffoldMessengerState> _messenger;
  String? _token;
  final _subs = <StreamSubscription<Object?>>[];

  static Future<bool> initFirebase() async {
    if (!Env.hasFirebase) return false;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: Env.firebaseApiKey,
          appId: Env.firebaseAppId,
          messagingSenderId: Env.firebaseSenderId,
          projectId: Env.firebaseProjectId,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('Firebase init failed: $e');
      return false;
    }
  }

  Future<void> start() async {
    if (Firebase.apps.isEmpty) return;
    final fm = FirebaseMessaging.instance;
    _subs.add(_repo.authChanges().listen((uid) => uid == null ? _unregister() : _register()));
    if (_repo.currentUserId != null) await _register();
    _subs.add(fm.onTokenRefresh.listen((t) {
      _token = t;
      if (_repo.currentUserId != null) _repo.registerDevice(t, Env.appVersion).ignore();
    }));
    _subs.add(FirebaseMessaging.onMessage.listen(_foreground));
    _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_open));
    final initial = await fm.getInitialMessage();
    if (initial != null) _open(initial);
  }

  Future<void> _register() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      _token = await FirebaseMessaging.instance.getToken();
      if (_token != null) await _repo.registerDevice(_token!, Env.appVersion);
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> _unregister() async {
    final t = _token;
    if (t == null) return;
    try {
      await _repo.unregisterDevice(t);
    } catch (_) {}
  }

  void _foreground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    final route = m.data['route'] as String?;
    _messenger.currentState?.showSnackBar(SnackBar(
      content: Text('${n.title ?? ''}\n${n.body ?? ''}'.trim()),
      action: isSafeRoute(route) ? SnackBarAction(label: 'Open', onPressed: () => _router.push(route!)) : null,
    ));
  }

  void _open(RemoteMessage m) {
    final route = m.data['route'] as String?;
    if (isSafeRoute(route)) _router.push(route!);
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
  }
}
