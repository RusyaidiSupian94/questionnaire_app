import 'dart:convert';
import 'dart:js_interop';

/// Thin wrapper around SweetAlert2 (loaded by web/index.html through scripts/setup-web.sh).
/// `window.appSwal(options)` is defined there because `Swal.fire` needs `this` to be `Swal`.
@JS('appSwal')
external JSPromise<JSAny?> _appSwal(JSAny? options);

class SwalResult {
  final bool confirmed;
  final bool denied;
  final bool dismissed;
  final dynamic value;
  const SwalResult({this.confirmed = false, this.denied = false, this.dismissed = false, this.value});
}

/// Opens a SweetAlert2 popup and completes when it closes. Throws if SweetAlert2 is not loaded.
Future<SwalResult> swalFire(Map<String, dynamic> options) async {
  final raw = await _appSwal(options.jsify()).toDart;
  final m = raw.dartify();
  if (m is Map) {
    return SwalResult(
      confirmed: m['isConfirmed'] == true,
      denied: m['isDenied'] == true,
      dismissed: m['isDismissed'] == true,
      value: m['value'],
    );
  }
  return const SwalResult();
}

/// Escapes text before it is placed inside SweetAlert2's `html` option.
String swalEscape(String text) => const HtmlEscape().convert(text);
