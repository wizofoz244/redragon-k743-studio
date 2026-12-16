/// Physical layout, matrix indices, default keycodes, and LED effects from KB.ini.
class K743KeyDef {
  const K743KeyDef({
    required this.keyNum,
    required this.label,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.matrixIndex,
    required this.defaultHidUsage,
    this.isWheel = false,
    this.fn1Summary,
  });

  final int keyNum; // 1..85
  final String label;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final int matrixIndex;
  final int defaultHidUsage;
  final bool isWheel;
  final String? fn1Summary;

  double get width => x2 - x1;
  double get height => y2 - y1;
}

class K743LedMode {
  const K743LedMode({
    required this.uiIndex,
    required this.hwMode,
    required this.name,
    required this.hasSpeed,
    required this.hasBrightness,
    required this.hasDirection,
    required this.hasRandom,
    required this.hasColor,
  });

  final int uiIndex;
  final int hwMode;
  final String name;
  final bool hasSpeed;
  final bool hasBrightness;
  final bool hasDirection;
  final bool hasRandom;
  final bool hasColor;
}

class K743HidOption {
  const K743HidOption({
    required this.label,
    required this.usage,
    this.isMedia = false,
    this.isFn = false,
    this.fnIndex = 0,
  });

  final String label;
  final int usage;
  final bool isMedia;
  final bool isFn;
  final int fnIndex;
}

class K743Layout {
  K743Layout._();

  static const double canvasWidth = 745;
  static const double canvasHeight = 280;

  static const List<String> layerNames = ['Base', 'FN1', 'FN2', 'Tap'];

  /// All 19 hardware LED modes (LedOpt1..LedOpt19 in KB.ini + official en.xml tc_kb_led* names).
  static const List<K743LedMode> ledModes = [
    K743LedMode(uiIndex: 1, hwMode: 1, name: 'Fixed On', hasSpeed: false, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 2, hwMode: 3, name: 'Respire', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 3, hwMode: 2, name: 'Rainbow', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: false, hasColor: false),
    K743LedMode(uiIndex: 4, hwMode: 19, name: 'Flash Away', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 5, hwMode: 15, name: 'Raindrops', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 6, hwMode: 13, name: 'Rainbow Wheel', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 7, hwMode: 20, name: 'Ripples Shining', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 8, hwMode: 16, name: 'Stars Twinkle', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 9, hwMode: 18, name: 'Shadow Disappear', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 10, hwMode: 5, name: 'Retro Snake', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 11, hwMode: 7, name: 'Neon Stream', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 12, hwMode: 17, name: 'Reaction', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 13, hwMode: 12, name: 'Sine Wave', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 14, hwMode: 8, name: 'Retinue Scanning', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 15, hwMode: 28, name: 'Rotating Windmill', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: false, hasColor: false),
    K743LedMode(uiIndex: 16, hwMode: 30, name: 'Colorful Waterfall', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: false, hasColor: false),
    K743LedMode(uiIndex: 17, hwMode: 14, name: 'Blossoming', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: false, hasColor: false),
    K743LedMode(uiIndex: 18, hwMode: 29, name: 'Rotating Storm', hasSpeed: true, hasBrightness: true, hasDirection: false, hasRandom: true, hasColor: true),
    K743LedMode(uiIndex: 19, hwMode: 0, name: 'OFF', hasSpeed: false, hasBrightness: false, hasDirection: false, hasRandom: false, hasColor: false),
  ];

  static K743LedMode? modeByHwId(int hwMode) {
    for (final m in ledModes) {
      if (m.hwMode == hwMode) return m;
    }
    return null;
  }

