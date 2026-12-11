import 'dart:js_interop';

@JS('invoraConnectWorkbook')
external JSPromise<JSString> _connect(JSString options);
Future<String> connectGoogleWorkbook(String options) async =>
    (await _connect(options.toJS).toDart).toDart;
