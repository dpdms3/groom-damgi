import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

enum SupabaseConnectionStatus {
  disabled,
  ready,
  failed,
}

class SupabaseConnectionResult {
  const SupabaseConnectionResult({
    required this.status,
    this.userId,
    this.message,
  });

  final SupabaseConnectionStatus status;
  final String? userId;
  final String? message;

  bool get isReady => status == SupabaseConnectionStatus.ready;
}

class SupabaseAppService {
  const SupabaseAppService({
    this.config = const SupabaseConfig(),
  });

  static bool _initialized = false;

  final SupabaseConfig config;

  bool get isConfigured => config.isConfigured;

  SupabaseClient? get client {
    if (!isConfigured || !_initialized) {
      return null;
    }
    return Supabase.instance.client;
  }

  String? get currentUserId => client?.auth.currentUser?.id;

  Future<SupabaseConnectionResult> initializeAnonymousAuth() async {
    if (!isConfigured) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      _initialized = true;

      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null) {
        await auth.signInAnonymously();
      }

      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      _initialized = false;
      debugPrint('Supabase anonymous auth failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }
}
