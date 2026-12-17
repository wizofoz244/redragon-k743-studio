/// Hardware and protocol constants for the Redragon K743SP-PRO-RGB (Wired & 2.4GHz HID).
class K743Constants {
  K743Constants._();

  static const String appVersion = '1.0.0';
  static const String buildNumber = '6';
  static const int appBuildNumber = 6;
  static const String appVersionLabel = 'v$appVersion+$buildNumber';

  static const String modelName = 'Redragon K743-RGB-PRO';
  static const int firmwareId = 26;

  // USB Vendor and Product IDs
  static const int vendorId = 0x258A;
  static const int wiredProductId = 0x019D;
  static const int wirelessProductId = 0x0150;

  // Vendor HID Collection
  static const int hidUsagePage = 0xFF02;
  static const int hidUsagePrimary = 0x0002;
  static const int hidUsageSecondary = 0x0001;

  // HID Report dimensions (Wired USB HID: Report 0x09)
  static const int reportId = 0x09;
  static const int featureReportLength = 520; // 0x208 including Report ID
  static const int featureHeaderLength = 8;
  static const int featurePayloadMax = 512; // 0x200
  static const int inputReportLength = 8;

  // HID Report dimensions (2.4GHz Wireless HID: Report 0x13)
  static const int wirelessReportId = 0x13;
  static const int wirelessReportLength = 20; // 0x14 including Report ID
  static const int wirelessChunkMax = 14; // 0x0E payload bytes per packet

  // Expected 6-byte hardware identification sequence
  static const List<int> expectedPassword = [
    0x06,
    0x00,
    0x00,
    0x00,
    0x00,
    0x52,
  ];

  // Magic footer bytes
  static const int magicByte0 = 0x5A;
  static const int magicByte1 = 0xA5;

  // TFT Screen specs
  static const int screenWidth = 240;
  static const int screenHeight = 135;
  static const int screenFrameBytes = screenWidth * screenHeight * 2; // 64,800
  static const int screenMaxFrames = 80;
  static const int screenChunksPerFrame =
      (screenFrameBytes + featurePayloadMax - 1) ~/ featurePayloadMax; // 127

  // Wired Command IDs (Write; Read uses cmd | 0x80)
  static const int cmdPassword = 0x02;
  static const int cmdMatrix = 0x03;
  static const int cmdLed = 0x04;
  static const int cmdMacro = 0x05;
  static const int cmdGameRgb = 0x06;
  static const int cmdRealData = 0x08;
  static const int cmdLedRgbTab = 0x0A;
  static const int cmdScreenParam = 0x0B; // Clock / date / system telemetry
  static const int cmdScreenPage = 0x0C;
  static const int cmdGifParam = 0x0D;
  static const int cmdReset = 0x11;

  // 2.4GHz Wireless HID Command IDs (Write; Read uses cmd | 0x40, except 0x05/0x07)
  static const int cmd3632Matrix = 0x01;
  static const int cmd3632GameRgb = 0x02;
  static const int cmd3632Macro = 0x03;
  static const int cmd3632Led = 0x04;
  static const int cmd3632Password = 0x05;
  static const int cmd3632Reset = 0x06;
  static const int cmd3632Online = 0x07;
  static const int cmd3632LedRgbTab = 0x09;
  static const int cmd3632ScreenParam = 0x0B;

  // Input Report ACK identifiers
  static const int inputAckCmd = 0x0A;

  // Buffer lengths
  static const int ledConfigLength = 128; // 0x80
  static const int ledRgbTabLength =
      512; // 0x200 (420 bytes RGB + zero pad + 5A A5)
  static const int ledRgbTabDataLength = 420; // 20 modes * 7 slots * 3 bytes
  static const int gameRgbLength = 378; // 3 * 126 planar R/G/B
  static const int gameRgbPlaneLength = 126; // 0x7E
  static const int matrixLayerLength = 512; // 0x200 (128 * 4-byte entries)
  static const int matrixEntryCount = 128;
  static const int layerCount = 4;

  // Brightness & speed hardware lookup tables
  static const List<int> brightnessHwValues = [0, 4, 8, 16, 20, 24];
  static const List<int> speedHwValues = [0, 1, 2, 3, 4];
  static const List<int> sleepMinutePresets = [0, 1, 3, 5, 10, 30, 60, 180];

  // Key layout dimensions
  static const int keyCount = 85;
  static const int maxMatrixIndex = 125;
}
