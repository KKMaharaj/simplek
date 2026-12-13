import 'package:web/web.dart' as web;

import 'url_keys.dart';

/// The web app: reads and rewrites the list keys in the query part of the
/// address. Other query values (a sign-in link's `code`, `signup`) and the
/// part after `#`, which belongs to Flutter's own navigation, are kept, and
/// so is the history entry's state, so Back and Forward work as before.
abstract final class UrlState {
  static Map<String, String> read() =>
      Uri.parse(web.window.location.href).queryParameters;

  /// Sets the list keys to [params] (empty values are removed) without
  /// adding a history entry.
  static void replace(Map<String, String> params) {
    final href = web.window.location.href;
    final next = withListQuery(href, params);
    if (next == href) return;
    web.window.history.replaceState(web.window.history.state, '', next);
  }

  /// Removes one query value (an invite link's `accept`) from the address.
  static void drop(String key) {
    final uri = Uri.parse(web.window.location.href);
    if (!uri.queryParameters.containsKey(key)) return;
    final query = Map.of(uri.queryParameters)..remove(key);
    final next = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
      queryParameters: query.isEmpty ? null : query,
      fragment: uri.fragment.isEmpty ? null : uri.fragment,
    ).toString();
    web.window.history.replaceState(web.window.history.state, '', next);
  }
}
