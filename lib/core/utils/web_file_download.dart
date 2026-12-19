// Gene - Dec, 19, 2026: conditional export for web blob file downloads
export 'web_file_download_stub.dart'
    if (dart.library.js_interop) 'web_file_download_web.dart';