  /// All 85 keys (K1..K84 + K85 rotary wheel) transcribed from KB.ini.
  static const List<K743KeyDef> keys = [
    // Row 1 (Function Row)
    K743KeyDef(keyNum: 1, label: 'Esc', x1: 29, y1: 28, x2: 55, y2: 56, matrixIndex: 0, defaultHidUsage: 0x29, fn1Summary: 'Factory Reset'),
    K743KeyDef(keyNum: 2, label: 'F1', x1: 105, y1: 28, x2: 131, y2: 56, matrixIndex: 12, defaultHidUsage: 0x3A, fn1Summary: 'Screen Bright -'),
    K743KeyDef(keyNum: 3, label: 'F2', x1: 143, y1: 28, x2: 169, y2: 56, matrixIndex: 18, defaultHidUsage: 0x3B, fn1Summary: 'Screen Bright +'),
    K743KeyDef(keyNum: 4, label: 'F3', x1: 181, y1: 28, x2: 207, y2: 56, matrixIndex: 24, defaultHidUsage: 0x3C, fn1Summary: 'Task View'),
    K743KeyDef(keyNum: 5, label: 'F4', x1: 219, y1: 28, x2: 245, y2: 56, matrixIndex: 30, defaultHidUsage: 0x3D, fn1Summary: 'Home'),
    K743KeyDef(keyNum: 6, label: 'F5', x1: 276, y1: 28, x2: 302, y2: 56, matrixIndex: 36, defaultHidUsage: 0x3E, fn1Summary: 'Explorer'),
    K743KeyDef(keyNum: 7, label: 'F6', x1: 314, y1: 28, x2: 340, y2: 56, matrixIndex: 42, defaultHidUsage: 0x3F, fn1Summary: 'Search'),
    K743KeyDef(keyNum: 8, label: 'F7', x1: 352, y1: 28, x2: 378, y2: 56, matrixIndex: 48, defaultHidUsage: 0x40, fn1Summary: 'Prev Track'),
    K743KeyDef(keyNum: 9, label: 'F8', x1: 390, y1: 28, x2: 416, y2: 56, matrixIndex: 54, defaultHidUsage: 0x41, fn1Summary: 'Play / Pause'),
    K743KeyDef(keyNum: 10, label: 'F9', x1: 447, y1: 28, x2: 473, y2: 56, matrixIndex: 60, defaultHidUsage: 0x42, fn1Summary: 'Next Track'),
    K743KeyDef(keyNum: 11, label: 'F10', x1: 485, y1: 28, x2: 511, y2: 56, matrixIndex: 66, defaultHidUsage: 0x43, fn1Summary: 'Mute'),
    K743KeyDef(keyNum: 12, label: 'F11', x1: 522, y1: 28, x2: 548, y2: 56, matrixIndex: 72, defaultHidUsage: 0x44, fn1Summary: 'Volume -'),
    K743KeyDef(keyNum: 13, label: 'F12', x1: 560, y1: 28, x2: 586, y2: 56, matrixIndex: 78, defaultHidUsage: 0x45, fn1Summary: 'Volume +'),

    // Row 2 (Number Row)
    K743KeyDef(keyNum: 14, label: '`', x1: 29, y1: 72, x2: 55, y2: 100, matrixIndex: 1, defaultHidUsage: 0x35),
    K743KeyDef(keyNum: 15, label: '1', x1: 67, y1: 72, x2: 93, y2: 100, matrixIndex: 7, defaultHidUsage: 0x1E, fn1Summary: 'BT 1'),
    K743KeyDef(keyNum: 16, label: '2', x1: 105, y1: 72, x2: 131, y2: 100, matrixIndex: 13, defaultHidUsage: 0x1F, fn1Summary: 'BT 2'),
    K743KeyDef(keyNum: 17, label: '3', x1: 143, y1: 72, x2: 169, y2: 100, matrixIndex: 19, defaultHidUsage: 0x20, fn1Summary: 'BT 3'),
    K743KeyDef(keyNum: 18, label: '4', x1: 181, y1: 72, x2: 207, y2: 100, matrixIndex: 25, defaultHidUsage: 0x21, fn1Summary: '2.4G'),
    K743KeyDef(keyNum: 19, label: '5', x1: 219, y1: 72, x2: 245, y2: 100, matrixIndex: 31, defaultHidUsage: 0x22),
    K743KeyDef(keyNum: 20, label: '6', x1: 257, y1: 72, x2: 283, y2: 100, matrixIndex: 37, defaultHidUsage: 0x23),
    K743KeyDef(keyNum: 21, label: '7', x1: 295, y1: 72, x2: 321, y2: 100, matrixIndex: 43, defaultHidUsage: 0x24),
    K743KeyDef(keyNum: 22, label: '8', x1: 333, y1: 72, x2: 359, y2: 100, matrixIndex: 49, defaultHidUsage: 0x25),
    K743KeyDef(keyNum: 23, label: '9', x1: 371, y1: 72, x2: 397, y2: 100, matrixIndex: 55, defaultHidUsage: 0x26),
    K743KeyDef(keyNum: 24, label: '0', x1: 409, y1: 72, x2: 435, y2: 100, matrixIndex: 61, defaultHidUsage: 0x27),
    K743KeyDef(keyNum: 25, label: '-', x1: 447, y1: 72, x2: 473, y2: 100, matrixIndex: 67, defaultHidUsage: 0x2D),
    K743KeyDef(keyNum: 26, label: '=', x1: 485, y1: 72, x2: 511, y2: 100, matrixIndex: 73, defaultHidUsage: 0x2E),
    K743KeyDef(keyNum: 27, label: 'Bksp', x1: 524, y1: 72, x2: 586, y2: 100, matrixIndex: 79, defaultHidUsage: 0x2A, fn1Summary: 'LED On/Off'),
    K743KeyDef(keyNum: 28, label: 'Ins', x1: 614, y1: 72, x2: 640, y2: 100, matrixIndex: 85, defaultHidUsage: 0x49, fn1Summary: 'LED Mode'),
    K743KeyDef(keyNum: 29, label: 'Home', x1: 652, y1: 72, x2: 678, y2: 100, matrixIndex: 91, defaultHidUsage: 0x4A, fn1Summary: 'Screen Mode'),
    K743KeyDef(keyNum: 30, label: 'PgUp', x1: 690, y1: 72, x2: 716, y2: 100, matrixIndex: 97, defaultHidUsage: 0x4B, fn1Summary: 'Dir'),

    // Row 3 (QWERTY)
    K743KeyDef(keyNum: 31, label: 'Tab', x1: 30, y1: 109, x2: 74, y2: 137, matrixIndex: 2, defaultHidUsage: 0x2B),
    K743KeyDef(keyNum: 32, label: 'Q', x1: 86, y1: 109, x2: 112, y2: 137, matrixIndex: 8, defaultHidUsage: 0x14),
    K743KeyDef(keyNum: 33, label: 'W', x1: 124, y1: 109, x2: 150, y2: 137, matrixIndex: 14, defaultHidUsage: 0x1A),
    K743KeyDef(keyNum: 34, label: 'E', x1: 162, y1: 109, x2: 188, y2: 137, matrixIndex: 20, defaultHidUsage: 0x08),
    K743KeyDef(keyNum: 35, label: 'R', x1: 200, y1: 109, x2: 226, y2: 137, matrixIndex: 26, defaultHidUsage: 0x15),
    K743KeyDef(keyNum: 36, label: 'T', x1: 238, y1: 109, x2: 264, y2: 137, matrixIndex: 32, defaultHidUsage: 0x17),
    K743KeyDef(keyNum: 37, label: 'Y', x1: 276, y1: 109, x2: 302, y2: 137, matrixIndex: 38, defaultHidUsage: 0x1C),
    K743KeyDef(keyNum: 38, label: 'U', x1: 314, y1: 109, x2: 340, y2: 137, matrixIndex: 44, defaultHidUsage: 0x18),
    K743KeyDef(keyNum: 39, label: 'I', x1: 352, y1: 109, x2: 378, y2: 137, matrixIndex: 50, defaultHidUsage: 0x0C),
    K743KeyDef(keyNum: 40, label: 'O', x1: 390, y1: 109, x2: 416, y2: 137, matrixIndex: 56, defaultHidUsage: 0x12),
    K743KeyDef(keyNum: 41, label: 'P', x1: 428, y1: 109, x2: 454, y2: 137, matrixIndex: 62, defaultHidUsage: 0x13),
    K743KeyDef(keyNum: 42, label: '[', x1: 466, y1: 109, x2: 492, y2: 137, matrixIndex: 68, defaultHidUsage: 0x2F),
    K743KeyDef(keyNum: 43, label: ']', x1: 504, y1: 109, x2: 530, y2: 137, matrixIndex: 74, defaultHidUsage: 0x30),
    K743KeyDef(keyNum: 44, label: '\\', x1: 542, y1: 109, x2: 586, y2: 137, matrixIndex: 80, defaultHidUsage: 0x31),
    K743KeyDef(keyNum: 45, label: 'Del', x1: 614, y1: 109, x2: 640, y2: 137, matrixIndex: 86, defaultHidUsage: 0x4C, fn1Summary: 'LED Color'),
    K743KeyDef(keyNum: 46, label: 'End', x1: 652, y1: 109, x2: 678, y2: 137, matrixIndex: 92, defaultHidUsage: 0x4D),
    K743KeyDef(keyNum: 47, label: 'PgDn', x1: 690, y1: 109, x2: 716, y2: 137, matrixIndex: 98, defaultHidUsage: 0x4E, fn1Summary: 'Screen Color'),

    // Row 4 (Home Row)
    K743KeyDef(keyNum: 48, label: 'Caps', x1: 29, y1: 148, x2: 83, y2: 176, matrixIndex: 3, defaultHidUsage: 0x39, fn1Summary: 'Mac/Win'),
    K743KeyDef(keyNum: 49, label: 'A', x1: 96, y1: 148, x2: 122, y2: 176, matrixIndex: 9, defaultHidUsage: 0x04),
    K743KeyDef(keyNum: 50, label: 'S', x1: 134, y1: 148, x2: 160, y2: 176, matrixIndex: 15, defaultHidUsage: 0x16),
    K743KeyDef(keyNum: 51, label: 'D', x1: 172, y1: 148, x2: 198, y2: 176, matrixIndex: 21, defaultHidUsage: 0x07),
    K743KeyDef(keyNum: 52, label: 'F', x1: 210, y1: 148, x2: 236, y2: 176, matrixIndex: 27, defaultHidUsage: 0x09),
    K743KeyDef(keyNum: 53, label: 'G', x1: 248, y1: 148, x2: 274, y2: 176, matrixIndex: 33, defaultHidUsage: 0x0A, fn1Summary: 'Game Mode'),
    K743KeyDef(keyNum: 54, label: 'H', x1: 286, y1: 148, x2: 312, y2: 176, matrixIndex: 39, defaultHidUsage: 0x0B),
    K743KeyDef(keyNum: 55, label: 'J', x1: 324, y1: 148, x2: 350, y2: 176, matrixIndex: 45, defaultHidUsage: 0x0D),
    K743KeyDef(keyNum: 56, label: 'K', x1: 362, y1: 148, x2: 388, y2: 176, matrixIndex: 51, defaultHidUsage: 0x0E),
    K743KeyDef(keyNum: 57, label: 'L', x1: 400, y1: 148, x2: 426, y2: 176, matrixIndex: 57, defaultHidUsage: 0x0F),
    K743KeyDef(keyNum: 58, label: ';', x1: 437, y1: 148, x2: 463, y2: 176, matrixIndex: 63, defaultHidUsage: 0x33),
    K743KeyDef(keyNum: 59, label: '\'', x1: 475, y1: 148, x2: 501, y2: 176, matrixIndex: 69, defaultHidUsage: 0x34),
    K743KeyDef(keyNum: 60, label: 'Enter', x1: 514, y1: 148, x2: 586, y2: 176, matrixIndex: 81, defaultHidUsage: 0x28),

    // Row 5 (Shift Row)
    K743KeyDef(keyNum: 61, label: 'LShift', x1: 29, y1: 185, x2: 102, y2: 213, matrixIndex: 4, defaultHidUsage: 0xE1),
    K743KeyDef(keyNum: 62, label: 'Z', x1: 114, y1: 185, x2: 140, y2: 213, matrixIndex: 16, defaultHidUsage: 0x1D),
    K743KeyDef(keyNum: 63, label: 'X', x1: 152, y1: 185, x2: 178, y2: 213, matrixIndex: 22, defaultHidUsage: 0x1B),
    K743KeyDef(keyNum: 64, label: 'C', x1: 190, y1: 185, x2: 216, y2: 213, matrixIndex: 28, defaultHidUsage: 0x06),
    K743KeyDef(keyNum: 65, label: 'V', x1: 228, y1: 185, x2: 254, y2: 213, matrixIndex: 34, defaultHidUsage: 0x19),
    K743KeyDef(keyNum: 66, label: 'B', x1: 266, y1: 185, x2: 292, y2: 213, matrixIndex: 40, defaultHidUsage: 0x05),
    K743KeyDef(keyNum: 67, label: 'N', x1: 304, y1: 185, x2: 330, y2: 213, matrixIndex: 46, defaultHidUsage: 0x11),
    K743KeyDef(keyNum: 68, label: 'M', x1: 342, y1: 185, x2: 368, y2: 213, matrixIndex: 52, defaultHidUsage: 0x10),
    K743KeyDef(keyNum: 69, label: ',', x1: 380, y1: 185, x2: 406, y2: 213, matrixIndex: 58, defaultHidUsage: 0x36),
    K743KeyDef(keyNum: 70, label: '.', x1: 418, y1: 185, x2: 444, y2: 213, matrixIndex: 64, defaultHidUsage: 0x37),
    K743KeyDef(keyNum: 71, label: '/', x1: 456, y1: 185, x2: 482, y2: 213, matrixIndex: 70, defaultHidUsage: 0x38),
    K743KeyDef(keyNum: 72, label: 'RShift', x1: 495, y1: 185, x2: 586, y2: 213, matrixIndex: 82, defaultHidUsage: 0xE5),
    K743KeyDef(keyNum: 73, label: 'Up', x1: 652, y1: 186, x2: 678, y2: 214, matrixIndex: 94, defaultHidUsage: 0x52, fn1Summary: 'Bright +'),

    // Row 6 (Bottom Row)
    K743KeyDef(keyNum: 74, label: 'LCtrl', x1: 30, y1: 223, x2: 64, y2: 251, matrixIndex: 5, defaultHidUsage: 0xE0),
    K743KeyDef(keyNum: 75, label: 'LWin', x1: 77, y1: 223, x2: 111, y2: 251, matrixIndex: 11, defaultHidUsage: 0xE3, fn1Summary: 'Win Lock'),
    K743KeyDef(keyNum: 76, label: 'LAlt', x1: 125, y1: 223, x2: 159, y2: 251, matrixIndex: 17, defaultHidUsage: 0xE2),
    K743KeyDef(keyNum: 77, label: 'Space', x1: 172, y1: 223, x2: 397, y2: 251, matrixIndex: 35, defaultHidUsage: 0x2C),
    K743KeyDef(keyNum: 78, label: 'RAlt', x1: 410, y1: 223, x2: 444, y2: 251, matrixIndex: 65, defaultHidUsage: 0xE6),
    K743KeyDef(keyNum: 79, label: 'FN', x1: 457, y1: 223, x2: 491, y2: 251, matrixIndex: 71, defaultHidUsage: 0x00, fn1Summary: 'Layer'),
    K743KeyDef(keyNum: 80, label: 'App', x1: 504, y1: 223, x2: 538, y2: 251, matrixIndex: 77, defaultHidUsage: 0x65, fn1Summary: 'Screen On/Off'),
    K743KeyDef(keyNum: 81, label: 'RCtrl', x1: 551, y1: 223, x2: 585, y2: 251, matrixIndex: 83, defaultHidUsage: 0xE4),
    K743KeyDef(keyNum: 82, label: 'Left', x1: 614, y1: 224, x2: 640, y2: 252, matrixIndex: 89, defaultHidUsage: 0x50, fn1Summary: 'Speed -'),
    K743KeyDef(keyNum: 83, label: 'Down', x1: 652, y1: 224, x2: 678, y2: 252, matrixIndex: 95, defaultHidUsage: 0x51, fn1Summary: 'Bright -'),
    K743KeyDef(keyNum: 84, label: 'Right', x1: 690, y1: 224, x2: 716, y2: 252, matrixIndex: 101, defaultHidUsage: 0x4F, fn1Summary: 'Speed +'),

    // Rotary Knob (K85 in KB.ini sits at 0,0,0,0 -> placed at top-right TFT/knob bezel)
    K743KeyDef(keyNum: 85, label: 'Knob', x1: 658, y1: 22, x2: 716, y2: 58, matrixIndex: 96, defaultHidUsage: 0x00, isWheel: true, fn1Summary: 'Knob Press'),
  ];

