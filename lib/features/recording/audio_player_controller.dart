import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../data/local/audio_chunk.dart';

class AudioPlaybackState {
  const AudioPlaybackState({
    this.activeChunk,
    this.label = '',
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.errorMessage,
  });

  final LocalAudioChunk? activeChunk;
  final String label;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final String? errorMessage;

  bool get isVisible => activeChunk != null;

  AudioPlaybackState copyWith({
    LocalAudioChunk? activeChunk,
    String? label,
    bool? isPlaying,
    bool? isLoading,
    Duration? position,
    Duration? duration,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioPlaybackState(
      activeChunk: activeChunk ?? this.activeChunk,
      label: label ?? this.label,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AudioPlayerController extends Notifier<AudioPlaybackState> {
  AudioPlayer? _player;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  String? _loadedPath;

  @override
  AudioPlaybackState build() {
    ref.onDispose(_disposePlayer);
    return const AudioPlaybackState();
  }

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final player = AudioPlayer();
    _player = player;
    _posSub = player.positionStream.listen((pos) {
      if (state.isVisible) {
        state = state.copyWith(position: pos);
      }
    });
    _durSub = player.durationStream.listen((dur) {
      if (state.isVisible && dur != null) {
        state = state.copyWith(duration: dur);
      }
    });
    _stateSub = player.playerStateStream.listen((ps) {
      if (!state.isVisible) return;
      final completed = ps.processingState == ProcessingState.completed;
      state = state.copyWith(
        isPlaying: ps.playing && !completed,
        isLoading: ps.processingState == ProcessingState.loading ||
            ps.processingState == ProcessingState.buffering,
      );
      if (completed) {
        player.seek(Duration.zero);
        player.pause();
      }
    });
    return player;
  }

  Future<void> playChunk(
    LocalAudioChunk chunk, {
    int startSeconds = 0,
    String? label,
  }) async {
    final file = File(chunk.pathFile);
    if (!await file.exists()) {
      state = state.copyWith(
        activeChunk: chunk,
        label: label ?? 'Potongan ${chunk.urutan}',
        isPlaying: false,
        errorMessage: 'Berkas audio lokal tidak ditemukan di perangkat ini.',
      );
      return;
    }

    final player = _ensurePlayer();
    state = state.copyWith(
      activeChunk: chunk,
      label: label ?? 'Potongan ${chunk.urutan}',
      isLoading: true,
      clearError: true,
    );

    try {
      if (_loadedPath != chunk.pathFile) {
        final dur = await player.setFilePath(chunk.pathFile);
        _loadedPath = chunk.pathFile;
        state = state.copyWith(duration: dur ?? Duration(seconds: chunk.durasiDetik));
      }
      await player.seek(Duration(seconds: startSeconds.clamp(0, 86400)));
      await player.play();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: 'Gagal memutar audio: $e',
      );
    }
  }

  Future<bool> playAtSessionSecond(
    List<LocalAudioChunk> chunks,
    int targetSeconds, {
    String? label,
  }) async {
    final resolved = resolveChunkAtSessionSecond(chunks, targetSeconds);
    if (resolved == null) return false;
    await playChunk(
      resolved.chunk,
      startSeconds: resolved.relativeSeconds,
      label: label,
    );
    return true;
  }

  Future<void> togglePlayPause() async {
    final player = _player;
    if (player == null) return;
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  Future<void> seek(Duration position) async {
    await _player?.seek(position);
  }

  Future<void> close() async {
    await _player?.stop();
    _loadedPath = null;
    state = const AudioPlaybackState();
  }

  void _disposePlayer() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player?.dispose();
    _player = null;
  }
}

final audioPlayerControllerProvider =
    NotifierProvider<AudioPlayerController, AudioPlaybackState>(
  AudioPlayerController.new,
);
