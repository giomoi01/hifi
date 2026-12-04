import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/repositories/intruder_repository.dart';
import 'package:hifi/data/repositories/settings_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/data/services/intruder_camera_service.dart';
import 'package:hifi/data/services/storage_service.dart';
import 'package:hifi/domain/models/app_settings.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_view_model.dart';
import 'package:path/path.dart' as p;

class _InMemorySecureStoragePort implements SecureStoragePort {
  final Map<String, String> _store = {};

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }
}

class _FakeIntruderCameraPort implements IntruderCameraPort {
  _FakeIntruderCameraPort({this.photoBytes});

  Uint8List? photoBytes;
  int captureCalls = 0;

  @override
  Future<Uint8List?> captureFrontPhoto() async {
    captureCalls++;
    return photoBytes;
  }
}

class _RepoHarness {
  _RepoHarness(this.tempDir, this.repository);

  final Directory tempDir;
  final IntruderRepository repository;

  static Future<_RepoHarness> create() async {
    final dir = await Directory.systemTemp.createTemp('hifi_intruder_test_');
    final repo = IntruderRepository(
      cryptoService: CryptoService(),
      storageService: StorageService(vaultPathOverride: dir.path),
      secureStorage: _InMemorySecureStoragePort(),
    );
    return _RepoHarness(dir, repo);
  }

  Future<void> dispose() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  }

  File encryptedFile(String fileName) =>
      File(p.join(tempDir.path, 'intruders', fileName));
}

class _CalcHarness {
  _CalcHarness({
    required this.tempDir,
    required this.settingsRepo,
    required this.intruderRepo,
    required this.camera,
    required this.vm,
  });

  final Directory tempDir;
  final SettingsRepository settingsRepo;
  final IntruderRepository intruderRepo;
  final _FakeIntruderCameraPort camera;
  final CalculatorViewModel vm;

  static Future<_CalcHarness> create() async {
    final dir = await Directory.systemTemp.createTemp('hifi_calc_intruder_');
    final storage = _InMemorySecureStoragePort();
    final crypto = CryptoService();
    final auth = AuthRepository(secureStorage: storage, cryptoService: crypto);
    await auth.setupPin('123456');

    final settingsRepo = SettingsRepository(secureStorage: storage);
    final intruderRepo = IntruderRepository(
      cryptoService: crypto,
      storageService: StorageService(vaultPathOverride: dir.path),
      secureStorage: storage,
    );
    final camera = _FakeIntruderCameraPort(
      photoBytes: Uint8List.fromList([9, 8, 7, 6]),
    );
    final vm = CalculatorViewModel(
      authRepository: auth,
      databaseService: null,
      storageService: null,
      settingsRepository: settingsRepo,
      intruderCamera: camera,
      intruderRepository: intruderRepo,
    );
    return _CalcHarness(
      tempDir: dir,
      settingsRepo: settingsRepo,
      intruderRepo: intruderRepo,
      camera: camera,
      vm: vm,
    );
  }

  Future<void> dispose() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  }
}

Future<bool> _enterPinAndSubmit(CalculatorViewModel vm, String pin) async {
  var unlocked = false;
  for (var i = 0; i < pin.length; i++) {
    unlocked = await vm.pressKey(pin[i]);
  }
  unlocked = await vm.pressKey('=');
  if (!unlocked) await vm.pressKey('AC');
  return unlocked;
}

void main() {
  _recordAndDecryptTests();
  _deleteAndClearTests();
  _calculatorDisabledAndThresholdTests();
  _calculatorResetCounterTests();
}

void _recordAndDecryptTests() {
  group('IntruderRepository record & decrypt', () {
    late _RepoHarness h;

    setUp(() async => h = await _RepoHarness.create());
    tearDown(() async => h.dispose());

    test('recordIntruder encrypts image with AES-256 and saves metadata',
        () async {
      final raw = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      final log = await h.repository.recordIntruder(
        imageBytes: raw,
        attemptedPin: '9999',
      );
      final file = h.encryptedFile(log.encryptedFileName);
      expect(log.attemptedPin, '9999');
      expect(await file.exists(), isTrue);
      final enc = await file.readAsBytes();
      expect(enc, isNot(equals(raw)));
      expect(
        enc.length,
        greaterThanOrEqualTo(
          CryptoService.gcmNonceLength + CryptoService.gcmMacLength + raw.length,
        ),
      );
    });

    test('getLogs returns logs sorted newest-first', () async {
      final first = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        attemptedPin: '1111',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final second = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([4, 5, 6]),
        attemptedPin: '2222',
      );
      final logs = await h.repository.getLogs();
      expect(logs.map((e) => e.id).toList(), [second.id, first.id]);
    });

    test('decryptLogImage returns bytes matching original image', () async {
      final raw = Uint8List.fromList(List<int>.generate(64, (i) => i * 3));
      final log = await h.repository.recordIntruder(
        imageBytes: raw,
        attemptedPin: '4321',
      );
      expect(await h.repository.decryptLogImage(log), equals(raw));
    });
  });
}

