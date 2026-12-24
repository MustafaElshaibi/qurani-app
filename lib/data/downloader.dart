import 'dart:async';

import 'package:background_downloader/background_downloader.dart';

/// Why a download stopped.
enum DownloadProblem { connection, storage, notFound, other }

sealed class DownloadEvent {
  const DownloadEvent(this.id);
  final String id;
}

class DownloadWaiting extends DownloadEvent {
  const DownloadWaiting(super.id);
}

class DownloadRunning extends DownloadEvent {
  const DownloadRunning(super.id, {this.progress, this.total});

  /// From 0 to 1.
  final double? progress;
  final int? total;
}

class DownloadPaused extends DownloadEvent {
  const DownloadPaused(super.id);
}

class DownloadFinished extends DownloadEvent {
  const DownloadFinished(super.id);
}

/// Stopped because the app asked for it.
class DownloadCanceled extends DownloadEvent {
  const DownloadCanceled(super.id);
}

class DownloadFailed extends DownloadEvent {
  const DownloadFailed(super.id, this.problem);
  final DownloadProblem problem;
}

typedef DownloadJob = ({String id, String url, String folder, String file, String title});
typedef DownloadWords = ({String running, String progress, String done, String doneBody, String failed, String failedBody});

/// Moves files to the device, also while the app is in the background.
abstract interface class Downloader {
  /// Everything that happens, including what happened while the app was closed.
  Stream<DownloadEvent> get events;

  /// Starts it up and answers which downloads are still under way.
  Future<Set<String>> start({required bool wifiOnly});
  Future<void> add(List<DownloadJob> jobs);
  Future<bool> pause(String id);
  Future<bool> resume(String id);
  Future<void> cancel(List<String> ids);
  Future<void> setWifiOnly(bool on);

  /// What the notification says.
  void setWords(DownloadWords words);
  Future<void> askToNotify();
}

/// The phone's own download service: WorkManager on Android, URLSession on iOS. The file is
/// written to a temporary place and only moved to its name once every byte is there.
class BackgroundDownloader implements Downloader {
  static const _group = 'surahs';
  final _events = StreamController<DownloadEvent>.broadcast();
  FileDownloader get _files => FileDownloader();

  @override
  Stream<DownloadEvent> get events => _events.stream;

  @override
  Future<Set<String>> start({required bool wifiOnly}) async {
    await _files.configure(
      globalConfig: [
        (Config.holdingQueue, (3, null, null)),
        (Config.checkAvailableSpace, 100), // leave the phone 100 MB to breathe
        (Config.requestTimeout, const Duration(seconds: 60)),
      ],
      iOSConfig: [(Config.excludeFromCloudBackup, Config.always)],
    );
    _files.registerCallbacks(group: _group, taskStatusCallback: _status, taskProgressCallback: _progress);
    await _files.start();
    await setWifiOnly(wifiOnly);
    return {for (final t in await _files.allTasks(group: _group)) t.taskId};
  }

  void _status(TaskStatusUpdate u) {
    final id = u.task.taskId;
    _events.add(switch (u.status) {
      TaskStatus.enqueued || TaskStatus.waitingToRetry => DownloadWaiting(id),
      TaskStatus.running => DownloadRunning(id),
      TaskStatus.paused => DownloadPaused(id),
      TaskStatus.complete => DownloadFinished(id),
      TaskStatus.notFound => DownloadFailed(id, DownloadProblem.notFound),
      TaskStatus.canceled => DownloadCanceled(id),
      TaskStatus.failed => DownloadFailed(id, switch (u.exception) {
        TaskFileSystemException() => DownloadProblem.storage,
        TaskConnectionException() || TaskResumeException() => DownloadProblem.connection,
        TaskHttpException() => DownloadProblem.notFound,
        _ => DownloadProblem.other,
      }),
    });
  }

  void _progress(TaskProgressUpdate u) {
    if (u.progress < 0) return; // the plugin's codes for states, which arrive as a status too
    _events.add(DownloadRunning(u.task.taskId, progress: u.progress, total: u.expectedFileSize > 0 ? u.expectedFileSize : null));
  }

  @override
  Future<void> add(List<DownloadJob> jobs) => _files.enqueueAll([
    for (final j in jobs)
      DownloadTask(
        taskId: j.id,
        url: j.url,
        baseDirectory: BaseDirectory.applicationSupport,
        directory: j.folder,
        filename: j.file,
        displayName: j.title,
        group: _group,
        updates: Updates.statusAndProgress,
        allowPause: true,
        retries: 3,
      ),
  ]);

  @override
  Future<bool> pause(String id) async {
    final task = await _files.taskForId(id);
    return task is DownloadTask && await _files.pause(task);
  }

  @override
  Future<bool> resume(String id) async {
    final task = await _files.taskForId(id);
    return task is DownloadTask && await _files.resume(task);
  }

  @override
  Future<void> cancel(List<String> ids) => _files.cancelTasksWithIds(ids);

  @override
  Future<void> setWifiOnly(bool on) => _files.requireWiFi(on ? RequireWiFi.forAllTasks : RequireWiFi.forNoTasks);

  @override
  void setWords(DownloadWords w) => _files.configureNotificationForGroup(
    _group,
    running: TaskNotification(w.running, w.progress),
    complete: TaskNotification(w.done, w.doneBody),
    error: TaskNotification(w.failed, w.failedBody),
    progressBar: true,
    groupNotificationId: _group,
  );

  @override
  Future<void> askToNotify() async {
    const kind = PermissionType.notifications;
    if (await _files.permissions.status(kind) != PermissionStatus.granted) await _files.permissions.request(kind);
  }
}
