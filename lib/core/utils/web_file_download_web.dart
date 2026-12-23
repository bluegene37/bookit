// Gene - Dec, 19, 2026: trigger browser blob downloads so .ics and CSV files aren't blocked by data: URI rules
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> triggerWebFileDownload({
  required String content,
  required String filename,
  required String mimeType,
}) async {
  final blob = web.Blob(
    [content.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  final body = web.document.body;
  if (body == null) {
    web.URL.revokeObjectURL(url);
    return false;
  }
  body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
