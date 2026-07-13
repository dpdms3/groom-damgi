import '../data/models/app_state.dart';
import 'app_storage.dart';

class InMemoryAppStorage implements AppStorage {
  InMemoryAppStorage([AppState? initialState]) : _state = initialState;

  AppState? _state;

  @override
  Future<AppState?> load() async {
    return _state;
  }

  @override
  Future<void> save(AppState state) async {
    _state = state;
  }

  @override
  Future<void> clear() async {
    _state = null;
  }
}
