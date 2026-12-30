/// Opens a page of this server in the same browser tab (used to hand over to PayHere's checkout).
library;

export 'browser_nav_stub.dart' if (dart.library.js_interop) 'browser_nav_web.dart';
