import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../domain/models/vault_item.dart';
import 'crypto_service.dart';

/// Ephemeral loopback HTTP server (`127.0.0.1`) that decrypts AES-CTR video
/// byte ranges on demand for native media players.
class VideoStreamProxyService {
  static const int _streamChunkSize = 512 * 1024; // 512KB per decrypt call
  static const int _tokenByteLength = 24;

  final CryptoService _cryptoService;
  final Map<String, _RegisteredVideo> _entries = {};

  HttpServer? _server;
  Future<void>? _startingServer;

  VideoStreamProxyService({CryptoService? cryptoService})
      : _cryptoService = cryptoService ?? CryptoService();

  /// Whether the loopback proxy server is currently listening.
  bool get isRunning => _server != null;

  /// Registers [encryptedPath] for streaming and returns its `127.0.0.1` URI.
  Future<Uri> registerVideo({
    required VaultItem item,
    required String encryptedPath,
    required Uint8List key,
  }) async {
    await _ensureServerRunning();
    final token = _generateToken();
    _entries[token] = _RegisteredVideo(
      item: item,
      encryptedPath: encryptedPath,
      key: Uint8List.fromList(key),
    );
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: _server!.port,
      path: '/video/$token',
    );
  }

  /// Unregisters the video stream associated with [token] and wipes its key copy.
  void unregisterVideo(String token) {
    final removed = _entries.remove(token);
    removed?.wipeKey();
  }

  /// Stops the loopback HTTP server and clears all registered video streams.
  Future<void> stop() async {
    for (final entry in _entries.values) {
      entry.wipeKey();
    }
    _entries.clear();
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }

  Future<void> _ensureServerRunning() async {
    if (_server != null) return;
    if (_startingServer != null) {
      await _startingServer;
      return;
    }
    final completer = Completer<void>();
    _startingServer = completer.future;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(
        _handleRequest,
        onError: (_) {},
        cancelOnError: false,
      );
      _server = server;
      completer.complete();
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      _startingServer = null;
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        await _sendStatus(request.response, HttpStatus.methodNotAllowed);
        return;
      }

      final entry = _resolveEntry(request.uri.pathSegments);
      if (entry == null) {
        await _sendStatus(request.response, HttpStatus.notFound);
        return;
      }

      final totalSize = await _resolvePlaintextSize(entry.encryptedPath);
      if (totalSize == null) {
        await _sendStatus(request.response, HttpStatus.notFound);
        return;
      }

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader == null || rangeHeader.trim().isEmpty) {
        await _serveFullContent(request, entry, totalSize);
      } else {
        await _serveRangeContent(request, entry, totalSize, rangeHeader);
      }
    } on HttpException {
      // Client closed the connection mid-stream (normal during video seeking).
    } on SocketException {
      // Client disconnected mid-stream.
    } catch (_) {
      await _safeSendInternalError(request.response);
    }
  }

  _RegisteredVideo? _resolveEntry(List<String> segments) {
    if (segments.length != 2 || segments[0] != 'video') return null;
    return _entries[segments[1]];
  }

  Future<int?> _resolvePlaintextSize(String encryptedPath) async {
    final file = File(encryptedPath);
    if (!await file.exists()) return null;
    final encryptedLength = await file.length();
    if (encryptedLength <= CryptoService.ctrIvLength) return 0;
    return encryptedLength - CryptoService.ctrIvLength;
  }

  Future<void> _serveFullContent(
    HttpRequest request,
    _RegisteredVideo entry,
    int totalSize,
  ) async {
    final response = request.response;
    response.statusCode = HttpStatus.ok;
    _applyNoCacheHeaders(response);
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.set(HttpHeaders.contentTypeHeader, entry.item.mimeType);
    response.headers.contentLength = totalSize;

    if (request.method == 'HEAD' || totalSize == 0) {
      await response.close();
      return;
    }

    await _streamDecryptedRange(response, entry, 0, totalSize);
    await response.close();
  }

  Future<void> _serveRangeContent(
    HttpRequest request,
    _RegisteredVideo entry,
    int totalSize,
    String rangeHeader,
  ) async {
    final response = request.response;
    final range = _parseByteRange(rangeHeader, totalSize);
    if (range == null) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$totalSize');
      await response.close();
      return;
    }

    final start = range.start;
    final end = range.end;
    final contentLength = end - start + 1;

    response.statusCode = HttpStatus.partialContent;
    _applyNoCacheHeaders(response);
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.set(HttpHeaders.contentTypeHeader, entry.item.mimeType);
    response.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/$totalSize',
    );
    response.headers.contentLength = contentLength;

    if (request.method == 'HEAD') {
      await response.close();
      return;
    }

    await _streamDecryptedRange(response, entry, start, end + 1);
    await response.close();
  }

  Future<void> _streamDecryptedRange(
    HttpResponse response,
    _RegisteredVideo entry,
    int start,
    int exclusiveEnd,
  ) async {
    var offset = start;
    while (offset < exclusiveEnd) {
      final chunkEnd = min(offset + _streamChunkSize, exclusiveEnd);
      final plainChunk = await _cryptoService.decryptFileRange(
        entry.encryptedPath,
        offset,
        chunkEnd,
        entry.key,
      );
      response.add(plainChunk);
      await response.flush();
      offset = chunkEnd;
    }
  }

  _ByteRange? _parseByteRange(String header, int totalSize) {
    if (totalSize <= 0) return null;
    final normalized = header.trim().toLowerCase();
    if (!normalized.startsWith('bytes=')) return null;

    final spec = normalized.substring(6).split(',').first.trim();
    final dashIndex = spec.indexOf('-');
    if (dashIndex < 0) return null;

    final startPart = spec.substring(0, dashIndex).trim();
    final endPart = spec.substring(dashIndex + 1).trim();

    if (startPart.isEmpty) {
      final suffixLength = int.tryParse(endPart);
      if (suffixLength == null || suffixLength <= 0) return null;
      final start = max(0, totalSize - suffixLength);
      return _ByteRange(start, totalSize - 1);
    }

    final start = int.tryParse(startPart);
    if (start == null || start < 0 || start >= totalSize) return null;

    final parsedEnd = endPart.isEmpty ? totalSize - 1 : int.tryParse(endPart);
    if (parsedEnd == null || parsedEnd < start) return null;

    return _ByteRange(start, min(parsedEnd, totalSize - 1));
  }

  String _generateToken() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < _tokenByteLength; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  void _applyNoCacheHeaders(HttpResponse response) {
    response.headers.set(
      HttpHeaders.cacheControlHeader,
      'no-store, no-cache, must-revalidate',
    );
    response.headers.set(HttpHeaders.pragmaHeader, 'no-cache');
  }

  Future<void> _sendStatus(HttpResponse response, int statusCode) async {
    response.statusCode = statusCode;
    await response.close();
  }

  Future<void> _safeSendInternalError(HttpResponse response) async {
    try {
      response.statusCode = HttpStatus.internalServerError;
      await response.close();
    } catch (_) {}
  }
}

class _RegisteredVideo {
  final VaultItem item;
  final String encryptedPath;
  final Uint8List key;

  _RegisteredVideo({
    required this.item,
    required this.encryptedPath,
    required this.key,
  });

  void wipeKey() {
    key.fillRange(0, key.length, 0);
  }
}

class _ByteRange {
  final int start;
  final int end;

  const _ByteRange(this.start, this.end);
}
