import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trena/screens/login_screen.dart';

void main() {
  group('LoginScreen', () {
    testWidgets('renderiza campos e botão de entrar', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      expect(find.text('Trena'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Usuário'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
    });

    testWidgets('mostra erro quando as credenciais são vazias',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      // Aguarda o atraso simulado do signIn (600 ms).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Credenciais inválidas.'), findsOneWidget);
    });
  });
}
