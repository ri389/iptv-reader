import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/ui/widgets.dart';

void main() {
  testWidgets('the time is shown, kept up to date and stops with its screen', (tester) async {
    final before = DateTime.now();
    await tester.pumpWidget(const MaterialApp(home: CurrentTime()));
    await tester.pump(const Duration(minutes: 3));
    final context = tester.element(find.byType(CurrentTime));
    final shown = tester.widget<Text>(find.byType(Text)).data;
    // The minute may change during the test.
    expect([formatTimeOfDay(context, before), formatTimeOfDay(context, DateTime.now())], contains(shown));
    expect(shown, matches(r'^\d\d:\d\d$'));
    // Fails here if a timer is left running.
    await tester.pumpWidget(const SizedBox());
  });
}
