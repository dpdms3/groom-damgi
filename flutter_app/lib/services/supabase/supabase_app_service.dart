import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

enum SupabaseConnectionStatus {
  disabled,
  ready,
  failed,
}

enum SupabaseAuthSessionEvent {
  initialSession,
  passwordRecovery,
  signedIn,
  signedOut,
  tokenRefreshed,
  userUpdated,
  other,
}

class SupabaseAuthSessionChange {
  const SupabaseAuthSessionChange({
    required this.event,
    this.userId,
  });

  final SupabaseAuthSessionEvent event;
  final String? userId;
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

  String? get currentUserEmail => client?.auth.currentUser?.email;

  String? get currentUserDisplayName {
    final value = client?.auth.currentUser?.userMetadata?['display_name'];
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Stream<SupabaseAuthSessionChange>? get authStateChanges {
    final auth = client?.auth;
    if (auth == null) {
      return null;
    }
    return auth.onAuthStateChange.map(
      (state) => SupabaseAuthSessionChange(
        event: _authSessionEventFrom(state.event),
        userId: state.session?.user.id,
      ),
    );
  }

  SupabaseAuthSessionEvent _authSessionEventFrom(AuthChangeEvent event) {
    return switch (event) {
      AuthChangeEvent.initialSession => SupabaseAuthSessionEvent.initialSession,
      AuthChangeEvent.passwordRecovery =>
        SupabaseAuthSessionEvent.passwordRecovery,
      AuthChangeEvent.signedIn => SupabaseAuthSessionEvent.signedIn,
      AuthChangeEvent.signedOut => SupabaseAuthSessionEvent.signedOut,
      AuthChangeEvent.tokenRefreshed => SupabaseAuthSessionEvent.tokenRefreshed,
      AuthChangeEvent.userUpdated => SupabaseAuthSessionEvent.userUpdated,
      _ => SupabaseAuthSessionEvent.other,
    };
  }

  Future<SupabaseConnectionResult> initializeAuth() async {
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

      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      _initialized = false;
      debugPrint('Supabase auth initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<SupabaseConnectionResult> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await auth.signInWithPassword(
        email: email,
        password: password,
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase password sign in failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<SupabaseConnectionResult> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await auth.signUp(
        email: email,
        password: password,
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase password sign up failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<SupabaseConnectionResult> sendPasswordResetEmail({
    required String email,
    required String redirectTo,
  }) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: redirectTo,
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase password reset email failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<void> signOut() async {
    await client?.auth.signOut();
  }

  Future<SupabaseConnectionResult> updateDisplayName(String displayName) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await auth.updateUser(
        UserAttributes(
          data: {'display_name': displayName.trim()},
        ),
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase display name update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<SupabaseConnectionResult> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    final email = currentUserEmail;
    if (email == null || email.trim().isEmpty) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: 'Email is required to update password.',
      );
    }

    try {
      await auth.signInWithPassword(
        email: email.trim(),
        password: currentPassword,
      );
      await auth.updateUser(
        UserAttributes(password: newPassword),
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase password update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }

  Future<SupabaseConnectionResult> updateRecoveredPassword({
    required String newPassword,
  }) async {
    final auth = client?.auth;
    if (auth == null) {
      return const SupabaseConnectionResult(
        status: SupabaseConnectionStatus.disabled,
        message: 'Supabase URL/API key is not configured.',
      );
    }

    try {
      await auth.updateUser(
        UserAttributes(password: newPassword),
      );
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.ready,
        userId: auth.currentUser?.id,
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase recovered password update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return SupabaseConnectionResult(
        status: SupabaseConnectionStatus.failed,
        message: error.toString(),
      );
    }
  }
}
