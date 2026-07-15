import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/app_state.dart';
import 'app_storage.dart';

class LocalAppStorage implements AppStorage {
  const LocalAppStorage();

  static const _stateKey = 'groom_damgi.app_state.v2';

  @override
  Future<AppState?> load() async {
    final preferences = await SharedPreferences.getInstance();
    final rawState = preferences.getString(_stateKey);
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
  Future<void> save(AppState state) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_stateKey, jsonEncode(state.toJson()));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_stateKey);
  }
}
