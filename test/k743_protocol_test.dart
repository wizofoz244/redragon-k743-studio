import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';
import 'package:redragon_k743_studio/protocol/k743_layout.dart';
import 'package:redragon_k743_studio/protocol/k743_protocol.dart';
import 'package:redragon_k743_studio/protocol/k743_transport.dart';

void main() {
  group('K743Protocol', () {
    late MockK743Transport mock;
    late K743Protocol proto;

    setUp(() async {
      mock = MockK743Transport();
      await mock.connect();
      proto = K743Protocol(mock, ioDelay: Duration.zero);
    });

    tearDown(() {
      mock.dispose();
    });

    test(
      'verifyPassword matches expected 6-byte Psd [0x06,0,0,0,0,0x52]',
      () async {
        final psd = await proto.getPassword();
        expect(psd, [0x06, 0x00, 0x00, 0x00, 0x00, 0x52]);
        expect(await proto.verifyPassword(), isTrue);
      },
    );

    test('buildClockPayload packs LE year and Sunday=0 dayOfWeek', () {
      // 2026-12-06 is a Sunday (weekday == 7 -> 7 % 7 == 0)
      final sunday = DateTime(2026, 12, 6, 17, 45, 30);
      final payload = K743Protocol.buildClockPayload(sunday);
      expect(payload.length, 14);
      expect(payload[0], 0); // cpu
      expect(payload[1], 0); // volume
      expect(payload[2], 0); // flag
      expect(payload[3], 2026 & 0xFF);
      expect(payload[4], (2026 >> 8) & 0xFF);
      expect(payload[5], 12);
      expect(payload[6], 6);
      expect(payload[7], 17);
      expect(payload[8], 45);
      expect(payload[9], 30);
      expect(payload[10], 0); // Sunday = 0
      expect(payload.sublist(11), [0, 0, 0]);
    });

    test('syncClock sends 14-byte payload over cmd 0x0B', () async {
      final t = DateTime(2026, 12, 8, 9, 15, 22);
      await proto.syncClock(t);
      expect(mock.lastSyncedClock, t);
      expect(mock.lastClockPayload?.length, 14);
      expect(mock.lastClockPayload?[10], 2); // Tuesday = 2
    });

    test('AccessData chunks >512B payloads into multiple packets cleanly', () {
      final p0 = K743Protocol.buildFeaturePacket(
        cmd: K743Constants.cmdLedRgbTab,
        subCmd: 0,
        totalPackets: 2,
        packetIndex: 0,
        chunk: Uint8List(512),
      );
      expect(p0.length, 520);
      expect(p0[0], 0x09);
      expect(p0[1], 0x0A);
      expect(p0[4], 2);
      expect(p0[5], 0);
      expect(p0[6], 0x00);
      expect(p0[7], 0x02); // 512 LE
    });

    test(
      'GetLED / SetLED preserves untouched bytes and enforces 0x5A 0xA5 footer',
      () async {
        final led = await proto.getLedConfig();
        led.rawBuffer[0x60] = 0xAB; // simulate unknown firmware byte
        led.hwMode = 2; // Respire (tableIndex = 1)
        led.brightnessLevel = 4; // HW 20
        led.speedLevel = 1;
        led.colorSlot = 2;
        led.sleepMinutes = 30;

        await proto.setLedConfig(led);
        final reloaded = await proto.getLedConfig();
        expect(reloaded.rawBuffer[0x60], 0xAB);
        expect(reloaded.hwMode, 2);
        expect(reloaded.brightnessLevel, 4);
        expect(reloaded.speedLevel, 1);
        expect(reloaded.colorSlot, 2);
        expect(reloaded.sleepMinutes, 30);
        expect(reloaded.rawBuffer[0x09], 0);
        expect(reloaded.rawBuffer[0x0A], 2);
        expect(reloaded.rawBuffer[0x38], 0xFF);
        expect(reloaded.rawBuffer[0x39], 0xFF);
        expect(reloaded.rawBuffer[0x7E], 0x5A);
        expect(reloaded.rawBuffer[0x7F], 0xA5);
        expect(reloaded.rawBuffer[0x3A + 2 * 1], 20);
        expect(reloaded.rawBuffer[0x3B + 2 * 1], (1 << 4) | 2);
      },
    );

    test(
      'SetGame writes planar R/G/B buffers at offsets 0, 126, 252',
      () async {
        await proto.setPerKeyRgb({0: 0x112233, 96: 0xAABBCC});
        final raw = await proto.getPerKeyRgb();
        expect(raw.length, 378);
        expect(raw[0], 0x11);
        expect(raw[126], 0x22);
        expect(raw[252], 0x33);
        expect(raw[96], 0xAA);
        expect(raw[126 + 96], 0xBB);
        expect(raw[252 + 96], 0xCC);
      },
    );

    test(
      'SetMatrix encodes standard & media keys and writes 00 00 5A A5 footer',
      () async {
        final layer = await proto.getMatrixLayer(1);
        final std = K743Protocol.encodeStandardKey(
          hidUsage: 0x06,
          modifierMask: 0x01,
        ); // LCtrl+C
        final media = K743Protocol.encodeMediaKey(0x00CD); // Play/Pause
        K743Protocol.writeMatrixEntry(layer, 0, std);
        K743Protocol.writeMatrixEntry(layer, 96, media);

        await proto.setMatrixLayer(1, layer);
        final readBack = await proto.getMatrixLayer(1);
        expect(
          K743Layout.describeKeycode4(
            K743Protocol.readMatrixEntry(readBack, 0),
          ),
          'LCtrl+C',
        );
        expect(
          K743Layout.describeKeycode4(
            K743Protocol.readMatrixEntry(readBack, 96),
          ),
          'Play/Pause',
        );
        expect(readBack.sublist(508, 512), [0x00, 0x00, 0x5A, 0xA5]);
      },
    );

    test(
      'uploadScreenAnimation streams 127 chunks/frame and commits via 0x0D',
      () async {
        final frame0 = Uint8List(K743Constants.screenFrameBytes);
        frame0[0] = 0xF8;
        frame0[1] = 0x00;
        frame0[64798] = 0x00;
        frame0[64799] = 0x1F;

        var lastSent = 0;
        var lastTotal = 0;
        final ok = await proto.uploadScreenAnimation(
          [frame0],
          delayMs: 100,
          onProgress: (sent, total, _) {
            lastSent = sent;
            lastTotal = total;
          },
        );
        expect(ok, isTrue);
        expect(lastTotal, 127);
        expect(lastSent, 127);
        expect(mock.gifStartCount, 1);
        expect(mock.gifCommitCount, 1);
        expect(mock.sentFrames.length, 1);
        expect(mock.sentFrames[0][0], 0xF8);
        expect(mock.sentFrames[0][64799], 0x1F);
      },
    );

    test(
      'uploadScreenAnimation supports mid-transfer cancellation (0x80)',
      () async {
        final frame = Uint8List(K743Constants.screenFrameBytes);
        final token = CancelToken();
        final ok = await proto.uploadScreenAnimation(
          [frame],
          delayMs: 80,
          cancelToken: token,
          onProgress: (sent, _, _) {
            if (sent == 5) token.cancel();
          },
        );
        expect(ok, isFalse);
        expect(mock.gifStartCount, 1);
        expect(mock.gifCancelCount, 1);
        expect(mock.gifCommitCount, 0);
      },
    );
    test(
      'factoryReset restores wired simulator defaults via cmd 0x11',
      () async {
        final led = await proto.getLedConfig();
        led.hwMode = 2;
        led.sleepMinutes = 60;
        await proto.setLedConfig(led);

        await proto.factoryReset();
        final resetLed = await proto.getLedConfig();
        expect(resetLed.hwMode, 10);
        expect(resetLed.sleepMinutes, 10);
      },
    );

    test(
      'getMatrixLayer & setMatrixLayer reject out-of-range layer index',
      () async {
        expect(() => proto.getMatrixLayer(-1), throwsArgumentError);
        expect(() => proto.getMatrixLayer(4), throwsArgumentError);
        expect(
          () => proto.setMatrixLayer(4, Uint8List(512)),
          throwsArgumentError,
        );
      },
    );

    test('K743LedState.fromRaw rejects buffers shorter than 128 bytes', () {
      expect(() => K743LedState.fromRaw(Uint8List(64)), throwsArgumentError);
    });
  });

  group('K743Protocol (2.4GHz Wireless HID)', () {
    late MockK743Transport mock;
    late K743Protocol proto;

    setUp(() async {
      mock = MockK743Transport(simulateWireless24g: true);
      await mock.connect();
      proto = K743Protocol(mock, ioDelay: Duration.zero);
    });

    tearDown(() {
      mock.dispose();
    });

    test(
      'computes 8-bit additive checksum across bytes 0..18 including 0x13',
      () {
        final pkt = K743Protocol.build3632Packet(
          cmd: 0x05,
          totalPackets: 1,
          packetIndex: 0,
          subCmd: 0,
        );
        expect(pkt.length, 20);
        expect(pkt[0], 0x13);
        expect(pkt[1], 0x05);
        expect(pkt[2], 0x01);
        expect(pkt[3], 0x00);
        expect(pkt[4], 0x00);
        // 0x13 + 0x05 + 0x01 = 0x19
        expect(pkt[19], 0x19);
        expect(K743WirelessPacket.verifyChecksum(pkt), isTrue);
      },
    );

    test('verifyPassword (0x05) and checkWirelessOnline (0x07)', () async {
      expect(await proto.checkWirelessOnline(), isTrue);
      expect(await proto.verifyPassword(), isTrue);

      mock.wirelessOnline = false;
      expect(await proto.checkWirelessOnline(), isFalse);
    });

    test(
      'syncClock sends 14-byte payload in single Report 0x13 packet (0x0B)',
      () async {
        final t = DateTime(2026, 12, 10, 13, 15, 45);
        await proto.syncClock(t);
        expect(mock.lastSyncedClock, t);
        expect(mock.lastClockPayload?.length, 14);
        expect(mock.lastClockPayload?[10], 4); // Thursday = 4
      },
    );

    test(
      'getLedConfig / setLedConfig (0x44 / 0x04) reassembles 10 chunks & RMW',
      () async {
        final led = await proto.getLedConfig();
        led.rawBuffer[0x61] = 0x77;
        led.hwMode = 5; // Raindrops (tableIndex = 4)
        led.brightnessLevel = 5;
        led.speedLevel = 4;
        led.colorSlot = 3;
        led.sleepMinutes = 60;

        await proto.setLedConfig(led);
        final reloaded = await proto.getLedConfig();
        expect(reloaded.rawBuffer[0x61], 0x77);
        expect(reloaded.hwMode, 5);
        expect(reloaded.brightnessLevel, 5);
        expect(reloaded.speedLevel, 4);
        expect(reloaded.colorSlot, 3);
        expect(reloaded.sleepMinutes, 60);
        expect(reloaded.rawBuffer[0x09], 0);
        expect(reloaded.rawBuffer[0x0A], 5);
        expect(reloaded.rawBuffer[0x38], 0xFF);
        expect(reloaded.rawBuffer[0x39], 0xFF);
        expect(reloaded.rawBuffer[0x3A + 2 * 4], 24);
        expect(reloaded.rawBuffer[0x3B + 2 * 4], (4 << 4) | 3);
        expect(reloaded.rawBuffer[0x7E], 0x5A);
        expect(reloaded.rawBuffer[0x7F], 0xA5);
      },
    );

    test(
      'setPerKeyRgb / getPerKeyRgb (0x02 / 0x42) transfers 378 planar bytes',
      () async {
        await proto.setPerKeyRgb({0: 0xDEADBEEF & 0xFFFFFF, 89: 0x123456});
        final raw = await proto.getPerKeyRgb();
        expect(raw.length, 378);
        expect(raw[0], 0xAD);
        expect(raw[126], 0xBE);
        expect(raw[252], 0xEF);
        expect(raw[89], 0x12);
        expect(raw[126 + 89], 0x34);
        expect(raw[252 + 89], 0x56);
      },
    );

    test(
      'setMatrixLayer / getMatrixLayer (0x01 / 0x41) transfers 512 bytes',
      () async {
        final layer = await proto.getMatrixLayer(2);
        final code = K743Protocol.encodeStandardKey(
          hidUsage: 0x04,
          modifierMask: 0x08,
        ); // LWin+A
        K743Protocol.writeMatrixEntry(layer, 9, code);
        await proto.setMatrixLayer(2, layer);

        final reloaded = await proto.getMatrixLayer(2);
        expect(
          K743Layout.describeKeycode4(
            K743Protocol.readMatrixEntry(reloaded, 9),
          ),
          'LWin+A',
        );
        expect(reloaded.sublist(508, 512), [0x00, 0x00, 0x5A, 0xA5]);
      },
    );

    test(
      'uploadScreenAnimation throws UnsupportedError on 2.4GHz wireless',
      () async {
        final frame = Uint8List(K743Constants.screenFrameBytes);
        expect(
          () => proto.uploadScreenAnimation([frame], delayMs: 80),
          throwsUnsupportedError,
        );
      },
    );

    test(
      'calibrateRgb24 & buildCalibratedRgbTable scale channels and write 5A A5',
      () async {
        final cal = K743Protocol.calibrateRgb24(
          0xFFFFFF,
          rGain: 0.84,
          gGain: 1.0,
          bGain: 0.96,
        );
        expect((cal >> 16) & 0xFF, (255 * 0.84).round());
        expect((cal >> 8) & 0xFF, 255);
        expect(cal & 0xFF, (255 * 0.96).round());

        final table = K743Protocol.buildCalibratedRgbTable(
          [
            0xFF0000,
            0x00FF00,
            0x0000FF,
            0xFFFFFF,
            0xFFFFFF,
            0xFFFFFF,
            0xFFFFFF,
          ],
          rGain: 0.84,
          gGain: 1.0,
          bGain: 0.96,
        );
        expect(table.length, 512);
        expect(table[0x1FE], 0x5A);
        expect(table[0x1FF], 0xA5);

        await proto.setRgbTable(table);
        final readBack = await proto.getRgbTable();
        expect(readBack[0], (255 * 0.84).round());
        expect(readBack[1], 0);
        expect(readBack[2], 0);
        expect(readBack[0x1FE], 0x5A);
        expect(readBack[0x1FF], 0xA5);
      },
    );

    test(
      'factoryReset restores 2.4GHz simulator defaults via cmd 0x06',
      () async {
        final led = await proto.getLedConfig();
        led.hwMode = 1;
        await proto.setLedConfig(led);

        await proto.factoryReset();
        final reloaded = await proto.getLedConfig();
        expect(reloaded.hwMode, 10);
      },
    );
  });

  group('K743Protocol Resilience & Error Paths', () {
    test(
      'getLedConfig retries invalid magic footer and succeeds on valid reply',
      () async {
        final flaky = _FlakyTransport(invalidLedMagicCount: 2);
        addTearDown(flaky.dispose);
        await flaky.connect();
        final proto = K743Protocol(flaky, ioDelay: Duration.zero);

        final led = await proto.getLedConfig();
        expect(led.rawBuffer[0x7E], K743Constants.magicByte0);
        expect(led.rawBuffer[0x7F], K743Constants.magicByte1);
      },
    );

    test(
      'getLedConfig throws after 5 consecutive invalid magic footers',
      () async {
        final broken = _FlakyTransport(invalidLedMagicCount: 10);
        addTearDown(broken.dispose);
        await broken.connect();
        final proto = K743Protocol(broken, ioDelay: Duration.zero);

        await expectLater(proto.getLedConfig(), throwsStateError);
      },
    );

    test(
      'feature report send retries up to 3 attempts before failing',
      () async {
        final flaky = _FlakyTransport(failFeatureSendCount: 2);
        addTearDown(flaky.dispose);
        await flaky.connect();
        final proto = K743Protocol(flaky, ioDelay: Duration.zero);

        await proto.syncClock(DateTime(2026, 12, 17, 10, 0, 0));
        expect(flaky.featureSendAttempts, 3);

        final dead = _FlakyTransport(failFeatureSendCount: 5);
        addTearDown(dead.dispose);
        await dead.connect();
        final deadProto = K743Protocol(dead, ioDelay: Duration.zero);
        await expectLater(
          deadProto.syncClock(DateTime(2026, 12, 17, 10, 0, 0)),
          throwsStateError,
        );
        expect(dead.featureSendAttempts, 3);
      },
    );

    test('2.4GHz read recovers from NACK and handles closed input stream safely', () async {
      final flaky = _FlakyTransport(
        simulateWireless24g: true,
        nackFirstWirelessRead: true,
      );
      addTearDown(flaky.dispose);
      await flaky.connect();
      final proto = K743Protocol(
        flaky,
        ioDelay: Duration.zero,
        wirelessAckTimeout: const Duration(milliseconds: 80),
      );

      expect(await proto.verifyPassword(), isTrue);

      // Closing transport mid-transfer should not leave unhandled stream errors
      final closing = _FlakyTransport(
        simulateWireless24g: true,
        closeStreamOnSendOutput: true,
      );
      addTearDown(closing.dispose);
      await closing.connect();
      final closingProto = K743Protocol(
        closing,
        ioDelay: Duration.zero,
        wirelessAckTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        closingProto.syncClock(DateTime(2026, 12, 17, 10, 0, 0)),
        throwsStateError,
      );
    });
  });
}

