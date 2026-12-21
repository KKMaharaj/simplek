// A stand-in for Supabase. The real app runs against it, for the website
// pictures (website change request 29 Nov 2026, D1) and for the live demo
// (round 2, R16); all data comes from demo_data.dart, never from the live
// database, and nothing leaves the device.
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'demo_data.dart';

/// Requests the stand-in didn't know, to fill in while making the pictures.
final unknownRequests = <String>{};

class FakeBackend extends http.BaseClient {
  /// Every request it answered, as "METHOD path" (the demo's test checks
  /// that the app asks nothing of anyone else).
  final answered = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    final body = request is http.Request ? request.body : '';
    final path = uri.path;
    answered.add('${request.method} $path');
    try {
      return await _answer(request, uri, body, path);
    } on DemoRefusal catch (refusal) {
      return http.StreamedResponse(
        Stream.value(Uint8List.fromList(utf8.encode(jsonEncode(refusal.body)))),
        refusal.status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }
  }

  Future<http.StreamedResponse> _answer(
    http.BaseRequest request,
    Uri uri,
    String body,
    String path,
  ) async {
    Object? reply;
    var status = 200;
    var bytes = const <int>[];
    var type = 'application/json';
    int? total;
    if (path.startsWith('/rest/v1/rpc/')) {
      final name = path.substring('/rest/v1/rpc/'.length);
      // A call with no parameters sends the body `null`.
      final decoded = body.isEmpty ? null : jsonDecode(body);
      final params = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      reply = Sample.rpc(name, params);
      if (reply == Sample.unknown) {
        unknownRequests.add('rpc $name');
        reply = null;
      }
    } else if (path.startsWith('/rest/v1/')) {
      final table = path.substring('/rest/v1/'.length);
      if (request.method == 'GET' || request.method == 'HEAD') {
        final all = Sample.table(table);
        if (all == Sample.unknown) {
          unknownRequests.add('table $table ${uri.query}');
          reply = <Object>[];
        } else {
          final rows = [
            for (final row in all as List)
              Map<String, dynamic>.from(row as Map),
          ];
          final query = uri.queryParametersAll;
          final unpaged = runQuery(rows, {
            for (final e in query.entries)
              if (e.key != 'limit' && e.key != 'offset') e.key: e.value,
          }, null);
          total = unpaged.length;
          final list = runQuery(rows, query, request.headers['Range']);
          // invoice_items with products(hsn_sac_code, product_type)
          if (RegExp(
            r'(^|[ ,])products\(',
          ).hasMatch(query['select']?.first ?? '')) {
            for (final row in list) {
              row['products'] = Sample.products
                  .where((p) => p['id'] == row['product_id'])
                  .firstOrNull;
            }
          }
          // invoice_items with invoices!inner(invoice_date)
          if ((query['select']?.first ?? '').contains('invoices!inner')) {
            for (final row in list) {
              row['invoices'] = Sample.invoices.firstWhere(
                (i) => i['id'] == row['invoice_id'],
              );
            }
          }
          reply = list;
        }
        // .single() / .maybeSingle() ask for one object.
        final accept = request.headers['Accept'] ?? '';
        if (accept.contains('vnd.pgrst.object')) {
          final list = reply as List;
          if (list.isEmpty) {
            status = 406;
            reply = <String, dynamic>{'code': 'PGRST116', 'message': 'No rows'};
          } else {
            reply = list.first;
          }
        }
      } else if (Sample.keepWrites) {
        // The demo: saved in memory only, until the page is closed.
        final decoded = body.isEmpty ? null : jsonDecode(body);
        reply = Sample.write(
          request.method,
          table,
          uri.queryParametersAll,
          decoded,
        );
        if (reply == Sample.unknown) {
          unknownRequests.add('${request.method} $table');
          reply = <Object>[];
        }
        final accept = request.headers['Accept'] ?? '';
        if (accept.contains('vnd.pgrst.object')) {
          final list = reply as List;
          reply = list.isEmpty ? null : list.first;
        }
      } else {
        // Nothing is saved while making pictures.
        reply = <Object>[];
      }
    } else if (path.startsWith('/storage/v1/object/')) {
      final image = Sample.image(path);
      if (image == null) {
        unknownRequests.add('storage $path');
        status = 404;
        reply = {'message': 'Not found'};
      } else {
        bytes = image;
        type = 'image/png';
      }
    } else if (path.startsWith('/auth/v1/user')) {
      reply = Sample.userJson;
    } else if (path.startsWith('/functions/v1/')) {
      // The demo never reaches outside: lookups, invites and exports say it
      // works after signing up.
      reply = Sample.keepWrites
          ? <String, dynamic>{
              'success': false,
              'error': 'This works after you sign up.',
            }
          : <String, dynamic>{};
    } else {
      unknownRequests.add('${request.method} $path');
      reply = <String, dynamic>{};
    }
    final out = bytes.isNotEmpty ? bytes : utf8.encode(jsonEncode(reply));
    return http.StreamedResponse(
      Stream.value(Uint8List.fromList(out)),
      status,
      headers: {
        'content-type': type,
        if (total != null)
          'content-range': '0-${total == 0 ? 0 : total - 1}/$total',
      },
      request: request,
    );
  }
}

