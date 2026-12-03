import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:minezweeper/src/model/config.dart';
import 'package:minezweeper/src/state/config.dart';
import 'package:minezweeper/src/state/user.dart';

/// Process-wide Riverpod providers, created once at startup.
class AppProvider {
  /// Returns the provider created by [AppProvider.create].
  factory AppProvider() => _instance!;
  AppProvider._(this.configProvider, this.userProvider);

  /// Settings and theme state.
  final ChangeNotifierProvider<AppConfigState> configProvider;

  /// Signed-in user state.
  final ChangeNotifierProvider<UserState> userProvider;

  static AppProvider? _instance;

  /// Loads saved settings and creates the providers.
  ///
  /// A settings load failure falls back to defaults so the game still starts.
  /// With [useDefaults] the load is skipped entirely; set [rethrowOnError] to
  /// let `main` decide what a construction failure means.
  static Future<void> create({
    bool useDefaults = false,
    bool rethrowOnError = false,
  }) async {
    if (_instance != null) {
      return;
    }
    try {
      final config = AppConfig();
      if (!useDefaults) {
        await config.load();
      }
      final configProvider = ChangeNotifierProvider(
        (_) => AppConfigState(config),
      );
      final userProvider = ChangeNotifierProvider((_) => UserState());
      _instance = AppProvider._(configProvider, userProvider);
    } on Object catch (error, stack) {
      debugPrint('AppProvider.create failed: $error\n$stack');
      if (rethrowOnError) {
        rethrow;
      }
    }
  }
}
