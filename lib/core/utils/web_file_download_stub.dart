// Gene - Dec, 19, 2026: no-op stub on non-web platforms
Future<bool> triggerWebFileDownload({
  required String content,
  required String filename,
  required String mimeType,
}) async {
  return false;
}
