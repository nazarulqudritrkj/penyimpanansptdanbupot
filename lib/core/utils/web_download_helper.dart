import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

/// Helper unduh file/blob & buka URL di Flutter Web (menggunakan package:web modern).
class WebDownloadHelper {
  WebDownloadHelper._();

  static void downloadBytes({
    required Uint8List bytes,
    required String fileName,
    String mimeType = 'application/octet-stream',
  }) {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  static void downloadFromUrl({
    required String url,
    required String fileName,
  }) {
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName
      ..target = '_blank'
      ..rel = 'noopener noreferrer'
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  }

  static void openInNewTab(String url) {
    web.window.open(url, '_blank');
  }
}
