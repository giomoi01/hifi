import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/ui/features/splash/views/splash_screen.dart';

void main() {
  group('SplashScreen', () {
    testWidgets('renders 260x260 logo Image.asset on #FFFFFF background', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(home: SplashScreen(onFinished: () {})),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFFFFFFFF));

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);

      final image = tester.widget<Image>(imageFinder);
      expect(image.width, 260);
      expect(image.height, 260);
      expect(image.fit, BoxFit.contain);
      expect(
        image.image,
        isA<AssetImage>().having(
          (asset) => asset.assetName,
          'assetName',
          'assets/icon/splash_logo.png',
        ),
      );
      expect(tester.getSize(imageFinder), const Size(260, 260));
    });

    testWidgets('calls onFinished after delay elapses', (
      WidgetTester tester,
    ) async {
      var finished = false;
      const delay = Duration(milliseconds: 200);

      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            onFinished: () => finished = true,
            delay: delay,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 199));
      expect(finished, isFalse);

      await tester.pump(const Duration(milliseconds: 1));
      expect(finished, isTrue);
    });

    testWidgets('cancels timer and skips onFinished when disposed early', (
      WidgetTester tester,
    ) async {
      var finished = false;

      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            onFinished: () => finished = true,
            delay: const Duration(milliseconds: 200),
          ),
        ),
      );

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(milliseconds: 250));

      expect(finished, isFalse);
    });
  });
}
