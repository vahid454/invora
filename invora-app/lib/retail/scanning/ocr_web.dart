import 'dart:js_interop';
import 'dart:typed_data';

@JS('invoraReadLabel')
external JSPromise<JSString> _read(JSUint8Array bytes);
Future<String> readLabelText(String path, List<int> bytes) async =>
    (await _read(Uint8List.fromList(bytes).toJS).toDart).toDart;
