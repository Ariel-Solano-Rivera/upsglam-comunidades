import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsglam/main.dart';
import 'package:upsglam/screens/app_shell.dart';
import 'package:upsglam/screens/discover_screen.dart';
import 'package:upsglam/theme/app_theme.dart';

void main() {
  testWidgets('muestra la identidad y permite abrir el acceso', (tester) async {
    await tester.pumpWidget(const UpsGlamApp());

    expect(find.text('UPSGlam'), findsOneWidget);
    expect(find.text('Tu gente. Tus ideas.\nUn mismo lugar.'), findsOneWidget);

    // El botón queda bajo el logo: en la pantalla de prueba hay que desplazarse.
    await tester.ensureVisible(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('Qué bueno verte'), findsOneWidget);
    expect(find.byKey(const Key('email-field')), findsOneWidget);
    expect(find.byKey(const Key('password-field')), findsOneWidget);
  });

  testWidgets('el teclado se descuenta una sola vez al explorar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: AppShell(onSignOut: () {}),
      ),
    );
    await tester.tap(find.text('Explorar'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 890);
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(DiscoverScreen));
    expect(MediaQuery.viewInsetsOf(context).bottom, 0);
  });
}
