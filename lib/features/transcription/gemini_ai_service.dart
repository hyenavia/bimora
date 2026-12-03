import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/audio_chunk.dart';
import '../../data/repositories/remote_config_repository.dart';
import 'ai_prompts.dart';

class AiServiceFailure implements Exception {
  const AiServiceFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class GeminiAiService {
  String get activeTranscriptionModel;
  String get activeSummaryModel;

  Future<String> transcribeChunk(LocalAudioChunk chunk);

  Future<GeneratedSummaryResult> summarizeTranscript({
    required String transcript,
    required String topik,
    String dosen = '',
    String bab = '',
  });
}

// gemini-4-hydrogen and gemini-3.8-flash reject MINIMAL with 400; only flash-lite accepts it.
ThinkingLevel selectThinkingLevelForModel(
  String modelName, {
  required bool isTranscription,
}) {
  final lower = modelName.toLowerCase();
  if (isTranscription && lower.contains('flash-lite')) {
    return ThinkingLevel.minimal;
  }
  return ThinkingLevel.low;
}

bool isTransientAiError(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('503') ||
      text.contains('unavailable') ||
      text.contains('overloaded') ||
      text.contains('deadline expired') ||
      text.contains('timed out');
}

String formatReadableAiError(Object error, {required String actionLabel}) {
  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (lower.contains('deadline expired') || lower.contains('timed out')) {
    return 'Server Gemini terlalu lama memproses ($actionLabel). Coba ulangi atau gunakan model lebih ringan (gemini-3.8-flash / gemini-3.5-flash-lite) di Remote Config.';
  }
  if (lower.contains('503') ||
      lower.contains('overloaded') ||
      lower.contains('unavailable')) {
    return 'Server Gemini sedang padat sementara (503). Tunggu beberapa detik lalu tekan Ulangi.';
  }
  if (error is FirebaseAIException) {
    return 'Gagal $actionLabel dari Gemini: ${error.message}';
  }
  return 'Gagal $actionLabel: $raw';
}

class FirebaseGeminiAiService implements GeminiAiService {
  FirebaseGeminiAiService(this._remoteConfig);

  // Keeps inline payload safely under the 20 MB base64-encoded request cap.
  static const _maxInlineAudioBytes = 14 * 1024 * 1024;
  static const _retryDelays = [Duration(seconds: 3), Duration(seconds: 6)];

  final RemoteConfigRepository _remoteConfig;

  @override
  String get activeTranscriptionModel => _remoteConfig.transcriptionModel;

  @override
  String get activeSummaryModel => _remoteConfig.summaryModel;

  FirebaseAI _googleAI() => FirebaseAI.googleAI();

  static Schema _timedPointSchema() => Schema.object(
        properties: {
          'teks': Schema.string(),
          'waktu_detik': Schema.integer(nullable: true),
        },
        optionalProperties: const ['waktu_detik'],
      );

  static Schema _summaryResponseSchema() => Schema.object(
        properties: {
          'singkat': Schema.string(),
          'poin_bahasan': Schema.array(items: _timedPointSchema()),
          'keputusan': Schema.array(items: _timedPointSchema()),
          'pertanyaan_terbuka': Schema.array(items: _timedPointSchema()),
          'revisi': Schema.array(items: _timedPointSchema()),
        },
      );

  Future<T> _runWithTransientRetry<T>(Future<T> Function() action) async {
    var attempt = 0;
    while (true) {
      try {
        return await action();
      } catch (e) {
        if (!isTransientAiError(e) || attempt >= _retryDelays.length) {
          rethrow;
        }
        await Future<void>.delayed(_retryDelays[attempt]);
        attempt++;
      }
    }
  }

