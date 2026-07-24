import '../models/app_state.dart';

abstract class UserStateRepository {
  Future<AppState?> fetchMyState({
    required String userId,
  });

  Future<void> upsertMyState({
    required String userId,
    required AppState state,
  });
}
