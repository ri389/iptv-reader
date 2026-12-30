import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opliplayer/features/link/scan_frame.dart';

void main() {
  const square = [Offset(190, 270), Offset(290, 270), Offset(290, 370), Offset(190, 370)];

  test('a centred code stays centred and square, whichever way the size is given', () {
    const view = Size(400, 800);
    for (final camera in [const Size(480, 640), const Size(640, 480)]) {
      final q = cornersOnView(square, camera, view)!;
      expect(q.reduce((a, b) => a + b) / 4, const Offset(200, 400));
      // Covering the view scales by 800 / 640.
      expect(q[1].dx - q[0].dx, closeTo(125, 0.01));
      expect(q[2].dy - q[1].dy, closeTo(125, 0.01));
    }
  });

  test('nothing to place without corners or size', () {
    expect(cornersOnView(const [], const Size(1, 1), const Size(1, 1)), isNull);
    expect(cornersOnView(square, Size.zero, const Size(1, 1)), isNull);
  });

  testWidgets('moves from rest to the code, then back', (tester) async {
    Widget frame(ScanFrameState state, [List<Offset>? corners]) =>
        MaterialApp(home: ScanFrame(state: state, corners: corners));
    await tester.pumpWidget(frame(ScanFrameState.searching));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(frame(ScanFrameState.found, square));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    // The same code read sideways: same place, so nothing moves.
    await tester.pumpWidget(frame(ScanFrameState.found, [...square.skip(1), square.first]));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(frame(ScanFrameState.searching));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
