import '../data/models/app_state.dart';

abstract class AppStorage {
  Future<AppState?> load({String? userId});

  Future<void> save(AppState state, {String? userId});

  Future<void> clear({String? userId});
}
