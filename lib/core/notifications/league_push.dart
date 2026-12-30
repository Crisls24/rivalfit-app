import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

final leaguePushProvider = Provider<LeaguePush?>((ref) => null);

class LeaguePush {
  LeaguePush(this._client, this._preferences);

  final SupabaseClient _client;
  final SharedPreferencesAsync _preferences;
  Future<void> _operations = Future.value();
  String? _signingOut;
  static const _installationKey = 'push_android_installation_id';
  static const _registrationKey = 'push_android_registration_pending';
  static const _promptKey = 'push_android_prompted';

  static Future<LeaguePush?> configure(SupabaseClient client) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    const settings = MethodChannel('rivalfit/app_settings');
    if (await settings.invokeMethod<bool>('hasFirebaseConfig') != true) {
      return null;
    }
    await Firebase.initializeApp();
    return LeaguePush(client, SharedPreferencesAsync());
  }

  Stream<RemoteMessage> get openedMessages =>
      FirebaseMessaging.onMessageOpenedApp;
  // ignore: deprecated_member_use
  Stream<String> get tokenChanges => FirebaseMessaging.instance.onTokenRefresh;
  Future<RemoteMessage?> initialMessage() =>
      FirebaseMessaging.instance.getInitialMessage();

  Future<void> _serialize(Future<void> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> sync({bool prompt = false}) async {
    final owner = _client.auth.currentUser?.id;
    await _serialize(() async {
      if (owner != _client.auth.currentUser?.id || _signingOut != null) return;
      final messaging = FirebaseMessaging.instance;
      var status =
          (await messaging.getNotificationSettings()).authorizationStatus;
      if (prompt &&
          owner != null &&
          status != AuthorizationStatus.authorized &&
          !(await _preferences.getBool(_promptKey) ?? false)) {
        if (_client.auth.currentUser?.id != owner || _signingOut != null) {
          return;
        }
        status = (await messaging.requestPermission()).authorizationStatus;
        await _preferences.setBool(_promptKey, true);
      }
      if (owner == null ||
          owner != _client.auth.currentUser?.id ||
          _signingOut != null) {
        return;
      }
      if (status != AuthorizationStatus.authorized) {
        await _unregister(owner);
        return;
      }
      // The server's v1 contract addresses FCM registration tokens.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token == null ||
          owner != _client.auth.currentUser?.id ||
          _signingOut != null) {
        return;
      }
      var installation = await _preferences.getString(_installationKey);
      if (installation == null) {
        installation = const Uuid().v4();
        await _preferences.setString(_installationKey, installation);
      }
      // Record the attempt before making a request that may time out after commit.
      await _preferences.setBool(_registrationKey, true);
      if (owner != _client.auth.currentUser?.id || _signingOut != null) return;
      await _client.rpc(
        'register_push_device_v1',
        params: {'p_installation_id': installation, 'p_fcm_token': token},
      );
    });
  }

  Future<void> _unregister(String owner) async {
    final installation = await _preferences.getString(_installationKey);
    if (installation == null ||
        !(await _preferences.getBool(_registrationKey) ?? false) ||
        _client.auth.currentUser?.id != owner) {
      return;
    }
    await _client
        .rpc(
          'unregister_push_device_v1',
          params: {'p_installation_id': installation},
        )
        .timeout(const Duration(seconds: 10));
    await _preferences.remove(_registrationKey);
  }

  Future<void> signOut(Future<void> Function() signOut) async {
    final owner = _client.auth.currentUser?.id;
    if (owner == null) return signOut();
    _signingOut = owner;
    try {
      await _serialize(() async {
        if (_client.auth.currentUser?.id != owner) return;
        await _unregister(owner);
        if (_client.auth.currentUser?.id == owner) await signOut();
      });
    } finally {
      _signingOut = null;
    }
  }
}
