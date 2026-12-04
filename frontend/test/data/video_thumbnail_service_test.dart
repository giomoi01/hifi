import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/services/video_thumbnail_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _methodChannelVideoThumbnailServiceTests();
  _androidNetworkSecurityConfigTests();
}

void _methodChannelVideoThumbnailServiceTests() {
  group('MethodChannelVideoThumbnailService', () {
    const channel = MethodChannel('com.vn.hifi/media');
    const service = MethodChannelVideoThumbnailService();

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    _testExtractThumbnailSuccess(channel, service);
    _testExtractThumbnailErrorsAndEmptyPath(channel, service);
  });
}

void _testExtractThumbnailSuccess(
  MethodChannel channel,
  MethodChannelVideoThumbnailService service,
) {
  test('invokes extractVideoThumbnail with expected args and returns bytes',
      () async {
    MethodCall? capturedCall;
    final expectedBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      capturedCall = call;
      return expectedBytes;
    });

    final result = await service.extractThumbnail(
      '/tmp/sample.mp4',
      maxSize: 320,
      quality: 80,
    );

    expect(result, equals(expectedBytes));
    expect(capturedCall?.method, 'extractVideoThumbnail');
    expect(capturedCall?.arguments, <String, dynamic>{
      'path': '/tmp/sample.mp4',
      'maxSize': 320,
      'quality': 80,
    });
  });
}

void _testExtractThumbnailErrorsAndEmptyPath(
  MethodChannel channel,
  MethodChannelVideoThumbnailService service,
) {
  test('returns null on PlatformException', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'EXTRACT_FAILED', message: 'Corrupt');
    });

    final result = await service.extractThumbnail('/tmp/corrupt.mp4');
    expect(result, isNull);
  });

  test('returns null on MissingPluginException', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);

    final result = await service.extractThumbnail('/tmp/no_plugin.mp4');
    expect(result, isNull);
  });

  test('returns null for empty video path without invoking channel', () async {
    var invoked = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      invoked = true;
      return Uint8List.fromList([1, 2, 3]);
    });

    final result = await service.extractThumbnail('');
    expect(result, isNull);
    expect(invoked, isFalse);
  });
}

void _androidNetworkSecurityConfigTests() {
  group('Android loopback network security config', () {
    test('network_security_config.xml blocks cleartext except loopback hosts',
        () {
      final configFile = File(
        'android/app/src/main/res/xml/network_security_config.xml',
      );
      expect(configFile.existsSync(), isTrue);

      final xml = configFile.readAsStringSync();
      expect(xml, contains('<base-config cleartextTrafficPermitted="false"'));
      expect(xml, contains('<domain-config cleartextTrafficPermitted="true">'));
      expect(
        xml,
        contains('<domain includeSubdomains="false">127.0.0.1</domain>'),
      );
      expect(
        xml,
        contains('<domain includeSubdomains="false">localhost</domain>'),
      );
    });

    test('AndroidManifest.xml links networkSecurityConfig and enables INTERNET',
        () {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(manifestFile.existsSync(), isTrue);

      final xml = manifestFile.readAsStringSync();
      expect(
        xml,
        contains(
          'android:networkSecurityConfig="@xml/network_security_config"',
        ),
      );
      expect(
        xml,
        contains('<uses-permission android:name="android.permission.INTERNET" />'),
      );
    });
  });
}
