import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service handling PBKDF2 key derivation and AES-256 encryption/decryption.
///
/// Uses [AesGcm.with256bits] for in-memory payloads and [AesCtr.with256bits]
/// with 64KB chunks for large files and random-access range decryption.
class CryptoService {
  static const int gcmNonceLength = 12;
  static const int gcmMacLength = 16;
  static const int ctrIvLength = 16;
  static const int fileChunkSize = 64 * 1024; // 64KB (4096 AES blocks)
  static const int pbkdf2Iterations = 100000;
  static const int keyLengthBytes = 32;
  static const MethodChannel _cryptoChannel = MethodChannel('com.vn.hifi/crypto');

  final MethodChannel _channel;

  const CryptoService({MethodChannel? cryptoChannel})
      : _channel = cryptoChannel ?? _cryptoChannel;

  /// Generates cryptographically secure random salt bytes.
  Uint8List generateSalt([int length = 16]) {
    final random = Random.secure();
    final salt = Uint8List(length);
    for (var i = 0; i < length; i++) {
      salt[i] = random.nextInt(256);
    }
    return salt;
  }

  /// Derives a 256-bit key from [secret] and [salt] using PBKDF2-HMAC-SHA256.
  ///
  /// Uses the native platform crypto channel for hardware-accelerated speed
  /// and falls back to a background Dart isolate when unavailable.
  Future<Uint8List> deriveKey(String secret, Uint8List salt) async {
    final saltCopy = Uint8List.fromList(salt);
    final nativeKey = await _deriveKeyNative(secret, saltCopy);
    if (nativeKey != null) return nativeKey;
    return Isolate.run(() => _deriveKeySync(secret, saltCopy));
  }

  Future<Uint8List?> _deriveKeyNative(String secret, Uint8List salt) async {
    try {
      final derived = await _channel.invokeMethod<Uint8List>(
        'derivePbkdf2',
        <String, Object>{
          'password': secret,
          'salt': salt,
          'iterations': pbkdf2Iterations,
          'keyLength': keyLengthBytes,
        },
      );
      if (derived != null && derived.length == keyLengthBytes) {
        return derived;
      }
    } on MissingPluginException {
      // Fallback to pure-Dart isolate when native plugin is unavailable.
    } on PlatformException {
      // Fallback to pure-Dart isolate if native key derivation fails.
    } on FlutterError {
      // Fallback when Flutter ServicesBinding is not initialized (e.g., unit tests).
    }
    return null;
  }

  /// Encrypts [plainBytes] using AES-256-GCM on a background isolate.
  ///
  /// Output format: `[12-byte nonce | cipherText | 16-byte mac]`.
  Future<Uint8List> encryptBytes(Uint8List plainBytes, Uint8List key) {
    _validateKeyLength(key);
    final plainCopy = Uint8List.fromList(plainBytes);
    final keyCopy = Uint8List.fromList(key);
    return Isolate.run(() => _encryptBytesGcm(plainCopy, keyCopy));
  }

  /// Decrypts [encryptedBytes] produced by [encryptBytes] on an isolate.
  Future<Uint8List> decryptBytes(Uint8List encryptedBytes, Uint8List key) {
    _validateKeyLength(key);
    if (encryptedBytes.length < gcmNonceLength + gcmMacLength) {
      throw ArgumentError('Encrypted payload is too short.');
    }
    final dataCopy = Uint8List.fromList(encryptedBytes);
    final keyCopy = Uint8List.fromList(key);
    return Isolate.run(() => _decryptBytesGcm(dataCopy, keyCopy));
  }

  /// Encrypts [sourcePath] to [destPath] using chunked AES-256-CTR.
  ///
  /// Output format: `[16-byte IV | ciphertext]`.
  Future<void> encryptFile(
    String sourcePath,
    String destPath,
    Uint8List key,
  ) {
    _validateKeyLength(key);
    final keyCopy = Uint8List.fromList(key);
    return Isolate.run(() => _encryptFileCtr(sourcePath, destPath, keyCopy));
  }

