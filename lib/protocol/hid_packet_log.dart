import 'dart:typed_data';

enum HidPacketDirection { tx, rx }

enum HidPacketKind { feature, output, input, info }

/// Timestamped entry recorded by a [K743Transport] for the Packet Inspector tab.
class HidPacketLogEntry {
  HidPacketLogEntry({
    required this.timestamp,
    required this.direction,
    required this.kind,
    required this.reportId,
    required this.bytes,
    required this.summary,
  });

  final DateTime timestamp;
  final HidPacketDirection direction;
  final HidPacketKind kind;
  final int reportId;
  final Uint8List bytes;
  final String summary;

  String get hexPreview {
    final limit = bytes.length > 32 ? 32 : bytes.length;
    final hex = bytes
        .sublist(0, limit)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return bytes.length > limit ? '$hex ... (${bytes.length}B)' : hex;
  }

  String get fullHex => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');
}

/// Shared bounded ring-buffer logger for HID packets.
class HidPacketLogBuffer {
  HidPacketLogBuffer({this.maxEntries = 300});

  final int maxEntries;
  final List<HidPacketLogEntry> _entries = [];

  List<HidPacketLogEntry> get entries => List.unmodifiable(_entries);

  void add(HidPacketLogEntry entry) {
    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
  }

  void clear() => _entries.clear();
}
