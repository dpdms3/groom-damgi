import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/app_state.dart';
import 'app_storage.dart';

class LocalAppStorage implements AppStorage {
  const LocalAppStorage();

  static const _stateKey = 'groom_damgi.app_state.v2';

  String _keyForUser(String? userId) {
    final value = userId?.trim();
    if (value == null || value.isEmpty) {
      return _stateKey;
    }
    return '$_stateKey.$value';
  }

  @override
  Future<AppState?> load({String? userId}) async {
    final preferences = await SharedPreferences.getInstance();
    final rawState = preferences.getString(_keyForUser(userId));
    if (rawState == null || rawState.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(rawState);
      if (decoded is Map<String, Object?>) {
        return AppState.fromJson(decoded);
      }
    } on FormatException {
      return null;
    }

    return null;
  }

  @override
  Future<void> save(AppState state, {String? userId}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
        _keyForUser(userId), jsonEncode(state.toJson()));
  }

  @override
  Future<void> clear({String? userId}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_keyForUser(userId));
  }
}
