// The nightly backup's helper scripts (tool/backup, CR-25B B5): which old
// copies are deleted, and that an encrypted backup opens again.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Git's bash on Windows (a bare "bash" there can be WSL's).
final _bash = Platform.isWindows
    ? r'C:\Program Files\Git\bin\bash.exe'
    : '/bin/bash';

ProcessResult _run(String script, {Map<String, String>? environment}) =>
    Process.runSync(_bash, ['-c', script], environment: environment);

void main() {
  final missing = File(_bash).existsSync() ? null : 'needs bash';

  group('old copies', () {
    List<String> deleted(int count, int keep) {
      final names = [
        for (var i = 0; i < count; i++)
          'daily/simplek-backup-'
              '${DateTime.utc(2026, 11, 20 + i).toIso8601String().substring(0, 10)}'
              '.tar.gz.gpg',
      ];
      final input = names.isEmpty ? '' : "printf '%s\\n' ${names.join(' ')} |";
      final result = _run(
        '$input bash tool/backup/older_than_newest.sh $keep'
        '${names.isEmpty ? ' < /dev/null' : ''}',
      );
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final out = '${result.stdout}'.trim();
      final printed = out.isEmpty ? <String>[] : out.split(RegExp(r'\r?\n'));
      // Only ever the oldest ones.
      expect(printed, names.take(printed.length));
      return printed;
    }

    test('nothing is deleted up to the number to keep', () {
      expect(deleted(0, 30), isEmpty);
      expect(deleted(1, 30), isEmpty);
      expect(deleted(30, 30), isEmpty);
    });

    test('beyond it, only the oldest are deleted', () {
      expect(deleted(31, 30), ['daily/simplek-backup-2026-11-20.tar.gz.gpg']);
      expect(deleted(35, 30), hasLength(5));
    });
  }, skip: missing);

  test('an encrypted backup opens with the passphrase, not with another, and '
      'no plain copy is left', () {
    final result = _run(
      r'''
set -euo pipefail
work=$(mktemp -d)
export GNUPGHOME="$work/gpg"
mkdir "$GNUPGHOME"
trap 'gpgconf --kill all >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
mkdir -p "$work/backup/db"
echo 'COPY "public"."invoices"' > "$work/backup/db/data.sql"
bash tool/backup/pack_and_encrypt.sh "$work/backup" "$work/out.gpg"
[ ! -e "$work/backup" ] || { echo "plain folder left"; exit 1; }
[ ! -e "$work/out.gpg.plain.tar.gz" ] || { echo "plain archive left"; exit 1; }
open() {
  gpg --batch --quiet --pinentry-mode loopback --passphrase "$1" \
    --output "$work/opened" --yes --decrypt "$work/out.gpg" 2>/dev/null
}
if open wrong; then echo "opened with a wrong passphrase"; exit 1; fi
open "$BACKUP_PASSPHRASE"
tar -xzOf "$work/opened" backup/db/data.sql
''',
      environment: {'BACKUP_PASSPHRASE': 'test only passphrase'},
    );
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect('${result.stdout}'.trim(), 'COPY "public"."invoices"');
  }, skip: missing);

  test('helper scripts are run through bash', () {
    // Files added on Windows aren't marked runnable, so GitHub's Linux
    // machine refuses to start them directly (exit code 126, 15 Dec 2026).
    final script = File('tool/backup/nightly_backup.sh').readAsStringSync();
    final calls = RegExp(
      r'(\S+) "\$\(dirname "\$0"\)/\w+\.sh"',
    ).allMatches(script);
    expect(calls, hasLength(2));
    expect(calls.map((call) => call[1]), everyElement('bash'));
  });

  test('the workflow uses an exact tool version', () {
    final workflow = File(
      '.github/workflows/nightly-backup.yml',
    ).readAsStringSync();
    expect(workflow, isNot(contains('version: latest')));
    expect(workflow, matches(RegExp(r'version: \d+\.\d+\.\d+')));
  });
}
