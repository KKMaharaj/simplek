/// Android: Android's WorkManager runs [backgroundUploadDispatcher] when the
/// phone is online (as soon as it is back online after a change was kept on
/// the phone, and about every 15 minutes), even when Simplek is closed. The
/// task opens the saved login and this account's phone database and sends
/// what waits, with the same uploader the app uses.
///
/// While the app itself is running (open or in the background) the task does
/// nothing: the app uploads by itself then, and two uploaders must never
/// share the phone's database or refresh the login at the same time.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../main.dart';
import '../offline/local_tables.dart';
import '../offline/offline_copy.dart';

/// The name the running app's main isolate is known by in this process.
const _appRunningPort = 'simplek_app_running';
const _periodicTask = 'simplek-upload-periodic';
const _nowTask = 'simplek-upload-when-online';
const _taskName = 'simplek-upload';

/// Android only (iPhone uploads while the app is open; see NOTES.md).
bool get backgroundUploadSupported => !kIsWeb && Platform.isAndroid;

ReceivePort? _running;
bool _initialised = false;

/// Android may run several background tasks in the same isolate.
bool _supabaseStarted = false;

/// Called once at start-up: tells a background task in this process that
/// the app is running, so it leaves the upload to the app.
void markAppRunning() {
  if (!backgroundUploadSupported || _running != null) return;
  _running = ReceivePort();
  IsolateNameServer.removePortNameMapping(_appRunningPort);
  IsolateNameServer.registerPortWithName(_running!.sendPort, _appRunningPort);
}

Future<void> _initialise() async {
  if (_initialised) return;
  await Workmanager().initialize(backgroundUploadDispatcher);
  _initialised = true;
}

final _online = Constraints(networkType: NetworkType.connected);

/// After login: an upload about every 15 minutes while online.
Future<void> startBackgroundUpload() async {
  if (!backgroundUploadSupported) return;
  try {
    await _initialise();
    await Workmanager().registerPeriodicTask(
      _periodicTask,
      _taskName,
      frequency: const Duration(minutes: 15),
      constraints: _online,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (error) {
    debugPrint('Background upload not available: $error');
  }
}

/// After a change was kept on the phone: one upload as soon as the phone is
/// online, even if Simplek was closed by then.
Future<void> uploadWhenOnline() async {
  if (!backgroundUploadSupported) return;
  try {
    await _initialise();
    await Workmanager().registerOneOffTask(
      _nowTask,
      _taskName,
      constraints: _online,
      existingWorkPolicy: ExistingWorkPolicy.replace,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );
  } catch (error) {
    debugPrint('Background upload not available: $error');
  }
}

/// Log-out: no more background uploads for this phone until the next login.
Future<void> stopBackgroundUpload() async {
  if (!backgroundUploadSupported) return;
  try {
    await _initialise();
    await Workmanager().cancelAll();
  } catch (_) {}
}

/// The background task's entry point (runs in its own isolate).
@pragma('vm:entry-point')
void backgroundUploadDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      return await runBackgroundUpload();
    } catch (error) {
      debugPrint('Background upload waits: $error');
      return true; // Tried; the next run or the app carries on.
    }
  });
}

/// One background upload. True when there was nothing to do or it finished;
/// false asks Android to try again later (still offline).
Future<bool> runBackgroundUpload() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  if (IsolateNameServer.lookupPortByName(_appRunningPort) != null) {
    return true; // The app is running and uploads by itself.
  }
  if (!_supabaseStarted) {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    _supabaseStarted = true;
  }
  final auth = Supabase.instance.client.auth;
  final user = auth.currentUser;
  if (user == null) return true; // Logged out: nothing of anyone's to send.
  if (auth.currentSession?.isExpired ?? true) {
    try {
      await auth.refreshSession();
    } catch (_) {
      return false; // No internet yet, or the login must be renewed in the app.
    }
  }
  final tables = await openLocalTables(user.id);
  try {
    final waiting = (await tables.outbox()).where((i) => !i.rejected);
    if (waiting.isEmpty) return true;
    final copy = OfflineCopy(tables);
    await copy.load();
    OfflineSync.copy = copy;
    final result = await OfflineUploader.upload();
    return !result.offline;
  } finally {
    OfflineSync.copy = null;
    await tables.close();
  }
}
