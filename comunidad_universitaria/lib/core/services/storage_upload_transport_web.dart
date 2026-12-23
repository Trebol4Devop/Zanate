import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'storage_upload_transport.dart';

@JS('XMLHttpRequest')
extension type _JSXMLHttpRequest._(JSObject _) implements JSObject {
  external factory _JSXMLHttpRequest();
  external void open(String method, String url, [bool async]);
  external void setRequestHeader(String name, String value);
  external void send([JSAny? body]);
  external int get status;
  external String get responseText;
  external _JSXMLHttpRequestUpload get upload;
  external set onload(JSFunction? handler);
  external set onerror(JSFunction? handler);
  external set onabort(JSFunction? handler);
}

@JS()
extension type _JSXMLHttpRequestUpload._(JSObject _) implements JSObject {
  external set onprogress(JSFunction? handler);
}

@JS()
extension type _JSProgressEvent._(JSObject _) implements JSObject {
  external bool get lengthComputable;
  external num get loaded;
  external num get total;
}

Future<StoragePutResult> uploadPutWithProgressImpl({
  required Uri uri,
  Uint8List? bytes,
  String? filePath,
  required Map<String, String> headers,
  void Function(double progress)? onProgress,
}) {
  if (bytes == null) {
    return Future<StoragePutResult>.error(
      ArgumentError('En Web se requiere bytes para uploadPutWithProgress.'),
    );
  }

  final completer = Completer<StoragePutResult>();
  final xhr = _JSXMLHttpRequest();
  xhr.open('PUT', uri.toString(), true);
  headers.forEach((key, value) {
    xhr.setRequestHeader(key, value);
  });

  onProgress?.call(0.02);

  if (onProgress != null) {
    xhr.upload.onprogress = ((_JSProgressEvent event) {
      if (event.lengthComputable && event.total > 0) {
        final ratio = (event.loaded / event.total).clamp(0.0, 1.0) * 0.96;
        onProgress(ratio);
      }
    }).toJS;
  }

  xhr.onload = ((JSAny? _) {
    if (!completer.isCompleted) {
      onProgress?.call(1.0);
      completer.complete(
        StoragePutResult(
          statusCode: xhr.status,
          body: xhr.responseText,
        ),
      );
    }
  }).toJS;

  xhr.onerror = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('Error de red al subir el archivo.'),
      );
    }
  }).toJS;

  xhr.onabort = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('La subida fue cancelada.'),
      );
    }
  }).toJS;

  xhr.send(bytes.toJS);
  return completer.future;
}

Future<void> deleteTempFileIfExistsImpl(String? path) async {
  // No-op en Web.
}
