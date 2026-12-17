import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late CryptoService crypto;
  late Directory tempDir;

  setUp(() async {
    crypto = CryptoService();
    tempDir = await Directory.systemTemp.createTemp('hifi_crypto_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  _keyAndSaltTests(() => crypto);
  _nativePbkdf2ChannelTests(() => crypto);
  _bytesEncryptionTests(() => crypto);
  _fileEncryptionTests(() => crypto, () => tempDir);
}

void _keyAndSaltTests(CryptoService Function() getCrypto) {
  group('Salt and PBKDF2 key derivation', () {
    test('generateSalt creates random bytes of requested length', () {
      final crypto = getCrypto();
      final s1 = crypto.generateSalt();
      final s2 = crypto.generateSalt();
      final s32 = crypto.generateSalt(32);

      expect(s1.length, 16);
      expect(s32.length, 32);
      expect(s1, isNot(equals(s2)));
    });

    test('deriveKey is deterministic for same secret and salt', () async {
      final crypto = getCrypto();
      final salt = Uint8List.fromList(List.generate(16, (i) => i + 1));

      final k1 = await crypto.deriveKey('123456', salt);
      final k2 = await crypto.deriveKey('123456', salt);
      final kDiff = await crypto.deriveKey('654321', salt);

      expect(k1.length, 32);
      expect(k1, equals(k2));
      expect(k1, isNot(equals(kDiff)));
    });
  });
}

void _nativePbkdf2ChannelTests(CryptoService Function() getCrypto) {
  const channel = MethodChannel('com.vn.hifi/crypto');

  group('Native PBKDF2 MethodChannel and fallback', () {
    setUp(() => TestWidgetsFlutterBinding.ensureInitialized());

    tearDown(() => _setMockCryptoHandler(channel, null));

    _nativePbkdf2SuccessTest(getCrypto, channel);
    _nativePbkdf2FallbackTests(getCrypto, channel);
  });
}

void _nativePbkdf2SuccessTest(
  CryptoService Function() getCrypto,
  MethodChannel channel,
) {
  test('deriveKey invokes native derivePbkdf2 with expected arguments',
      () async {
    final salt = Uint8List.fromList(List.generate(16, (i) => i + 1));
    final nativeKey = Uint8List.fromList(List.generate(32, (i) => 255 - i));
    MethodCall? capturedCall;
    _setMockCryptoHandler(channel, (call) async {
      capturedCall = call;
      return nativeKey;
    });

    final result = await getCrypto().deriveKey('secret-pass', salt);

    expect(result, equals(nativeKey));
    expect(result.length, 32);
    expect(capturedCall?.method, 'derivePbkdf2');
    final args = capturedCall?.arguments as Map<Object?, Object?>;
    expect(args['password'], 'secret-pass');
    expect(args['salt'], salt);
    expect(args['iterations'], 100000);
    expect(args['keyLength'], 32);
  });
}

void _nativePbkdf2FallbackTests(
  CryptoService Function() getCrypto,
  MethodChannel channel,
) {
  test('deriveKey falls back to pure-Dart PBKDF2 on MissingPluginException',
      () async {
    final salt = Uint8List.fromList(List.generate(16, (i) => i + 10));
    _setMockCryptoHandler(
      channel,
      (_) async => throw MissingPluginException(),
    );

    final result = await getCrypto().deriveKey('fallback-secret', salt);
    final expected = await _expectedPureDartPbkdf2('fallback-secret', salt);

    expect(result.length, 32);
    expect(result, equals(expected));
  });

  test('deriveKey falls back to pure-Dart PBKDF2 on PlatformException',
      () async {
    final salt = Uint8List.fromList(List.generate(16, (i) => i + 20));
    _setMockCryptoHandler(
      channel,
      (_) async => throw PlatformException(code: 'NATIVE_ERROR'),
    );

    final result = await getCrypto().deriveKey('platform-secret', salt);
    final expected = await _expectedPureDartPbkdf2('platform-secret', salt);

    expect(result.length, 32);
    expect(result, equals(expected));
  });
}

void _setMockCryptoHandler(
  MethodChannel channel,
  Future<Object?>? Function(MethodCall call)? handler,
) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, handler);
}

