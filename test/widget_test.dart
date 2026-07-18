// Basic smoke test: the app boots and shows the JARVIS app bar title.

import 'package:flutter_test/flutter_test.dart';

import 'package:jarvis/main.dart';

void main() {
  testWidgets('JARVIS app boots and shows its title', (tester) async {
    await tester.pumpWidget(const JarvisApp());
    await tester.pump();

    expect(find.text('JARVIS'), findsOneWidget);
  });
}
