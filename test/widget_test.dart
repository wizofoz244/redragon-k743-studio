import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/main.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';
import 'package:redragon_k743_studio/state/studio_controller.dart';

void main() {
  testWidgets(
    'K743StudioApp connects simulator and navigates all 5 tabs cleanly',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = StudioController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(K743StudioApp(controller: controller));
      await tester.pump();

      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text(K743Constants.appVersionLabel), findsOneWidget);

      // Enable Simulator Mode
      await tester.tap(find.text('Simulator Mode'));
      await tester.pumpAndSettle();

      expect(find.text('Simulator'), findsOneWidget);

      // Dismiss status banner
      await tester.tap(find.byKey(const ValueKey('banner_dismiss_button')));
      await tester.pump();
      expect(find.byKey(const ValueKey('banner_dismiss_button')), findsNothing);

      // Trigger Clock Sync on TFT Screen tab
      await tester.tap(find.text('Sync Clock Now (cmd 0x0B)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Last Synced:'), findsOneWidget);

      // Navigate through all remaining NavigationRail tabs
      await tester.tap(find.text('Lighting'));
      await tester.pumpAndSettle();
      expect(
        find.text('Per-Key Custom RGB Painter · Self-Define (Mode 21)'),
        findsOneWidget,
      );

      // Verify all 7 color slot swatches render with assigned palette colors
      for (var i = 0; i < 7; i++) {
        final swatchFinder = find.byKey(ValueKey('color_slot_swatch_$i'));
        expect(swatchFinder, findsOneWidget);
        final container = tester.widget<Container>(swatchFinder);
        final decoration = container.decoration! as BoxDecoration;
        expect(
          decoration.color,
          Color(0xFF000000 | controller.paletteColors[i]),
        );
      }
      expect(
        find.byKey(const ValueKey('color_slot_chip_rainbow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('mode_preview_keyboard')),
        findsOneWidget,
      );

      await tester.tap(find.text('Keymap'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Key Inspector'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Power & Switch Timing'), findsOneWidget);
      expect(find.text('Wired USB HID (Report 0x09)'), findsOneWidget);
      expect(
        find.text(
          '${K743Constants.appVersion} (build ${K743Constants.buildNumber})',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('open_source_licenses_button')),
        findsOneWidget,
      );

      await tester.tap(find.text('Packets'));
      await tester.pumpAndSettle();
      expect(find.text('Live HID Packet Inspector'), findsOneWidget);
    },
  );

  testWidgets('Narrow viewport uses NavigationBar without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = StudioController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(K743StudioApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TFT delay slider safely clamps out-of-range delays', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = StudioController();
    addTearDown(controller.dispose);

    await controller.updateScreenCrop(frameDelayMs: 10);
    await tester.pumpWidget(K743StudioApp(controller: controller));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('tft_frame_delay_slider')),
    );
    expect(slider.value, StudioController.minFrameDelayMs.toDouble());

    await controller.updateScreenCrop(frameDelayMs: 2500);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final sliderMax = tester.widget<Slider>(
      find.byKey(const ValueKey('tft_frame_delay_slider')),
    );
    expect(sliderMax.value, StudioController.maxFrameDelayMs.toDouble());
  });

  testWidgets(
    'Settings Factory Reset requires confirmation and opens Licenses page',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = StudioController();
      addTearDown(controller.dispose);
      await tester.runAsync(
        () => controller.connectSimulator(wireless24g: true),
      );

      await tester.pumpWidget(K743StudioApp(controller: controller));
      await tester.pump();

      // TFT tab shows 2.4GHz wired-only warning
      expect(find.textContaining('requires Wired USB-C mode'), findsOneWidget);

      // Keymap tab warns before overwriting an unread 2.4GHz layer
      await tester.tap(find.text('Keymap'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Write Base Layer'));
      await tester.pumpAndSettle();
      expect(find.text('Overwrite Unread Base Layer?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Settings tab shows 2.4GHz protocol and cmd 0x06 factory reset dialog
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('2.4GHz Wireless HID (Report 0x13)'), findsOneWidget);

      final resetBtn = find.text('Factory Reset Keyboard (cmd 0x06)');
      expect(resetBtn, findsOneWidget);
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      expect(find.text('Factory Reset Keyboard?'), findsOneWidget);
      expect(find.textContaining('cmd 0x06'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Open-Source Licenses button opens Flutter's LicensePage
      final licBtn = find.byKey(const ValueKey('open_source_licenses_button'));
      await tester.ensureVisible(licBtn);
      await tester.tap(licBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LicensePage), findsOneWidget);
    },
  );

  testWidgets(
    'Meets WCAG text contrast and labeled tap target accessibility guidelines',
    (WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final controller = StudioController();
        addTearDown(controller.dispose);
        await tester.runAsync(() => controller.connectSimulator());

        await tester.pumpWidget(K743StudioApp(controller: controller));
        await tester.pumpAndSettle();

        // Screen Studio tab
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Lighting tab: verify named brush swatches & read-only preview canvas
        await tester.tap(find.text('Lighting'));
        await tester.pumpAndSettle();
        final redBrush = find.bySemanticsLabel('Red brush');
        await tester.ensureVisible(redBrush);
        await tester.pumpAndSettle();
        expect(redBrush, findsOneWidget);

        final customPreviewCanvas = find.byKey(
          const ValueKey('custom_preview_keyboard'),
        );
        await tester.ensureVisible(customPreviewCanvas);
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Custom animation preview (playing)'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Keymap tab
        await tester.tap(find.text('Keymap'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Settings tab + Factory Reset dialog
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        final resetBtn = find.text('Factory Reset Keyboard (cmd 0x11)');
        await tester.ensureVisible(resetBtn);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Packets tab
        await tester.tap(find.text('Packets'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    },
  );
}
