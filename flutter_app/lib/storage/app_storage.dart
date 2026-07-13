import '../data/models/app_state.dart';

abstract class AppStorage {
  Future<AppState?> load();

  Future<void> save(AppState state);

  Future<void> clear();
}
