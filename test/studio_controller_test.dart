import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/hid_packet_log.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';
import 'package:redragon_k743_studio/protocol/k743_protocol.dart';
import 'package:redragon_k743_studio/protocol/k743_transport.dart';
import 'package:redragon_k743_studio/state/studio_controller.dart';

class _TestTransport extends MockK743Transport {
  _TestTransport({
    super.simulateWireless24g,
    super.wirelessOnline,
    this.onUnexpectedDisconnect,
  });

  final void Function()? onUnexpectedDisconnect;
  bool failGetMatrix = false;
  bool failSetLed = false;
  Completer<void>? blockNextSendFeature;
  int setMatrixCalls = 0;

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    final blocker = blockNextSendFeature;
    if (blocker != null) {
      blockNextSendFeature = null;
      await blocker.future;
    }
    final cmd = fullReport520[1];
    if (failGetMatrix && cmd == (K743Constants.cmdMatrix | 0x80)) {
      throw StateError('Simulated GetMatrix failure');
    }
    if (failSetLed && cmd == K743Constants.cmdLed) {
      throw StateError('Simulated SetLED failure');
    }
    if (cmd == K743Constants.cmdMatrix) {
      setMatrixCalls++;
    }
    await super.sendFeatureReport(reportId, fullReport520);
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (fullReport.length >= 2 &&
        fullReport[1] == K743Constants.cmd3632Matrix) {
      setMatrixCalls++;
    }
    await super.sendOutputReport(reportId, fullReport);
  }

  void triggerUnexpectedDisconnect() {
    onUnexpectedDisconnect?.call();
  }
}

