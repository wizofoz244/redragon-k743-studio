import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../protocol/hid_packet_log.dart';
import '../../state/studio_controller.dart';

class PacketInspectorTab extends StatefulWidget {
  const PacketInspectorTab({super.key, required this.controller});
  final StudioController controller;

  @override
  State<PacketInspectorTab> createState() => _PacketInspectorTabState();
}

class _PacketInspectorTabState extends State<PacketInspectorTab> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final entries = widget.controller.packetLogs
        .where((e) {
          if (_filter == 'tx') return e.direction == HidPacketDirection.tx;
          if (_filter == 'rx') return e.direction == HidPacketDirection.rx;
          return true;
        })
        .toList()
        .reversed
        .toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Live HID Packet Inspector',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('All')),
                  ButtonSegment(value: 'tx', label: Text('TX')),
                  ButtonSegment(value: 'rx', label: Text('RX')),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
              OutlinedButton.icon(
                onPressed: entries.isEmpty
                    ? null
                    : () async {
                        final text = entries
                            .map(
                              (e) =>
                                  '${e.timestamp.toIso8601String()} ${e.direction.name.toUpperCase()} ${e.summary} | ${e.hexPreview}',
                            )
                            .join('\n');
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied packet log to clipboard.'),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.copy),
                label: const Text('Copy Log'),
              ),
              OutlinedButton.icon(
                onPressed: entries.isEmpty
                    ? null
                    : widget.controller.clearPacketLogs,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Card(
              child: entries.isEmpty
                  ? const Center(
                      child: Text(
                        'No HID packets logged yet. Connect your keyboard or enable Simulator Mode.',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(10),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Colors.white12),
                      itemBuilder: (context, idx) {
                        final e = entries[idx];
                        final isTx = e.direction == HidPacketDirection.tx;
                        final badgeColor = e.kind == HidPacketKind.info
                            ? Colors.amber
                            : (isTx
                                  ? const Color(0xFF64B5F6)
                                  : const Color(0xFF26C6DA));
                        final kindLabel = e.kind == HidPacketKind.info
                            ? 'INFO'
                            : '${e.direction.name.toUpperCase()} ${switch (e.kind) {
                                HidPacketKind.feature => 'FEAT',
                                HidPacketKind.output => 'OUT',
                                HidPacketKind.input => 'IN',
                                HidPacketKind.info => 'INFO',
                              }}';

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                constraints: const BoxConstraints(minWidth: 68),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: badgeColor.withValues(alpha: 0.6),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  kindLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: badgeColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      e.summary,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    if (e.bytes.isNotEmpty)
                                      Text(
                                        e.hexPreview,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: Colors.white70,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