void _deleteAndClearTests() {
  group('IntruderRepository delete & clear', () {
    late _RepoHarness h;

    setUp(() async => h = await _RepoHarness.create());
    tearDown(() async => h.dispose());

    test('deleteLog removes log entry and encrypted file', () async {
      final first = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        attemptedPin: '1111',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final second = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([4, 5, 6]),
        attemptedPin: '2222',
      );

      await h.repository.deleteLog(first.id);

      final remaining = await h.repository.getLogs();
      expect(remaining.map((e) => e.id).toList(), [second.id]);
      expect(await h.encryptedFile(first.encryptedFileName).exists(), isFalse);
      expect(await h.encryptedFile(second.encryptedFileName).exists(), isTrue);
    });

    test('clearAll deletes all logs and all encrypted files', () async {
      final first = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        attemptedPin: '1111',
      );
      final second = await h.repository.recordIntruder(
        imageBytes: Uint8List.fromList([4, 5, 6]),
        attemptedPin: '2222',
      );

      await h.repository.clearAll();

      expect(await h.repository.getLogs(), isEmpty);
      expect(await h.encryptedFile(first.encryptedFileName).exists(), isFalse);
      expect(await h.encryptedFile(second.encryptedFileName).exists(), isFalse);
    });
  });
}

void _calculatorDisabledAndThresholdTests() {
  group('CalculatorViewModel intruder capture threshold', () {
    late _CalcHarness h;

    setUp(() async => h = await _CalcHarness.create());
    tearDown(() async => h.dispose());

    test('does not capture photo on 3+ wrong PINs when disabled', () async {
      await h.settingsRepo.saveSettings(
        const AppSettings(intruderSelfieEnabled: false),
      );
      for (var i = 0; i < 4; i++) {
        expect(await _enterPinAndSubmit(h.vm, '9999'), isFalse);
      }
      expect(h.camera.captureCalls, 0);
      expect(await h.intruderRepo.getLogs(), isEmpty);
    });

    test('captures photo and records log on 3rd wrong PIN when enabled',
        () async {
      await h.settingsRepo.saveSettings(
        const AppSettings(intruderSelfieEnabled: true),
      );
      expect(await _enterPinAndSubmit(h.vm, '1111'), isFalse);
      expect(await _enterPinAndSubmit(h.vm, '2222'), isFalse);
      expect(h.camera.captureCalls, 0);

      expect(await _enterPinAndSubmit(h.vm, '3333'), isFalse);
      expect(h.camera.captureCalls, 1);
      final logs = await h.intruderRepo.getLogs();
      expect(logs, hasLength(1));
      expect(logs.first.attemptedPin, '3333');
    });
  });
}

void _calculatorResetCounterTests() {
  group('CalculatorViewModel failed attempt counter reset', () {
    late _CalcHarness h;

    setUp(() async => h = await _CalcHarness.create());
    tearDown(() async => h.dispose());

    test('resets failed attempts counter when correct PIN is entered',
        () async {
      await h.settingsRepo.saveSettings(
        const AppSettings(intruderSelfieEnabled: true),
      );
      expect(await _enterPinAndSubmit(h.vm, '1111'), isFalse);
      expect(await _enterPinAndSubmit(h.vm, '2222'), isFalse);
      expect(h.camera.captureCalls, 0);

      expect(await _enterPinAndSubmit(h.vm, '123456'), isTrue);

      expect(await _enterPinAndSubmit(h.vm, '4444'), isFalse);
      expect(await _enterPinAndSubmit(h.vm, '5555'), isFalse);
      expect(h.camera.captureCalls, 0);

      expect(await _enterPinAndSubmit(h.vm, '6666'), isFalse);
      expect(h.camera.captureCalls, 1);
    });
  });
}