  static const List<K743HidOption> commonBindings = [
    K743HidOption(label: 'A', usage: 0x04),
    K743HidOption(label: 'B', usage: 0x05),
    K743HidOption(label: 'C', usage: 0x06),
    K743HidOption(label: 'D', usage: 0x07),
    K743HidOption(label: 'E', usage: 0x08),
    K743HidOption(label: 'F', usage: 0x09),
    K743HidOption(label: 'G', usage: 0x0A),
    K743HidOption(label: 'H', usage: 0x0B),
    K743HidOption(label: 'I', usage: 0x0C),
    K743HidOption(label: 'J', usage: 0x0D),
    K743HidOption(label: 'K', usage: 0x0E),
    K743HidOption(label: 'L', usage: 0x0F),
    K743HidOption(label: 'M', usage: 0x10),
    K743HidOption(label: 'N', usage: 0x11),
    K743HidOption(label: 'O', usage: 0x12),
    K743HidOption(label: 'P', usage: 0x13),
    K743HidOption(label: 'Q', usage: 0x14),
    K743HidOption(label: 'R', usage: 0x15),
    K743HidOption(label: 'S', usage: 0x16),
    K743HidOption(label: 'T', usage: 0x17),
    K743HidOption(label: 'U', usage: 0x18),
    K743HidOption(label: 'V', usage: 0x19),
    K743HidOption(label: 'W', usage: 0x1A),
    K743HidOption(label: 'X', usage: 0x1B),
    K743HidOption(label: 'Y', usage: 0x1C),
    K743HidOption(label: 'Z', usage: 0x1D),
    K743HidOption(label: '1', usage: 0x1E),
    K743HidOption(label: '2', usage: 0x1F),
    K743HidOption(label: '3', usage: 0x20),
    K743HidOption(label: '4', usage: 0x21),
    K743KeyHidOptionSpace.space,
    K743HidOption(label: 'Enter', usage: 0x28),
    K743HidOption(label: 'Esc', usage: 0x29),
    K743HidOption(label: 'Backspace', usage: 0x2A),
    K743HidOption(label: 'Tab', usage: 0x2B),
    K743HidOption(label: 'Caps Lock', usage: 0x39),
    K743HidOption(label: 'F1', usage: 0x3A),
    K743HidOption(label: 'F2', usage: 0x3B),
    K743HidOption(label: 'F3', usage: 0x3C),
    K743HidOption(label: 'F4', usage: 0x3D),
    K743HidOption(label: 'F5', usage: 0x3E),
    K743HidOption(label: 'F6', usage: 0x3F),
    K743HidOption(label: 'F7', usage: 0x40),
    K743HidOption(label: 'F8', usage: 0x41),
    K743HidOption(label: 'F9', usage: 0x42),
    K743HidOption(label: 'F10', usage: 0x43),
    K743HidOption(label: 'F11', usage: 0x44),
    K743HidOption(label: 'F12', usage: 0x45),
    K743HidOption(label: 'F13', usage: 0x68),
    K743HidOption(label: 'F14', usage: 0x69),
    K743HidOption(label: 'F15', usage: 0x6A),
    K743HidOption(label: 'Insert', usage: 0x49),
    K743HidOption(label: 'Home', usage: 0x4A),
    K743HidOption(label: 'Page Up', usage: 0x4B),
    K743HidOption(label: 'Delete', usage: 0x4C),
    K743HidOption(label: 'End', usage: 0x4D),
    K743HidOption(label: 'Page Down', usage: 0x4E),
    K743HidOption(label: 'Right', usage: 0x4F),
    K743HidOption(label: 'Left', usage: 0x50),
    K743HidOption(label: 'Down', usage: 0x51),
    K743HidOption(label: 'Up', usage: 0x52),
    K743HidOption(label: 'LCtrl', usage: 0xE0),
    K743HidOption(label: 'LShift', usage: 0xE1),
    K743HidOption(label: 'LAlt', usage: 0xE2),
    K743HidOption(label: 'LWin / Cmd', usage: 0xE3),
    K743HidOption(label: 'RCtrl', usage: 0xE4),
    K743HidOption(label: 'RShift', usage: 0xE5),
    K743HidOption(label: 'RAlt', usage: 0xE6),
    K743HidOption(label: 'Media: Mute', usage: 0x00E2, isMedia: true),
    K743HidOption(label: 'Media: Vol -', usage: 0x00EA, isMedia: true),
    K743HidOption(label: 'Media: Vol +', usage: 0x00E9, isMedia: true),
    K743HidOption(label: 'Media: Play/Pause', usage: 0x00CD, isMedia: true),
    K743HidOption(label: 'Media: Next', usage: 0x00B5, isMedia: true),
    K743HidOption(label: 'Media: Prev', usage: 0x00B6, isMedia: true),
    K743HidOption(label: 'Layer: FN1', usage: 0, isFn: true, fnIndex: 0),
    K743HidOption(label: 'Layer: FN2', usage: 1, isFn: true, fnIndex: 1),
  ];

