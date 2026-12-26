import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browsers have no native "photo gallery" — the closest equivalent to
/// gal's save-to-gallery on mobile is triggering a normal file download.
void downloadBytesOnWeb(Uint8List bytes, String filename) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/png'));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  // Firefox needs the link in the page, and revoking the URL straight after
  // click() can cancel the download in Firefox/Safari, so wait a moment.
  web.document.body?.appendChild(link);
  link.click();
  link.remove();
  Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
}
