import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/data/repositories/auth_repository.dart';
import 'package:hifi/data/services/crypto_service.dart';
import 'package:hifi/ui/core/theme/app_theme.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_view_model.dart';
import 'package:hifi/ui/features/calculator/views/calculator_screen.dart';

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

Future<void> _tapKeys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await tester.tap(find.text(key).last);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  test('AppTheme.light uses white surface and dark primary text', () {
    final theme = AppTheme.light;

    expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(theme.colorScheme.onSurface, const Color(0xFF0F172A));
  });

  testWidgets('CalculatorScreen displays 20 for 12 + 8 =', (tester) async {
    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    await tester.runAsync(() => auth.setupPin('123456'));
    final vm = CalculatorViewModel(authRepository: auth);
    var unlocked = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CalculatorScreen(
          viewModel: vm,
          onUnlocked: () => unlocked = true,
        ),
      ),
    );

    await _tapKeys(tester, ['1', '2', '+', '8', '=']);

    expect(find.text('20'), findsOneWidget);
    expect(unlocked, isFalse);
  });

  testWidgets('CalculatorScreen calls onUnlocked when valid PIN + = is tapped',
      (tester) async {
    final auth = AuthRepository(
      secureStorage: _InMemorySecureStoragePort(),
      cryptoService: CryptoService(),
    );
    await tester.runAsync(() => auth.setupPin('123456'));
    final vm = CalculatorViewModel(authRepository: auth);
    var unlocked = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CalculatorScreen(
          viewModel: vm,
          onUnlocked: () => unlocked = true,
        ),
      ),
    );

    await _tapKeys(tester, ['1', '2', '3', '4', '5', '6']);
    await tester.runAsync(() async {
      await tester.tap(find.text('=').last);
      while (vm.isBusy) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(unlocked, isTrue);
    expect(vm.display, '0');
  });
}
