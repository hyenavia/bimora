import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import 'audio_player_controller.dart';

class MiniAudioPlayerBar extends ConsumerWidget {
  const MiniAudioPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(audioPlayerControllerProvider);
    if (!playback.isVisible) return const SizedBox.shrink();

    final controller = ref.read(audioPlayerControllerProvider.notifier);
    final chunk = playback.activeChunk!;
    final totalMs = playback.duration.inMilliseconds > 0
        ? playback.duration.inMilliseconds
        : (chunk.durasiDetik * 1000).clamp(1000, 86400000);
    final posMs = playback.position.inMilliseconds.clamp(0, totalMs);

    return Container(
      decoration: const BoxDecoration(
        color: BimoraColors.midnightIndigo,
        border: Border(
          top: BorderSide(color: BimoraColors.ink, width: 2),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Potongan ${chunk.urutan} · ${formatMMSS(playback.position.inSeconds)} / ${formatMMSS(totalMs ~/ 1000)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: BimoraColors.lemon,
                          ),
                        ),
                        if (playback.label.isNotEmpty)
                          Text(
                            playback.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: BimoraColors.lavenderMist,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (playback.isLoading)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: BimoraColors.lemon,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: playback.isPlaying ? 'Jeda audio' : 'Putar audio',
                      style: IconButton.styleFrom(
                        backgroundColor: BimoraColors.mint,
                        foregroundColor: BimoraColors.ink,
                        side: const BorderSide(color: BimoraColors.ink, width: 2),
                      ),
                      icon: Icon(
                        playback.isPlaying ? Icons.pause : Icons.play_arrow,
                      ),
                      onPressed: controller.togglePlayPause,
                    ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Tutup pemutar',
                    style: IconButton.styleFrom(
                      backgroundColor: BimoraColors.coral,
                      foregroundColor: BimoraColors.ink,
                      side: const BorderSide(color: BimoraColors.ink, width: 2),
                    ),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: controller.close,
                  ),
                ],
              ),
              if (playback.errorMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  playback.errorMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: BimoraColors.coral,
                  ),
                ),
              ] else
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                    activeTrackColor: BimoraColors.lemon,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: BimoraColors.lemon,
                    overlayShape: SliderComponentShape.noOverlay,
                  ),
                  child: Slider(
                    value: posMs.toDouble(),
                    max: totalMs.toDouble(),
                    onChanged: (v) =>
                        controller.seek(Duration(milliseconds: v.round())),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
