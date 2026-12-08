import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/main.dart';
import 'package:redragon_k743_studio/state/studio_controller.dart';

void main() {
  testWidgets('K743StudioApp connects simulator and navigates all 5 tabs cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = StudioController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(K743StudioApp(controller: controller));
    await tester.pump();

    expect(find.text('Disconnected'), findsOneWidget);

    // Enable Simulator Mode
    await tester.tap(find.text('Simulator Mode'));
    await tester.pumpAndSettle();

    expect(find.text('Simulator'), findsOneWidget);

    // Trigger Clock Sync on TFT Screen tab
    await tester.tap(find.text('Sync Clock Now (cmd 0x0B)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last Synced:'), findsOneWidget);

    // Navigate through all remaining NavigationRail tabs
    await tester.tap(find.text('Lighting'));
    await tester.pumpAndSettle();
    expect(find.text('Per-Key Custom RGB Painter (Mode 18)'), findsOneWidget);

    await tester.tap(find.text('Keymap'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Key Inspector'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Power & Switch Timing'), findsOneWidget);

    await tester.tap(find.text('Packets'));
    await tester.pumpAndSettle();
    expect(find.text('Live HID Packet Inspector'), findsOneWidget);
  });
}
