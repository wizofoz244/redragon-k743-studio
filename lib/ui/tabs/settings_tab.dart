import 'package:material_ui/material_ui.dart';

import '../../protocol/k743_constants.dart';
import '../../state/studio_controller.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.controller});
  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final led = controller.ledState;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.tune, color: Color(0xFF4DD0E1)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'Power & Switch Timing',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Wireless Sleep Timeout'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final mins in K743Constants.sleepMinutePresets)
                          ChoiceChip(
                            label: Text(mins == 0 ? 'Never' : '${mins}m'),
                            selected: led.sleepMinutes == mins,
                            onSelected: (_) =>
                                controller.updateLedDraft(sleepMinutes: mins),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text('Key Debounce Level: ${led.debounceLevel}'),
                    Semantics(
                      label: 'Key Debounce Level',
                      child: Slider(
                        value: led.debounceLevel.toDouble().clamp(0, 4),
                        min: 0,
                        max: 4,
                        divisions: 4,
                        semanticFormatterCallback: (v) =>
                            'Level ${v.round()} of 4',
                        onChanged: (v) =>
                            controller.updateLedDraft(debounceLevel: v.round()),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Tap Delay: ${led.tapDelay}'),
                    Semantics(
                      label: 'Tap Delay',
                      child: Slider(
                        value: led.tapDelay.toDouble().clamp(0, 50),
                        min: 0,
                        max: 50,
                        divisions: 50,
                        semanticFormatterCallback: (v) => '${v.round()}',
                        onChanged: (v) =>
                            controller.updateLedDraft(tapDelay: v.round()),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed:
                              controller.isConnected && !controller.isIoBusy
                              ? controller.readAllFromDevice
                              : null,
                          icon: const Icon(Icons.download),
                          label: const Text('Read Config'),
                        ),
                        FilledButton.icon(
                          onPressed:
                              controller.isConnected && !controller.isIoBusy
                              ? controller.applyLedConfig
                              : null,
                          icon: const Icon(Icons.save),
                          label: const Text('Save Settings'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.amber),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'Device Identity & Reset',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _kv(
                      'App Version',
                      '${K743Constants.appVersion} (build ${K743Constants.buildNumber})',
                    ),
                    _kv('Model', K743Constants.modelName),
                    _kv(
                      'Protocol',
                      controller.isWireless24g
                          ? '2.4GHz Wireless HID (Report 0x13)'
                          : 'Wired USB HID (Report 0x09)',
                    ),
                    _kv(
                      'USB VID / PID',
                      '0x258A / 0x019D (Wired) · 0x0150 (2.4G)',
                    ),
                    _kv(
                      'Password Check',
                      controller.passwordVerified == null
                          ? 'Not Checked'
                          : (controller.passwordVerified!
                                ? 'Verified (06 00 00 00 00 52)'
                                : 'Mismatch'),
                    ),
                    const Divider(height: 26),
                    const Text(
                      'Factory Reset restores all keymap layers, LED effects, and settings on the keyboard flash.',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB71C1C),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: controller.isConnected && !controller.isIoBusy
                          ? () => _confirmFactoryReset(context)
                          : null,
                      icon: const Icon(Icons.restart_alt),
                      label: Text(
                        controller.isWireless24g
                            ? 'Factory Reset Keyboard (cmd 0x06)'
                            : 'Factory Reset Keyboard (cmd 0x11)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.gavel_outlined,
                          color: Color(0xFF4DD0E1),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'About, Disclaimer & Open-Source Licenses',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Redragon K743 Studio is an unofficial, independent open-source utility licensed under the MIT License. '
                      'It is not affiliated with, endorsed by, or supported by Redragon; "Redragon" and product names are trademarks of their respective owners.',
                      style: TextStyle(fontSize: 12.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Hardware Safety Notice: Use at your own risk. Writing HID configuration, keymaps, lighting, or TFT assets directly to onboard flash may cause unintended device behavior.',
                      style: TextStyle(fontSize: 12.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      key: const ValueKey('open_source_licenses_button'),
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'Redragon K743 Studio',
                        applicationVersion: K743Constants.appVersionLabel,
                        applicationLegalese: 'Unofficial open-source utility (MIT License). Not affiliated with or endorsed by Redragon.',
                      ),
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('Open-Source Licenses'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 110, maxWidth: 140),
            child: Text(
              k,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              v,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmFactoryReset(BuildContext context) async {
    final cmdLabel = controller.isWireless24g ? 'cmd 0x06' : 'cmd 0x11';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Factory Reset Keyboard?'),
        content: Text(
          'This sends $cmdLabel to reset all onboard profiles, LED modes, and keymaps on your K743SP-PRO-RGB.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset Device'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.factoryResetDevice();
    }
  }
}