class _FlakyTransport extends MockK743Transport {
  _FlakyTransport({
    super.simulateWireless24g,
    this.invalidLedMagicCount = 0,
    this.failFeatureSendCount = 0,
    this.nackFirstWirelessRead = false,
    this.closeStreamOnSendOutput = false,
  });

  int invalidLedMagicCount;
  int failFeatureSendCount;
  bool nackFirstWirelessRead;
  bool closeStreamOnSendOutput;
  int featureSendAttempts = 0;

  @override
  Future<void> sendFeatureReport(int reportId, Uint8List fullReport520) async {
    featureSendAttempts++;
    if (failFeatureSendCount > 0) {
      failFeatureSendCount--;
      throw StateError('Transient feature send error');
    }
    await super.sendFeatureReport(reportId, fullReport520);
  }

  @override
  Future<Uint8List> receiveFeatureReport(int reportId) async {
    final res = await super.receiveFeatureReport(reportId);
    if (invalidLedMagicCount > 0 && res[1] == (K743Constants.cmdLed | 0x80)) {
      invalidLedMagicCount--;
      res[8 + 0x7E] = 0x00;
      res[8 + 0x7F] = 0x00;
    }
    return res;
  }

  @override
  Future<void> sendOutputReport(int reportId, Uint8List fullReport) async {
    if (closeStreamOnSendOutput) {
      dispose();
      return;
    }
    if (nackFirstWirelessRead) {
      nackFirstWirelessRead = false;
      final bad = Uint8List.fromList(fullReport);
      bad[19] ^= 0xFF; // corrupt checksum so simulator emits 2.4G NACK
      await super.sendOutputReport(reportId, bad);
      return;
    }
    await super.sendOutputReport(reportId, fullReport);
  }
}
