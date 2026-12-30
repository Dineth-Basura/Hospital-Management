import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get canOpenInBrowser => true;

/// The origin the web app was loaded from (e.g. http://localhost:8080).
String get appOrigin => web.window.location.origin;

void openInSameTab(String url) => web.window.location.assign(url);

/// Shows a file in a new browser tab. Returns false when the browser blocked the tab.
bool openFileInNewTab(Uint8List bytes, String contentType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: contentType));
  final url = web.URL.createObjectURL(blob);
  final opened = web.window.open(url, '_blank') != null;
  // The tab keeps the file once it is loaded; the address itself stops working after a minute.
  Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  return opened;
}
