import 'dart:typed_data';

/// Outside the browser there is no page to hand over to; online payment is made in the web app.
bool get canOpenInBrowser => false;

/// The origin the web app was loaded from.
String get appOrigin => '';

void openInSameTab(String url) {}

bool openFileInNewTab(Uint8List bytes, String contentType) => false;