/// The signed-in sample owner, without any real login.
class SampleSessionStorage extends LocalStorage {
  const SampleSessionStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => true;

  @override
  Future<String?> accessToken() async => jsonEncode(Sample.sessionJson);

  @override
  Future<void> removePersistedSession() async {}

  @override
  Future<void> persistSession(String persistSessionString) async {}
}

/// A small part of PostgREST: the filters, order and paging the app uses.
List<Map<String, dynamic>> runQuery(
  List<Map<String, dynamic>> rows,
  Map<String, List<String>> query,
  String? range,
) {
  bool test(Map<String, dynamic> row, String column, String expression) {
    var negate = false;
    var e = expression;
    if (e.startsWith('not.')) {
      negate = true;
      e = e.substring(4);
    }
    final dot = e.indexOf('.');
    final op = e.substring(0, dot);
    final value = e.substring(dot + 1);
    final cell = row[column];
    final text = cell?.toString() ?? '';
    int compare() {
      if (cell is num) return cell.compareTo(num.parse(value));
      return text.compareTo(value);
    }

    final result = switch (op) {
      'eq' => text == value || (cell is num && cell == num.tryParse(value)),
      'neq' => text != value,
      'gt' => cell != null && compare() > 0,
      'gte' => cell != null && compare() >= 0,
      'lt' => cell != null && compare() < 0,
      'lte' => cell != null && compare() <= 0,
      'is' => value == 'null' ? cell == null : '$cell' == value,
      'in' =>
        value
            .substring(1, value.length - 1)
            .split(',')
            .map((v) => v.replaceAll('"', ''))
            .contains(text),
      'ilike' || 'like' => RegExp(
        '^${RegExp.escape(value).replaceAll('%', '.*').replaceAll(r'\*', '.*')}\$',
        caseSensitive: false,
      ).hasMatch(text),
      _ => true,
    };
    return negate ? !result : result;
  }

  bool orTest(Map<String, dynamic> row, String expression) {
    final inner = expression.substring(1, expression.length - 1);
    return inner.split(',').any((part) {
      final dot = part.indexOf('.');
      return test(row, part.substring(0, dot), part.substring(dot + 1));
    });
  }

  var out = rows.where((row) {
    for (final entry in query.entries) {
      final key = entry.key;
      if (const {
        'select',
        'order',
        'limit',
        'offset',
        'columns',
      }.contains(key)) {
        continue;
      }
      for (final value in entry.value) {
        if (key == 'or') {
          if (!orTest(row, value)) return false;
        } else if (key.contains('.')) {
          continue; // a filter on an embedded table
        } else if (!test(row, key, value)) {
          return false;
        }
      }
    }
    return true;
  }).toList();

  final order = query['order']?.first;
  if (order != null) {
    final keys = order.split(',').map((o) => o.split('.')).toList();
    out.sort((a, b) {
      for (final k in keys) {
        final x = a[k[0]];
        final y = b[k[0]];
        var c = 0;
        if (x == null && y == null) {
          c = 0;
        } else if (x == null) {
          c = 1;
        } else if (y == null) {
          c = -1;
        } else if (x is num && y is num) {
          c = x.compareTo(y);
        } else if (k[0].endsWith('_number')) {
          // INV/2026-27/9 before INV/2026-27/10.
          final xs = '$x'.split('/').last.padLeft(8, '0');
          final ys = '$y'.split('/').last.padLeft(8, '0');
          c = xs.compareTo(ys);
        } else {
          c = '$x'.compareTo('$y');
        }
        if (k.length > 1 && k[1] == 'desc') c = -c;
        if (c != 0) return c;
      }
      return 0;
    });
  }
  var from = int.tryParse(query['offset']?.first ?? '') ?? 0;
  int? count = int.tryParse(query['limit']?.first ?? '');
  if (range != null && range.contains('-')) {
    final parts = range.split('-');
    from = int.parse(parts[0]);
    count = int.parse(parts[1]) - from + 1;
  }
  if (from > 0) out = out.skip(from).toList();
  if (count != null) out = out.take(count).toList();
  return out;
}

/// An answer with an error status, as PostgREST gives it.
class DemoRefusal implements Exception {
  const DemoRefusal(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
}