  /// Decrypts [sourcePath] to [destPath] using chunked AES-256-CTR.
  Future<void> decryptFile(
    String sourcePath,
    String destPath,
    Uint8List key,
  ) {
    _validateKeyLength(key);
    final keyCopy = Uint8List.fromList(key);
    return Isolate.run(() => _decryptFileCtr(sourcePath, destPath, keyCopy));
  }

  /// Decrypts a plaintext byte range `[start, end)` from an encrypted file.
  Future<Uint8List> decryptFileRange(
    String sourcePath,
    int start,
    int end,
    Uint8List key,
  ) {
    _validateKeyLength(key);
    if (start < 0 || end < start) {
      throw ArgumentError('Invalid byte range [$start, $end).');
    }
    if (start == end) return Future.value(Uint8List(0));
    final keyCopy = Uint8List.fromList(key);
    return Isolate.run(
      () => _decryptFileRangeCtr(sourcePath, start, end, keyCopy),
    );
  }

  void _validateKeyLength(Uint8List key) {
    if (key.length != keyLengthBytes) {
      throw ArgumentError('Expected 32-byte AES-256 key, got ${key.length}.');
    }
  }
}

Future<Uint8List> _deriveKeySync(String secret, Uint8List salt) async {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: CryptoService.pbkdf2Iterations,
    bits: CryptoService.keyLengthBytes * 8,
  );
  final secretKey = await pbkdf2.deriveKeyFromPassword(
    password: secret,
    nonce: salt,
  );
  final bytes = await secretKey.extractBytes();
  return Uint8List.fromList(bytes);
}

Future<Uint8List> _encryptBytesGcm(Uint8List plainBytes, Uint8List key) async {
  final algorithm = AesGcm.with256bits();
  final nonce = algorithm.newNonce();
  final secretBox = await algorithm.encrypt(
    plainBytes,
    secretKey: SecretKey(key),
    nonce: nonce,
  );
  final result = Uint8List(
    nonce.length + secretBox.cipherText.length + secretBox.mac.bytes.length,
  );
  result.setAll(0, nonce);
  result.setAll(nonce.length, secretBox.cipherText);
  result.setAll(
    nonce.length + secretBox.cipherText.length,
    secretBox.mac.bytes,
  );
  return result;
}

Future<Uint8List> _decryptBytesGcm(
  Uint8List encryptedBytes,
  Uint8List key,
) async {
  final algorithm = AesGcm.with256bits();
  const nonceLen = CryptoService.gcmNonceLength;
  const macLen = CryptoService.gcmMacLength;
  final cipherEnd = encryptedBytes.length - macLen;

  final secretBox = SecretBox(
    Uint8List.sublistView(encryptedBytes, nonceLen, cipherEnd),
    nonce: Uint8List.sublistView(encryptedBytes, 0, nonceLen),
    mac: Mac(Uint8List.sublistView(encryptedBytes, cipherEnd)),
  );
  final plain = await algorithm.decrypt(secretBox, secretKey: SecretKey(key));
  return Uint8List.fromList(plain);
}

Future<void> _encryptFileCtr(
  String sourcePath,
  String destPath,
  Uint8List key,
) async {
  final cipher = AesCtr.with256bits(macAlgorithm: MacAlgorithm.empty);
  final iv = Uint8List.fromList(cipher.newNonce());
  final secretKey = SecretKey(key);
  final tmpPath = '$destPath.tmp';
  final sourceFile = File(sourcePath);
  final sourceLength = await sourceFile.length();
  final source = await sourceFile.open(mode: FileMode.read);
  final dest = await File(tmpPath).open(mode: FileMode.write);
  var completed = false;
  try {
    await dest.writeFrom(iv);
    await _processFileChunks(
      source: source,
      dest: dest,
      iv: iv,
      secretKey: secretKey,
      cipher: cipher,
      encrypt: true,
    );
    await dest.flush();
    completed = true;
  } finally {
    await source.close();
    await dest.close();
    if (!completed) {
      final tmpFile = File(tmpPath);
      if (await tmpFile.exists()) await tmpFile.delete();
    }
  }

  final tmpFile = File(tmpPath);
  final encryptedLength = await tmpFile.length();
  if (encryptedLength != CryptoService.ctrIvLength + sourceLength) {
    if (await tmpFile.exists()) await tmpFile.delete();
    throw FileSystemException(
      'Encrypted file size mismatch ($encryptedLength != ${CryptoService.ctrIvLength + sourceLength}).',
      destPath,
    );
  }
  await tmpFile.rename(destPath);
}

