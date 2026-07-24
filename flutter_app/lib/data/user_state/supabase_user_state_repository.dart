import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_state.dart';
import 'user_state_repository.dart';

class SupabaseUserStateRepository implements UserStateRepository {
  const SupabaseUserStateRepository({
    required SupabaseClient client,
    this.table = 'user_app_states',
  }) : _client = client;

  final SupabaseClient _client;
  final String table;

  @override
  Future<AppState?> fetchMyState({
    required String userId,
  }) async {
    final row = await _client
        .from(table)
        .select('state_json')
        .eq('user_id', userId)
        .maybeSingle();

    if (row == null) {
      return null;
    }

    final stateJson = _normalizeJson(row['state_json']);
    if (stateJson is Map<String, Object?>) {
      return AppState.fromJson(stateJson);
    }
    debugPrint('Supabase user app state has invalid JSON shape.');
    return null;
  }

  @override
  Future<void> upsertMyState({
    required String userId,
    required AppState state,
  }) async {
    await _client.from(table).upsert(
      {
        'user_id': userId,
        'state_json': state.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id',
    );
  }
}

Object? _normalizeJson(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries)
        entry.key.toString(): _normalizeJson(entry.value),
    };
  }
  if (value is List) {
    return [for (final item in value) _normalizeJson(item)];
  }
  return value;
}