void main() {
  group('StudioController', () {
    test(
      'connects wired simulator, loads layers, and disconnects cleanly',
      () async {
        final controller = StudioController();
        addTearDown(controller.dispose);

        await controller.connectSimulator();
        expect(controller.isConnected, isTrue);
        expect(controller.isSimulator, isTrue);
        expect(controller.isWireless24g, isFalse);
        expect(controller.passwordVerified, isTrue);
        for (var l = 0; l < K743Constants.layerCount; l++) {
          expect(controller.isMatrixLayerLoaded(l), isTrue);
        }

        await controller.disconnect();
        expect(controller.isConnected, isFalse);
        expect(controller.isMatrixLayerLoaded(0), isFalse);
        expect(controller.statusMessage, 'Disconnected.');
      },
    );

    test(
      'connects 2.4GHz wireless simulator and rejects offline keyboard',
      () async {
        final controller = StudioController();
        addTearDown(controller.dispose);

        final offline = _TestTransport(
          simulateWireless24g: true,
          wirelessOnline: false,
        );
        await controller.connectTransport(offline, ioDelay: Duration.zero);
        expect(controller.isConnected, isFalse);
        expect(controller.errorMessage, contains('asleep or offline'));

        await controller.connectSimulator(wireless24g: true);
        expect(controller.isConnected, isTrue);
        expect(controller.isWireless24g, isTrue);
        expect(controller.supportsTftUpload, isFalse);
        expect(controller.isMatrixLayerLoaded(0), isFalse);
      },
    );

    test('SetMatrix wired RMW preserves untouched device bytes and aborts on read failure', () async {
      final transport = _TestTransport();
      final controller = StudioController();
      addTearDown(controller.dispose);

      await controller.connectTransport(transport, ioDelay: Duration.zero);

      // Simulate an external key entry on Layer 1 directly in hardware memory
      final proto = K743Protocol(transport, ioDelay: Duration.zero);
      final hwLayer1 = await proto.getMatrixLayer(1);
      final externalCode = K743Protocol.encodeMediaKey(0x00CD);
      K743Protocol.writeMatrixEntry(hwLayer1, 96, externalCode);
      await proto.setMatrixLayer(1, hwLayer1);
      transport.setMatrixCalls = 0;

      // Edit a different key (matrixIndex 0) locally in StudioController
      controller.setActiveLayer(1);
      final localCode = K743Protocol.encodeStandardKey(
        hidUsage: 0x06,
        modifierMask: 0x01,
      );
      controller.setKeyBindingLocal(0, localCode);

      // Write should perform fresh RMW and preserve matrixIndex 96
      await controller.writeActiveLayerToDevice();
      expect(controller.errorMessage, isNull);
      expect(transport.setMatrixCalls, 1);

      final readBack = await proto.getMatrixLayer(1);
      expect(K743Protocol.readMatrixEntry(readBack, 0), localCode);
      expect(K743Protocol.readMatrixEntry(readBack, 96), externalCode);

      // If fresh read fails and allowOverwriteUnread is false, write must abort
      transport.failGetMatrix = true;
      transport.setMatrixCalls = 0;
      await controller.writeActiveLayerToDevice();
      transport.failGetMatrix = false;
      expect(controller.errorMessage, contains('Read-Modify-Write aborted'));
      expect(transport.setMatrixCalls, 0);
    });

    test(
      'SetMatrix 2.4GHz blocks writing unread layer unless confirmed',
      () async {
        final transport = _TestTransport(simulateWireless24g: true);
        final controller = StudioController();
        addTearDown(controller.dispose);

        await controller.connectTransport(transport, ioDelay: Duration.zero);
        expect(controller.isMatrixLayerLoaded(0), isFalse);

        await controller.writeActiveLayerToDevice();
        expect(
          controller.errorMessage,
          contains('not been read from hardware'),
        );
        expect(transport.setMatrixCalls, 0);

        await controller.writeActiveLayerToDevice(allowOverwriteUnread: true);
        expect(controller.errorMessage, isNull);
        expect(transport.setMatrixCalls, greaterThan(0));
      },
    );

    test(
      'uploadPerKeyRgb surfaces SetLED failure and resets busy flag',
      () async {
        final transport = _TestTransport();
        final controller = StudioController();
        addTearDown(controller.dispose);

        await controller.connectTransport(transport, ioDelay: Duration.zero);
        transport.failSetLed = true;

        await controller.uploadPerKeyRgb();
        transport.failSetLed = false;
        expect(controller.busy, isFalse);
        expect(controller.isIoBusy, isFalse);
        expect(controller.errorMessage, contains('Per-key RGB upload failed'));
        expect(controller.statusMessage, isNull);
      },
    );

    test(
      'isIoBusy gates concurrent HID operations during active upload',
      () async {
        final transport = _TestTransport();
        final controller = StudioController();
        addTearDown(controller.dispose);

        await controller.connectTransport(transport, ioDelay: Duration.zero);
        final gate = Completer<void>();
        transport.blockNextSendFeature = gate;

        final uploadFuture = controller.uploadScreenFrames();
        await Future<void>.delayed(Duration.zero);

        expect(controller.uploadingScreen, isTrue);
        expect(controller.isIoBusy, isTrue);

        // Concurrent syncClockNow should be ignored while isIoBusy is true
        await controller.syncClockNow();
        expect(controller.lastClockSync, isNull);

        controller.cancelScreenUpload();
        gate.complete();
        await uploadFuture;

        expect(controller.uploadingScreen, isFalse);
        expect(controller.isIoBusy, isFalse);
      },
    );

    test(
      'unexpected disconnect stops custom stream and cleans up state',
      () async {
        final controller = StudioController();
        addTearDown(controller.dispose);

        late final _TestTransport transport;
        transport = _TestTransport(
          onUnexpectedDisconnect: () {
            // Simulate transport disconnect callback wired into controller
            unawaited(controller.disconnect());
          },
        );
        await controller.connectTransport(transport, ioDelay: Duration.zero);

        final streamFuture = controller.startCustomPatternStream();
        await Future<void>.delayed(const Duration(milliseconds: 25));
        expect(controller.streamingCustomPattern, isTrue);

        transport.triggerUnexpectedDisconnect();
        await streamFuture;

        expect(controller.streamingCustomPattern, isFalse);
        expect(controller.isConnected, isFalse);
      },
    );

    test('frameDelayMs clamps strictly to 30..1000 and dismissMessages clears banners', () async {
      final controller = StudioController();
      addTearDown(controller.dispose);

      await controller.updateScreenCrop(frameDelayMs: 5);
      expect(controller.frameDelayMs, StudioController.minFrameDelayMs);

      await controller.updateScreenCrop(frameDelayMs: 5000);
      expect(controller.frameDelayMs, StudioController.maxFrameDelayMs);

      await controller.syncClockNow(); // not connected -> sets errorMessage
      expect(controller.errorMessage, isNotNull);
      controller.dismissMessages();
      expect(controller.errorMessage, isNull);
      expect(controller.statusMessage, isNull);
    });

    test(
      'keyframe builder supports capture, update, select, and safe delete',
      () {
        final controller = StudioController();
        addTearDown(controller.dispose);

        expect(controller.customKeyframes.length, 2);
        controller.paintKey(0, 0x112233);
        controller.capturePainterToNewKeyframe();
        expect(controller.customKeyframes.length, 3);
        expect(controller.selectedKeyframeIndex, 2);
        expect(controller.customKeyframes[2][0], 0x112233);

        controller.paintKey(0, 0x445566);
        controller.updateSelectedKeyframeFromPainter();
        expect(controller.customKeyframes[2][0], 0x445566);

        controller.selectKeyframe(0);
        expect(controller.selectedKeyframeIndex, 0);

        controller.deleteSelectedKeyframe();
        controller.deleteSelectedKeyframe();
        expect(controller.customKeyframes.length, 1);

        // Cannot delete last remaining keyframe
        controller.deleteSelectedKeyframe();
        expect(controller.customKeyframes.length, 1);
      },
    );

    test(
      'factoryResetDevice resets wired and 2.4GHz simulators cleanly',
      () async {
        final controller = StudioController();
        addTearDown(controller.dispose);

        await controller.connectSimulator();
        await controller.factoryResetDevice();
        expect(controller.errorMessage, isNull);
        expect(controller.statusMessage, 'Factory reset command sent.');

        await controller.connectSimulator(wireless24g: true);
        await controller.factoryResetDevice();
        expect(controller.errorMessage, isNull);
        expect(controller.statusMessage, 'Factory reset command sent.');
      },
    );
  });

  group('HidPacketLogBuffer', () {
    test('preserves chronological FIFO order and enforces maxEntries cap', () {
      final buf = HidPacketLogBuffer(maxEntries: 3);
      for (var i = 0; i < 5; i++) {
        buf.add(
          HidPacketLogEntry(
            timestamp: DateTime(2026, 12, 17, 12, 0, i),
            direction: HidPacketDirection.tx,
            kind: HidPacketKind.feature,
            reportId: 0x09,
            bytes: Uint8List.fromList([0x09, i]),
            summary: 'pkt-$i',
          ),
        );
      }

      expect(buf.entries.length, 3);
      expect(buf.entries.map((e) => e.summary).toList(), [
        'pkt-2',
        'pkt-3',
        'pkt-4',
      ]);
      expect(buf.entries.first.hexPreview, '09 02');

      buf.clear();
      expect(buf.entries, isEmpty);
    });
  });
}
