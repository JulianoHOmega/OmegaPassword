import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omega_password/main.dart';

void main() {
  test('Links externos aceitam somente HTTP e HTTPS sem credenciais', () {
    expect(websiteUri('example.com')?.scheme, 'https');
    expect(websiteUri('https://example.com/account')?.host, 'example.com');
    expect(websiteUri('http://example.com')?.scheme, 'http');
    expect(websiteUri('javascript:alert(1)'), isNull);
    expect(websiteUri('file:///tmp/test'), isNull);
    expect(websiteUri('https://name:password@example.com'), isNull);
    expect(websiteUri(''), isNull);
  });
  testWidgets('Tela inicial e entrada de criação de cofre', (tester) async {
    await tester.pumpWidget(const OmegaPasswordApp());
    expect(find.text('Criar novo cofre'), findsOneWidget);
    expect(find.textContaining('Versão de desenvolvimento'), findsNothing);
    expect(find.text('Abrir cofre existente'), findsOneWidget);
    await tester.tap(find.text('Criar novo cofre'));
    await tester.pumpAndSettle();
    expect(find.text('Senha mestra'), findsOneWidget);
    expect(find.text('Confirmar senha mestra'), findsOneWidget);
    await tester.tap(find.text('Criar cofre').last);
    await tester.pumpAndSettle();
    expect(find.text('Use pelo menos 12 caracteres.'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Formulário de registro em tela estreita', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, String>? result;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () async {
            result = await showDialog<Map<String, String>>(
              context: context,
              builder: (_) => const EntryDialog(),
            );
          },
          child: const Text('Abrir formulário'),
        );
      })),
    ));
    await tester.tap(find.text('Abrir formulário'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Nome');
    await tester.enterText(name, 'Conta fictícia');
    final password = find.widgetWithText(TextFormField, 'Senha');
    await tester.ensureVisible(password);
    await tester.enterText(password, 'Teste fictício');
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: password, matching: find.byType(EditableText)))
            .obscureText,
        isTrue);
    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: password, matching: find.byType(EditableText)))
            .obscureText,
        isFalse);
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(result?['Title'], 'Conta fictícia');
    expect(result?['Password'], 'Teste fictício');
    expect(tester.takeException(), isNull);
  });
}
