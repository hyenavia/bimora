import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

@pragma('vm:entry-point')
void bimoraRecordingTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_BimoraRecordingTaskHandler());
}

class _BimoraRecordingTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class RecordingForegroundService {
  static bool _initialized = false;

  static void init() {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'bimora_recording_channel',
        channelName: 'Perekaman Audio Bimora',
        channelDescription:
            'Menjaga perekaman audio tetap aktif saat layar terkunci.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowAutoRestart: false,
        stopWithTask: false,
      ),
    );
    _initialized = true;
  }

  static Future<void> start({required int chunkIndex}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    init();

    final permission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (permission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    if (await FlutterForegroundTask.isRunningService) {
      await update(chunkIndex: chunkIndex, paused: false);
      return;
    }

    await FlutterForegroundTask.startService(
      serviceId: 2026,
      serviceTypes: [ForegroundServiceTypes.microphone],
      notificationTitle: 'Bimora sedang merekam',
      notificationText: 'Potongan ke-$chunkIndex · Layar boleh dikunci',
      callback: bimoraRecordingTaskCallback,
    );
  }

  static Future<void> update({
    required int chunkIndex,
    required bool paused,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (!(await FlutterForegroundTask.isRunningService)) return;

    await FlutterForegroundTask.updateService(
      notificationTitle:
          paused ? 'Rekaman Bimora dijeda' : 'Bimora sedang merekam',
      notificationText: paused
          ? 'Potongan ke-$chunkIndex dijeda'
          : 'Potongan ke-$chunkIndex · Layar boleh dikunci',
    );
  }

  static Future<void> stop() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