  static String describeKeycode4(int raw32) {
    final b0 = raw32 & 0xFF;
    final b1 = (raw32 >> 8) & 0xFF;
    final b2 = (raw32 >> 16) & 0xFF;
    final b3 = (raw32 >> 24) & 0xFF;

    if (raw32 == 0) return 'Unset';
    if (b0 == 0x0D) return b1 == 0 ? 'FN1' : 'FN2';
    if (b0 == 0x02) {
      final media = (b2 << 8) | b3;
      switch (media) {
        case 0x00E2:
          return 'Mute';
        case 0x00EA:
          return 'Vol -';
        case 0x00E9:
          return 'Vol +';
        case 0x00CD:
          return 'Play/Pause';
        case 0x00B5:
          return 'Next';
        case 0x00B6:
          return 'Prev';
        default:
          return 'Media 0x${media.toRadixString(16).toUpperCase()}';
      }
    }
    if (b0 == 0x00) {
      final mods = <String>[];
      if ((b1 & 0x01) != 0) mods.add('LCtrl');
      if ((b1 & 0x02) != 0) mods.add('LShift');
      if ((b1 & 0x04) != 0) mods.add('LAlt');
      if ((b1 & 0x08) != 0) mods.add('LWin');
      if ((b1 & 0x10) != 0) mods.add('RCtrl');
      if ((b1 & 0x20) != 0) mods.add('RShift');
      if ((b1 & 0x40) != 0) mods.add('RAlt');
      if ((b1 & 0x80) != 0) mods.add('RWin');
      final keyName = hidUsageLabel(b3);
      return mods.isEmpty ? keyName : '${mods.join('+')}+$keyName';
    }
    return '0x${raw32.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  static String hidUsageLabel(int usage) {
    if (usage == 0) return 'None';
    for (final opt in commonBindings) {
      if (!opt.isMedia && !opt.isFn && opt.usage == usage) {
        return opt.label;
      }
    }
    for (final k in keys) {
      if (k.defaultHidUsage == usage && usage != 0) {
        return k.label;
      }
    }
    return 'HID 0x${usage.toRadixString(16).padLeft(2, '0').toUpperCase()}';
  }
}

class K743KeyHidOptionSpace {
  static const K743HidOption space = K743HidOption(label: 'Space', usage: 0x2C);
}
