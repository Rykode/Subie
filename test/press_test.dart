import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subie/puff/puff.dart';

void main() {
  testWidgets('a scroll leaves the row under the finger alone', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: ListView(children: [
        for (var i = 0; i < 40; i++) Press(onTap: () => taps++, label: 'row $i', child: SizedBox(height: 60, child: Text('row $i'))),
      ]),
    ));
    final press = tester.state<PuffPressMotionState>(find.ancestor(of: find.text('row 4'), matching: find.byType(PuffPressMotion)));
    final finger = await tester.startGesture(tester.getCenter(find.text('row 4')));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(press.rippleCount, 0);
    await finger.up();
    await tester.pumpAndSettle();
    expect(press.scale, 1);
    expect(taps, 0);
  });
}
