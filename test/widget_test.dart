import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trena/main.dart';

void main() {
  testWidgets('App inicia na tela de login', (tester) async {
    await tester.pumpWidget(const TrenaApp());

    expect(find.text('Trena'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
  });
}