Future<Uint8List> _expectedPureDartPbkdf2(String secret, Uint8List salt) async {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: CryptoService.pbkdf2Iterations,
    bits: CryptoService.keyLengthBytes * 8,
  );
  final secretKey = await pbkdf2.deriveKeyFromPassword(
    password: secret,
    nonce: salt,
  );
  return Uint8List.fromList(await secretKey.extractBytes());
}

void _bytesEncryptionTests(CryptoService Function() getCrypto) {
  group('AES-256-GCM bytes encryption', () {
    test('encryptBytes and decryptBytes round-trip matches original', () async {
      final crypto = getCrypto();
      final key = crypto.generateSalt(32);
      final plain = Uint8List.fromList(List.generate(256, (i) => i));

      final encrypted = await crypto.encryptBytes(plain, key);
      final decrypted = await crypto.decryptBytes(encrypted, key);

      expect(encrypted, isNot(equals(plain)));
      expect(decrypted, equals(plain));
    });

    test('decryptBytes throws with wrong key or short payload', () async {
      final crypto = getCrypto();
      final key = crypto.generateSalt(32);
      final wrongKey = crypto.generateSalt(32);
      final plain = Uint8List.fromList([1, 2, 3, 4, 5]);

      final encrypted = await crypto.encryptBytes(plain, key);

      await expectLater(
        crypto.decryptBytes(encrypted, wrongKey),
        throwsA(anything),
      );
      await expectLater(
        () => crypto.decryptBytes(Uint8List(10), key),
        throwsArgumentError,
      );
    });
  });
}

void _fileEncryptionTests(
  CryptoService Function() getCrypto,
  Directory Function() getTempDir,
) {
  group('AES-256-CTR file encryption and range decryption', () {
    test('encryptFile and decryptFile round-trip multi-chunk file', () async {
      final crypto = getCrypto();
      final dir = getTempDir();
      final key = crypto.generateSalt(32);
      final sourceBytes = Uint8List.fromList(
        List.generate(150 * 1024 + 17, (i) => i % 251),
      );

      final srcPath = p.join(dir.path, 'plain.bin');
      final encPath = p.join(dir.path, 'encrypted.enc');
      final decPath = p.join(dir.path, 'decrypted.bin');
      await File(srcPath).writeAsBytes(sourceBytes);

      await crypto.encryptFile(srcPath, encPath, key);
      await crypto.decryptFile(encPath, decPath, key);

      final restored = await File(decPath).readAsBytes();
      expect(restored, equals(sourceBytes));
    });

    test('decryptFileRange returns exact slice across blocks and chunks',
        () async {
      final crypto = getCrypto();
      final dir = getTempDir();
      final key = crypto.generateSalt(32);
      final sourceBytes = Uint8List.fromList(
        List.generate(70 * 1024, (i) => (i * 7) % 256),
      );

      final srcPath = p.join(dir.path, 'range_src.bin');
      final encPath = p.join(dir.path, 'range_enc.enc');
      await File(srcPath).writeAsBytes(sourceBytes);
      await crypto.encryptFile(srcPath, encPath, key);

      final unaligned = await crypto.decryptFileRange(encPath, 17, 63, key);
      final crossChunk = await crypto.decryptFileRange(
        encPath,
        65530,
        65560,
        key,
      );
      final empty = await crypto.decryptFileRange(encPath, 10, 10, key);

      expect(unaligned, equals(sourceBytes.sublist(17, 63)));
      expect(crossChunk, equals(sourceBytes.sublist(65530, 65560)));
      expect(empty, isEmpty);
      await expectLater(
        () => crypto.decryptFileRange(encPath, 20, 10, key),
        throwsArgumentError,
      );
    });
  });
}
