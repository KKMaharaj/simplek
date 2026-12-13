// C8 (13 Dec 2026): super admin with email and password only. The lock and
// the logging are checked on the server
// (supabase/tests/20261215_admin_password_login_regressions.sql).
import 'package:flutter_test/flutter_test.dart';
import 'package:simplek/main.dart';

void main() {
  test('the admin password step says how many tries are left', () {
    expect(
      adminSignInMessage({'ok': false, 'left': 4}),
      'Wrong password. 4 more tries before a 15-minute lock.',
    );
    expect(
      adminSignInMessage({'ok': false, 'left': 1}),
      'Wrong password. 1 more try before a 15-minute lock.',
    );
    expect(
      adminSignInMessage({'ok': false, 'locked_minutes': 15}),
      'Too many wrong passwords. The admin area is locked; try again in '
      '15 minutes.',
    );
    expect(
      adminSignInMessage({'ok': false, 'locked_minutes': 1}),
      endsWith('try again in 1 minute.'),
    );
  });
}
