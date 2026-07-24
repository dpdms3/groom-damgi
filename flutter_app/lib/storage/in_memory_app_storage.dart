import '../data/models/app_state.dart';
import 'app_storage.dart';

class InMemoryAppStorage implements AppStorage {
  InMemoryAppStorage([AppState? initialState]) {
    _states[null] = initialState;
  }

  final Map<String?, AppState?> _states = <String?, AppState?>{};

  @override
  Future<AppState?> load({String? userId}) async {
    return _states[userId];
  }

  @override
  Future<void> save(AppState state, {String? userId}) async {
    _states[userId] = state;
  }

  @override
  Future<void> clear({String? userId}) async {
    _states.remove(userId);
  }
}
