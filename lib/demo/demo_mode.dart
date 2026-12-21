// Round 2, R16: the live demo. `/app/?demo=1` opens the real app on the
// sample business, Malnad Kitchen, with no login. Everything runs in memory
// against demo_backend.dart: no Supabase reads or writes, nothing kept in
// the browser, nothing counted toward a plan. Closing or reloading the page
// starts it fresh.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'demo_backend.dart';
import 'demo_data.dart';

abstract final class DemoMode {
  /// True while the app runs as the demo.
  static bool on = false;

  /// Where the demo's stand-in "server" lives: a name that can never be
  /// reached, so no request can go anywhere by mistake.
  static const host = 'https://demo.simplek.invalid';

  static const signUpMessage = 'This works after you sign up.';

  /// The demo's address.
  static const link = 'https://simplek.in/app/?demo=1';

  /// The web app was opened with `?demo=1`.
  static bool get requested =>
      kIsWeb && Uri.base.queryParameters['demo'] == '1';

  /// The stand-in, with every request it answered.
  static FakeBackend? backend;

  /// Starts the app as the demo, in place of Supabase.initialize.
  static Future<void> start() async {
    on = true;
    // Kept in memory only: nothing of the demo stays in this browser, and a
    // real login saved here is never touched.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterSecureStorage.setMockInitialValues({});
    Sample.today = DateTime.now();
    Sample.keepWrites = true;
    Sample.build();
    try {
      Sample.images['logo.png'] = (await rootBundle.load(
        'assets/demo/malnad-kitchen-logo.png',
      )).buffer.asUint8List();
      Sample.images['signature.png'] = await _signature();
    } catch (_) {
      // The invoice shows without them.
    }
    backend = FakeBackend();
    await Supabase.initialize(
      url: host,
      publishableKey: 'demo',
      httpClient: backend,
      authOptions: const FlutterAuthClientOptions(
        localStorage: SampleSessionStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  }

  /// "Start free": sign-up in a fresh page, with nothing of the demo.
  static Future<void> startFree() => _open('/app/?signup=1');

  /// "Reset demo": the sample business as it was.
  static Future<void> reset() => _open('/app/?demo=1');

  /// Leaving the demo (Log out): the login page.
  static Future<void> leave() => _open('/app/');

  static Future<void> _open(String path) =>
      launchUrl(Uri.base.resolve(path), webOnlyWindowName: '_self');

  /// Opens the demo: in this page on the web, in the browser from the
  /// phone apps (the demo is a web page).
  static Future<void> open() => kIsWeb
      ? _open('/app/?demo=1')
      : launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);

  /// Malnad Kitchen's sample signature, drawn (the same as the pictures').
  static Future<Uint8List> _signature() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final pen = Paint()
      ..color = const Color(0xFF1B2A6B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(20, 80)
      ..cubicTo(40, 10, 70, 10, 60, 70)
      ..cubicTo(55, 100, 90, 40, 110, 60)
      ..cubicTo(125, 75, 140, 30, 160, 55)
      ..cubicTo(175, 75, 190, 40, 210, 58)
      ..cubicTo(230, 76, 250, 30, 270, 62)
      ..cubicTo(285, 85, 310, 50, 340, 48);
    canvas
      ..drawPath(path, pen)
      ..drawLine(const Offset(40, 98), const Offset(320, 92), pen);
    final image = await recorder.endRecording().toImage(360, 120);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  }
}
