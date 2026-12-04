import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/video_stream_proxy_service.dart';
import 'package:hifi/domain/models/vault_item.dart';
import 'package:path/path.dart' as p;

Future<({int statusCode, HttpHeaders headers, Uint8List body})> _sendGet(
  Uri uri, {
  String? rangeHeader,
}) async {
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    final request = await client.getUrl(uri);
    if (rangeHeader != null) {
      request.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }
    final response = await request.close();
    final bytesBuilder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytesBuilder.add(chunk);
    }
    return (
      statusCode: response.statusCode,
      headers: response.headers,
      body: bytesBuilder.takeBytes(),
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('VideoStreamProxyService', () {
    late Directory tempDir;
    late CryptoService cryptoService;
    late VideoStreamProxyService proxyService;
    late Uint8List key;
    late Uint8List plainBytes;
    late String encryptedPath;
    late VaultItem videoItem;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('video_proxy_test_');
      cryptoService = CryptoService();
      proxyService = VideoStreamProxyService(cryptoService: cryptoService);
      key = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      plainBytes = Uint8List.fromList(
        List<int>.generate(80 * 1024, (i) => (i * 31 + 7) & 0xFF),
      );

      final plainPath = p.join(tempDir.path, 'sample.mp4');
      encryptedPath = p.join(tempDir.path, 'sample.enc');
      await File(plainPath).writeAsBytes(plainBytes, flush: true);
      await cryptoService.encryptFile(plainPath, encryptedPath, key);

      videoItem = VaultItem(
        id: 'vid-1',
        folderId: 'sys_video',
        type: VaultItemType.video,
        originalName: 'sample.mp4',
        encryptedFileName: 'sample.enc',
        sizeBytes: plainBytes.length,
        mimeType: 'video/mp4',
        createdAt: 1,
      );
    });

    tearDown(() async {
      await proxyService.stop();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('serves full decrypted content for GET without Range', () async {
      final uri = await proxyService.registerVideo(
        item: videoItem,
        encryptedPath: encryptedPath,
        key: key,
      );

      final res = await _sendGet(uri);

      expect(res.statusCode, equals(HttpStatus.ok));
      expect(res.headers.value(HttpHeaders.acceptRangesHeader), equals('bytes'));
      expect(res.headers.contentType?.mimeType, equals('video/mp4'));
      expect(res.body, equals(plainBytes));
    });

    test('serves 206 Partial Content and exact range bytes', () async {
      final uri = await proxyService.registerVideo(
        item: videoItem,
        encryptedPath: encryptedPath,
        key: key,
      );

      final res = await _sendGet(uri, rangeHeader: 'bytes=100-999');

      expect(res.statusCode, equals(HttpStatus.partialContent));
      expect(
        res.headers.value(HttpHeaders.contentRangeHeader),
        equals('bytes 100-999/${plainBytes.length}'),
      );
      expect(res.body, equals(plainBytes.sublist(100, 1000)));
    });

    test('returns 404 after unregisterVideo is called', () async {
      final uri = await proxyService.registerVideo(
        item: videoItem,
        encryptedPath: encryptedPath,
        key: key,
      );
      final token = uri.pathSegments.last;

      proxyService.unregisterVideo(token);
      final res = await _sendGet(uri);

      expect(res.statusCode, equals(HttpStatus.notFound));
    });

    test('sets no-store cache headers on 200 and 206 responses', () async {
      final uri = await proxyService.registerVideo(
        item: videoItem,
        encryptedPath: encryptedPath,
        key: key,
      );

      final fullRes = await _sendGet(uri);
      expect(fullRes.statusCode, equals(HttpStatus.ok));
      expect(
        fullRes.headers.value(HttpHeaders.cacheControlHeader),
        contains('no-store, no-cache, must-revalidate'),
      );
      expect(
        fullRes.headers.value(HttpHeaders.pragmaHeader),
        equals('no-cache'),
      );

      final rangeRes = await _sendGet(uri, rangeHeader: 'bytes=0-127');
      expect(rangeRes.statusCode, equals(HttpStatus.partialContent));
      expect(
        rangeRes.headers.value(HttpHeaders.cacheControlHeader),
        contains('no-store, no-cache, must-revalidate'),
      );
      expect(
        rangeRes.headers.value(HttpHeaders.pragmaHeader),
        equals('no-cache'),
      );
    });
  });
}
