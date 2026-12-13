// Makes every picture on the website from the real app, with the sample data
// in tool/website_screens/sample_data.dart (website change request
// 29 Nov 2026, D1). From the project folder:
//   dart run tool/website_screens/make.dart
// Needs Python with pypdfium2 and Pillow (pip install pypdfium2 pillow); set
// SIMPLEK_PYTHON to its path if `python` isn't it.
import 'dart:io';

Future<void> main() async {
  final python = Platform.environment['SIMPLEK_PYTHON'] ?? 'python';
  const out = 'build/website_screens';
  final dir = Directory(out);
  if (dir.existsSync()) dir.deleteSync(recursive: true);

  Future<void> run(String command, List<String> args) async {
    final process = await Process.start(
      command,
      args,
      runInShell: true,
      mode: ProcessStartMode.inheritStdio,
      environment: {
        'SIMPLEK_WEBSITE_SCREENS': '1',
        'SIMPLEK_WEBSITE_SCREENS_DIR': out,
        'SIMPLEK_PYTHON': python,
      },
    );
    final code = await process.exitCode;
    if (code != 0) exit(code);
  }

  await run('flutter', ['test', 'tool/website_screens/screens_test.dart']);
  await run(python, ['tool/website_screens/finish.py', out]);
}
