import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RemoteConfigRepository {
  RemoteConfigRepository(this._remoteConfig);

  static const keyTranscriptionModel = 'ai_model_transcription';
  static const keySummaryModel = 'ai_model_summary';

  // Supported no-billing Gemini Developer API models on Firebase AI Logic.
  static const defaultTranscriptionModel = 'gemini-3.5-flash-lite';
  static const defaultSummaryModel = 'gemini-3.5-flash-lite';

  final FirebaseRemoteConfig _remoteConfig;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    try {
      await _remoteConfig.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval:
              kDebugMode ? const Duration(minutes: 1) : const Duration(hours: 1),
        ),
      );
      await _remoteConfig.setDefaults(const {
        keyTranscriptionModel: defaultTranscriptionModel,
        keySummaryModel: defaultSummaryModel,
      });
      await _remoteConfig.fetchAndActivate();
      _initialized = true;
    } catch (_) {
      // Offline or unconfigured Remote Config falls back safely to defaults.
    }
  }

  String get transcriptionModel {
    try {
      final value = _remoteConfig.getString(keyTranscriptionModel).trim();
      return value.isNotEmpty ? value : defaultTranscriptionModel;
    } catch (_) {
      return defaultTranscriptionModel;
    }
  }

  String get summaryModel {
    try {
      final value = _remoteConfig.getString(keySummaryModel).trim();
      return value.isNotEmpty ? value : defaultSummaryModel;
    } catch (_) {
      return defaultSummaryModel;
    }
  }
}

final remoteConfigRepositoryProvider = Provider<RemoteConfigRepository>(
  (ref) => RemoteConfigRepository(FirebaseRemoteConfig.instance),
);