Future<void> _decryptFileCtr(
  String sourcePath,
  String destPath,
  Uint8List key,
) async {
  final cipher = AesCtr.with256bits(macAlgorithm: MacAlgorithm.empty);
  final secretKey = SecretKey(key);
  final source = await File(sourcePath).open(mode: FileMode.read);
  final dest = await File(destPath).open(mode: FileMode.write);
  try {
    final iv = await source.read(CryptoService.ctrIvLength);
    if (iv.length < CryptoService.ctrIvLength) {
      throw const FormatException('Encrypted file missing 16-byte IV.');
    }
    await _processFileChunks(
      source: source,
      dest: dest,
      iv: iv,
      secretKey: secretKey,
      cipher: cipher,
      encrypt: false,
    );
    await dest.flush();
  } finally {
    await source.close();
    await dest.close();
  }
}

Future<void> _processFileChunks({
  required RandomAccessFile source,
  required RandomAccessFile dest,
  required Uint8List iv,
  required SecretKey secretKey,
  required AesCtr cipher,
  required bool encrypt,
}) async {
  var blockIndex = 0;
  while (true) {
    final chunk = await source.read(CryptoService.fileChunkSize);
    if (chunk.isEmpty) break;
    final chunkNonce = _incrementIv(iv, blockIndex);
    final outBytes = encrypt
        ? (await cipher.encrypt(chunk, secretKey: secretKey, nonce: chunkNonce))
            .cipherText
        : await cipher.decrypt(
            SecretBox(chunk, nonce: chunkNonce, mac: Mac.empty),
            secretKey: secretKey,
          );
    await dest.writeFrom(outBytes);
    blockIndex += chunk.length ~/ 16;
  }
}

Future<Uint8List> _decryptFileRangeCtr(
  String sourcePath,
  int start,
  int end,
  Uint8List key,
) async {
  final cipher = AesCtr.with256bits(macAlgorithm: MacAlgorithm.empty);
  final file = await File(sourcePath).open(mode: FileMode.read);
  try {
    final iv = await file.read(CryptoService.ctrIvLength);
    if (iv.length < CryptoService.ctrIvLength) {
      throw const FormatException('Encrypted file missing 16-byte IV.');
    }
    final blockIndex = start ~/ 16;
    final offsetInBlock = start % 16;
    final alignedStart = blockIndex * 16;
    await file.setPosition(CryptoService.ctrIvLength + alignedStart);
    final cipherBytes = await file.read(end - alignedStart);
    if (cipherBytes.isEmpty) return Uint8List(0);
    final decrypted = await cipher.decrypt(
      SecretBox(cipherBytes, nonce: _incrementIv(iv, blockIndex), mac: Mac.empty),
      secretKey: SecretKey(key),
    );
    return Uint8List.fromList(decrypted.sublist(offsetInBlock));
  } finally {
    await file.close();
  }
}

Uint8List _incrementIv(Uint8List iv, int blockIndex) {
  final out = Uint8List.fromList(iv);
  var carry = blockIndex;
  for (var i = out.length - 1; i >= 0 && carry > 0; i--) {
    final sum = out[i] + (carry & 0xFF);
    out[i] = sum & 0xFF;
    carry = (carry >> 8) + (sum >> 8);
  }
  return out;
}