  @override
  Future<String> transcribeChunk(LocalAudioChunk chunk) async {
    final file = File(chunk.pathFile);
    if (!await file.exists()) {
      throw const AiServiceFailure(
        'Berkas audio potongan ini tidak ditemukan di penyimpanan lokal HP.',
      );
    }

    final size = await file.length();
    if (size <= 0) {
      throw const AiServiceFailure(
        'Berkas audio kosong dan tidak dapat ditranskripsi.',
      );
    }
    if (size > _maxInlineAudioBytes) {
      throw AiServiceFailure(
        'Ukuran potongan (${formatBytesReadable(size)}) melebihi batas aman 14 MB untuk pengiriman langsung ke Gemini.',
      );
    }

    try {
      final bytes = await file.readAsBytes();
      final mimeType = detectAudioMimeType(chunk.pathFile);
      final modelName = activeTranscriptionModel;
      final level = selectThinkingLevelForModel(
        modelName,
        isTranscription: true,
      );
      final model = _googleAI().generativeModel(
        model: modelName,
        generationConfig: GenerationConfig(
          temperature: 0.1,
          thinkingConfig: ThinkingConfig.withThinkingLevel(level),
        ),
      );

      final response = await _runWithTransientRetry(
        () => model.generateContent([
          Content.multi([
            TextPart(transcriptionSystemPrompt),
            InlineDataPart(mimeType, bytes),
          ]),
        ]),
      );

      final text = response.text?.trim() ?? '';
      if (text.isEmpty) {
        throw const AiServiceFailure(
          'Gemini tidak mengembalikan teks transkrip. Coba ulangi potongan ini.',
        );
      }
      return text;
    } on AiServiceFailure {
      rethrow;
    } on ServiceApiNotEnabled {
      throw const AiServiceFailure(
        'Firebase AI Logic (Gemini Developer API) belum diaktifkan di Firebase Console proyek ini.',
      );
    } on QuotaExceeded {
      throw const AiServiceFailure(
        'Kuota gratis Gemini sedang habis sementara. Tunggu beberapa menit lalu ulangi potongan ini.',
      );
    } catch (e) {
      throw AiServiceFailure(
        formatReadableAiError(e, actionLabel: 'transkripsi'),
      );
    }
  }

  @override
  Future<GeneratedSummaryResult> summarizeTranscript({
    required String transcript,
    required String topik,
    String dosen = '',
    String bab = '',
  }) async {
    if (transcript.trim().isEmpty) {
      throw const AiServiceFailure(
        'Transkrip masih kosong. Isi atau koreksi transkrip dulu.',
      );
    }

    try {
      final modelName = activeSummaryModel;
      final level = selectThinkingLevelForModel(
        modelName,
        isTranscription: false,
      );
      final model = _googleAI().generativeModel(
        model: modelName,
        generationConfig: GenerationConfig(
          temperature: 0.2,
          thinkingConfig: ThinkingConfig.withThinkingLevel(level),
          responseMimeType: 'application/json',
          responseSchema: _summaryResponseSchema(),
        ),
      );

      final prompt = buildSummaryPrompt(
        transcript: transcript,
        topik: topik,
        dosen: dosen,
        bab: bab,
      );
      final response = await _runWithTransientRetry(
        () => model.generateContent([Content.text(prompt)]),
      );
      final rawText = response.text?.trim() ?? '';
      if (rawText.isEmpty) {
        throw const AiServiceFailure('Gemini tidak mengembalikan rangkuman.');
      }
      return parseSummaryResponseJson(rawText);
    } on AiServiceFailure {
      rethrow;
    } on FormatException catch (e) {
      throw AiServiceFailure('Format JSON rangkuman tidak valid: ${e.message}');
    } on ServiceApiNotEnabled {
      throw const AiServiceFailure(
        'Firebase AI Logic (Gemini Developer API) belum diaktifkan di Firebase Console proyek ini.',
      );
    } on QuotaExceeded {
      throw const AiServiceFailure(
        'Kuota gratis Gemini sedang habis sementara. Tunggu sebentar lalu coba lagi.',
      );
    } catch (e) {
      throw AiServiceFailure(
        formatReadableAiError(e, actionLabel: 'merangkum'),
      );
    }
  }
}

final geminiAiServiceProvider = Provider<GeminiAiService>(
  (ref) => FirebaseGeminiAiService(ref.watch(remoteConfigRepositoryProvider)),
);
