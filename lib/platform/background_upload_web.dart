/// The web app keeps no copy on the device, so there is nothing to upload in
/// the background.
library;

/// False on the web.
bool get backgroundUploadSupported => false;

void markAppRunning() {}

Future<void> startBackgroundUpload() async {}

Future<void> uploadWhenOnline() async {}

Future<void> stopBackgroundUpload() async {}
