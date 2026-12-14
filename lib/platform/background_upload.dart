/// Owner's answer of 14 Dec 2026 (NOTES.md, "Owner's answers" 8): on
/// Android, changes made offline upload even when Simplek is closed. The web
/// app has nothing to upload; iPhone keeps uploading while the app is open.
library;

export 'background_upload_io.dart'
    if (dart.library.js_interop) 'background_upload_web.dart';
