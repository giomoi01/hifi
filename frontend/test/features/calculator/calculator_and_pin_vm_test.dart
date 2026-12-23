import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/services/app_update_service.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/ui/core/theme/app_colors.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_view_model.dart';
import 'package:hifi/ui/features/calculator/views/calculator_screen.dart';
import 'package:hifi/ui/features/calculator/views/calculator_styles.dart';
import 'package:hifi/ui/features/pin_config/view_models/pin_config_view_model.dart';
import 'package:hifi/ui/features/pin_config/views/pin_config_screen.dart';

class _StubAppUpdatePort implements AppUpdatePort {
  _StubAppUpdatePort({this.versionLabel = '1.2.0 (2)'});

  final String versionLabel;

  @override
  Future<String> getAppVersionLabel() async => versionLabel;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
  _calculatorEqualsHintTests();
  _calculatorScreenWidgetTests();
  _pinConfigViewModelTests();
  _pinConfigScreenWidgetTests();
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

    test('change mode verifies old PIN step-by-step and updates PIN', () async {
      await auth.setupPin('123456');
      final vm = PinConfigViewModel(
        authRepository: auth,
        mode: PinConfigMode.change,
      );

      expect(vm.isOldPinStep, isTrue);
      _enterDigits(vm, '000000');
      expect(await vm.submit(), isFalse);
      expect(vm.isOldPinStep, isTrue);
      expect(vm.errorMessage, isNotNull);

      _enterDigits(vm, '123456');
      expect(await vm.submit(), isFalse);
      expect(vm.isOldPinStep, isFalse);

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

void _calculatorEqualsHintTests() {
  group('CalculatorViewModel equals hint', () {
    test('checkEqualsHint pulses when unseen and clears after PIN unlock',
        () async {
      final storage = _InMemorySecureStoragePort();
      final auth = AuthRepository(
        secureStorage: storage,
        cryptoService: CryptoService(),
      );
      await auth.setupPin('123456');

      const currentVersion = '1.2.0 (2)';
      final vm = CalculatorViewModel(
        authRepository: auth,
        secureStorage: storage,
        appUpdateService: _StubAppUpdatePort(versionLabel: currentVersion),
      );
      await vm.checkEqualsHint();

      expect(vm.shouldPulseEquals, isTrue);

      final unlocked = await _pressKeys(vm, ['1', '2', '3', '4', '5', '6', '=']);
      await Future<void>.delayed(Duration.zero);

      expect(unlocked, isTrue);
      expect(vm.shouldPulseEquals, isFalse);
      expect(
        await storage.read(key: 'hifi_equals_hint_seen_version'),
        currentVersion,
      );

      final updatedVm = CalculatorViewModel(
        authRepository: auth,
        secureStorage: storage,
        appUpdateService: _StubAppUpdatePort(versionLabel: '1.3.0 (5)'),
      );
      await updatedVm.checkEqualsHint();
      expect(updatedVm.shouldPulseEquals, isTrue);
    });
  });
}

void _calculatorScreenWidgetTests() {
  testWidgets(
      'CalculatorScreen places +/- with AC, backspace left of =, and pulses = when hinted',
      (tester) async {
    final storage = _InMemorySecureStoragePort();
    final auth = AuthRepository(
      secureStorage: storage,
      cryptoService: CryptoService(),
    );
    await tester.runAsync(() => auth.setupPin('123456'));
    final vm = CalculatorViewModel(
      authRepository: auth,
      secureStorage: storage,
      appUpdateService: _StubAppUpdatePort(),
    );
    await tester.runAsync(() => vm.checkEqualsHint());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CalculatorScreen(viewModel: vm, onUnlocked: () {}),
      ),
    );
    await tester.pump();

    expect(tester.getCenter(find.text('+/-')).dy,
        closeTo(tester.getCenter(find.text('AC')).dy, 0.01));
    expect(tester.getCenter(find.text('⌫')).dy,
        closeTo(tester.getCenter(find.text('=')).dy, 0.01));
    expect(tester.getCenter(find.text('⌫')).dx,
        lessThan(tester.getCenter(find.text('=')).dx));

    expect(find.text('='), findsOneWidget);
    final opacityFinder =
        find.ancestor(of: find.text('='), matching: find.byType(Opacity));
    expect(opacityFinder, findsOneWidget);

    final initialOpacity = tester.widget<Opacity>(opacityFinder).opacity;
    await tester.pump(const Duration(milliseconds: 425));
    final midOpacity = tester.widget<Opacity>(opacityFinder).opacity;

    expect(initialOpacity, closeTo(CalculatorStyles.equalsPulseMinOpacity, 0.01));
    expect(midOpacity, greaterThan(initialOpacity));
  });

  _registerDivisionAndLandscapeTests();
}

void _registerDivisionAndLandscapeTests() {
  testWidgets(
      'CalculatorScreen shows Vietnamese division-by-zero message and fits all rows in landscape',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    await tester.runAsync(() => auth.setupPin('123456'));
    final vm = CalculatorViewModel(authRepository: auth);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CalculatorScreen(viewModel: vm, onUnlocked: () {}),
      ),
    );
    await tester.pump();

