import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_view_model.dart';
import 'package:hifi/ui/features/pin_config/view_models/pin_config_view_model.dart';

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

void _enterDigits(PinConfigViewModel vm, String digits) {
  for (var i = 0; i < digits.length; i++) {
    vm.appendDigit(digits[i]);
  }
}

Future<bool> _pressKeys(CalculatorViewModel vm, List<String> keys) async {
  var unlocked = false;
  for (final key in keys) {
    unlocked = await vm.pressKey(key);
  }
  return unlocked;
}

void main() {
  _calculatorViewModelTests();
  _pinConfigViewModelTests();
}

void _calculatorViewModelTests() {
  group('CalculatorViewModel', () {
    late AuthRepository auth;
    late CalculatorViewModel vm;

    setUp(() async {
      auth = AuthRepository(
        secureStorage: _InMemorySecureStoragePort(),
        cryptoService: CryptoService(),
      );
      await auth.setupPin('123456');
      vm = CalculatorViewModel(authRepository: auth);
    });

    test('normal calculation returns false and displays result', () async {
      final unlocked = await _pressKeys(vm, ['1', '2', '+', '8', '=']);

      expect(unlocked, isFalse);
      expect(vm.display, '20');
    });

    test('wrong PIN followed by = returns false', () async {
      final unlocked = await _pressKeys(vm, ['6', '5', '4', '3', '2', '1', '=']);

      expect(unlocked, isFalse);
      expect(vm.display, '654321');
    });

    test('correct PIN followed by = returns true and resets display to 0',
        () async {
      final unlocked = await _pressKeys(vm, ['1', '2', '3', '4', '5', '6', '=']);

      expect(unlocked, isTrue);
      expect(vm.display, '0');
      expect(vm.expression, isEmpty);
    });

    test('leading-zero PIN followed by = returns true and resets display to 0',
        () async {
      await auth.setupPin('0123');
      final unlocked = await _pressKeys(vm, ['0', '1', '2', '3', '=']);

      expect(unlocked, isTrue);
      expect(vm.display, '0');
      expect(vm.expression, isEmpty);
    });
  });
}

void _pinConfigViewModelTests() {
  group('PinConfigViewModel', () {
    late AuthRepository auth;

    setUp(() {
      auth = AuthRepository(
        secureStorage: _InMemorySecureStoragePort(),
        cryptoService: CryptoService(),
      );
    });

    test('initial mode sets PIN and generates formatted recovery key', () async {
      final vm = PinConfigViewModel(
        authRepository: auth,
        mode: PinConfigMode.initial,
      );

      _enterDigits(vm, '123456');
      expect(await vm.submit(), isFalse);
      expect(vm.isConfirmStep, isTrue);

      _enterDigits(vm, '123456');
      expect(await vm.submit(), isTrue);

      final key = vm.generatedRecoveryKey;
      expect(key, isNotNull);
      expect(
        RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')
            .hasMatch(key!),
        isTrue,
      );
      expect(await auth.verifyPin('123456'), isTrue);
    });

    test('recover mode verifies recovery key and resets PIN', () async {
      final recoveryKey = await auth.setupPin('123456');
      final vm = PinConfigViewModel(
        authRepository: auth,
        mode: PinConfigMode.recover,
      );

      vm.setRecoveryInput(recoveryKey);
      expect(await vm.submit(), isFalse);
      expect(vm.isRecoveryVerified, isTrue);

      _enterDigits(vm, '654321');
      expect(await vm.submit(), isFalse);
      expect(vm.isConfirmStep, isTrue);

      _enterDigits(vm, '654321');
      expect(await vm.submit(), isTrue);

      expect(await auth.verifyPin('654321'), isTrue);
      expect(await auth.verifyPin('123456'), isFalse);
    });
  });
}
