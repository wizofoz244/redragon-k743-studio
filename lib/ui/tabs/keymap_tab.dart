import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_layout.dart';
import '../../protocol/k743_protocol.dart';
import '../../state/studio_controller.dart';
import '../widgets/keyboard_canvas.dart';

class KeymapTab extends StatefulWidget {
  const KeymapTab({super.key, required this.controller});
  final StudioController controller;

  @override
  State<KeymapTab> createState() => _KeymapTabState();
}

class _KeymapTabState extends State<KeymapTab> {
  int _selectedOptionIdx = 0;
  int _modMask = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final selectedKey = K743Layout.keys.firstWhere(
      (k) => k.keyNum == c.selectedKeyNum,
      orElse: () => K743Layout.keys.first,
    );
    final currentRaw = c.getKeyBinding(selectedKey.matrixIndex);
    final currentLabel = K743Layout.describeKeycode4(currentRaw);
    final rawHex = currentRaw.toRadixString(16).padLeft(8, '0').toUpperCase();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Active Layer:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < K743Layout.layerNames.length; i++)
                        ButtonSegment(
                          value: i,
                          label: Text(K743Layout.layerNames[i]),
                        ),
                    ],
                    selected: {c.activeLayer},
                    onSelectionChanged: (s) => c.setActiveLayer(s.first),
                  ),
                  FilledButton.icon(
                    onPressed: c.isConnected && !c.isIoBusy
                        ? () => _handleWriteLayer(context, c)
                        : null,
                    icon: const Icon(Icons.save),
                    label: Text(
                      'Write ${K743Layout.layerNames[c.activeLayer]} Layer',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 300,
            child: KeyboardCanvas(
              semanticLabel: 'Interactive keyboard keymap',
              selectedKeyNum: selectedKey.keyNum,
              onKeyTap: (k) => c.selectKey(k.keyNum),
              subtitleForKey: (k) {
                final raw = c.getKeyBinding(k.matrixIndex);
                if (raw == 0 && c.activeLayer == 1 && k.fn1Summary != null) {
                  return k.fn1Summary;
                }
                return K743Layout.describeKeycode4(raw);
              },
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Key Inspector · K${selectedKey.keyNum} "${selectedKey.label}" (Matrix #${selectedKey.matrixIndex})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 20,
                    runSpacing: 8,
                    children: [
                      Text('Current Binding: $currentLabel'),
                      Text(
                        'Raw 4-Byte Entry: 0x$rawHex',
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      if (selectedKey.fn1Summary != null)
                        Text(
                          'Factory FN1 Note: ${selectedKey.fn1Summary}',
                          style: const TextStyle(color: Color(0xFF80CBC4)),
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text(
                    'Assign New Binding',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: Semantics(
                          label: 'Select key binding',
                          child: DropdownButton<int>(
                            isExpanded: true,
                            value: _selectedOptionIdx,
                            items: [
                              for (
                                var i = 0;
                                i < K743Layout.commonBindings.length;
                                i++
                              )
                                DropdownMenuItem(
                                  value: i,
                                  child: Text(
                                    K743Layout.commonBindings[i].label,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedOptionIdx = v);
                              }
                            },
                          ),
                        ),
                      ),
                      FilterChip(
                        label: const Text('LCtrl'),
                        selected: (_modMask & 0x01) != 0,
                        onSelected: (v) => setState(
                          () => _modMask = v
                              ? (_modMask | 0x01)
                              : (_modMask & ~0x01),
                        ),
                      ),
                      FilterChip(
                        label: const Text('LShift'),
                        selected: (_modMask & 0x02) != 0,
                        onSelected: (v) => setState(
                          () => _modMask = v
                              ? (_modMask | 0x02)
                              : (_modMask & ~0x02),
                        ),
                      ),
                      FilterChip(
                        label: const Text('LAlt'),
                        selected: (_modMask & 0x04) != 0,
                        onSelected: (v) => setState(
                          () => _modMask = v
                              ? (_modMask | 0x04)
                              : (_modMask & ~0x04),
                        ),
                      ),
                      FilterChip(
                        label: const Text('LWin / Cmd'),
                        selected: (_modMask & 0x08) != 0,
                        onSelected: (v) => setState(
                          () => _modMask = v
                              ? (_modMask | 0x08)
                              : (_modMask & ~0x08),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          final opt =
                              K743Layout.commonBindings[_selectedOptionIdx];
                          final encoded = opt.isFn
                              ? K743Protocol.encodeFnKey(opt.fnIndex)
                              : opt.isMedia
                              ? K743Protocol.encodeMediaKey(opt.usage)
                              : K743Protocol.encodeStandardKey(
                                  hidUsage: opt.usage,
                                  modifierMask: _modMask,
                                );
                          c.setKeyBindingLocal(
                            selectedKey.matrixIndex,
                            encoded,
                          );
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Stage Binding'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          c.setKeyBindingLocal(selectedKey.matrixIndex, 0);
                        },
                        child: const Text('Clear Key'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleWriteLayer(
    BuildContext context,
    StudioController controller,
  ) async {
    final layer = controller.activeLayer;
    if (controller.isMatrixLayerLoaded(layer)) {
      await controller.writeActiveLayerToDevice();
      return;
    }

    final layerName = K743Layout.layerNames[layer];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Overwrite Unread $layerName Layer?'),
        content: Text(
          'The $layerName layer has not been read from your keyboard yet. '
          'Writing now will overwrite all 128 key entries on this layer with the studio buffer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Overwrite Layer'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.writeActiveLayerToDevice(allowOverwriteUnread: true);
    }
  }
}