    for (final key in ['3', '÷', '0', '=']) {
      await tester.tap(find.text(key).last);
      await tester.pump();
    }

    expect(tester.takeException(), isNull);
    expect(find.text('Không chia được cho 0'), findsOneWidget);
    final errorText = tester.widget<Text>(find.text('Không chia được cho 0'));
    expect(errorText.style?.color, AppColors.error);

    for (final lastRowKey in ['0', '.', '⌫', '=']) {
      final rect = tester.getRect(find.text(lastRowKey).last);
      expect(rect.bottom, lessThanOrEqualTo(390));
    }
    expect(tester.getCenter(find.text('AC')).dx,
        greaterThan(tester.getCenter(find.text('Không chia được cho 0')).dx));
  });
}

void _pinConfigScreenWidgetTests() {
  testWidgets(
      'PinConfigScreen displays updated unlock hint without old formula text',
      (tester) async {
    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    final vm = PinConfigViewModel(
      authRepository: auth,
      mode: PinConfigMode.initial,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PinConfigScreen(viewModel: vm, onCompleted: () {}),
      ),
    );
    await tester.pump();

    expect(
      find.textContaining('Nhập mã PIN rồi bấm [ = ] để mở khóa'),
      findsOneWidget,
    );
    expect(find.textContaining('[ PIN ] + [ = ]'), findsNothing);
  });

  testWidgets('PinConfigScreen recover mode avoids keyboard overflow',
      (tester) async {
    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    final vm = PinConfigViewModel(
      authRepository: auth,
      mode: PinConfigMode.recover,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewInsets: const EdgeInsets.only(bottom: 320),
          ),
          child: child!,
        ),
        home: PinConfigScreen(viewModel: vm, onCompleted: () {}),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Xác minh mã dự phòng'), findsOneWidget);
  });

  testWidgets(
      'PinConfigScreen initial mode offers Calculator disguise guide on finish',
      (tester) async {
    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    final vm = PinConfigViewModel(
      authRepository: auth,
      mode: PinConfigMode.initial,
    );
    for (final d in ['1', '2', '3', '4']) {
      vm.appendDigit(d);
    }
    await tester.runAsync(() => vm.submit());
    for (final d in ['1', '2', '3', '4']) {
      vm.appendDigit(d);
    }
    await tester.runAsync(() => vm.submit());

    var disguised = false;
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PinConfigScreen(
          viewModel: vm,
          onDisguiseAsCalculator: () async {
            disguised = true;
            return true;
          },
          onCompleted: () => completed = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hoàn tất'));
    await tester.pumpAndSettle();

    expect(find.text('Ngụy trang thành "Máy tính"?'), findsOneWidget);
    await tester.tap(find.text('Ngụy trang ngay'));
    await tester.pumpAndSettle();

    expect(disguised, isTrue);
    expect(completed, isTrue);
  });
}
