import 'package:material_ui/material_ui.dart';

import 'protocol/k743_constants.dart';
import 'state/studio_controller.dart';
import 'ui/tabs/keymap_tab.dart';
import 'ui/tabs/lighting_tab.dart';
import 'ui/tabs/packet_inspector_tab.dart';
import 'ui/tabs/screen_studio_tab.dart';
import 'ui/tabs/settings_tab.dart';

void main() {
  runApp(const K743StudioApp());
}

class K743StudioApp extends StatefulWidget {
  const K743StudioApp({super.key, this.controller});
  final StudioController? controller;

  @override
  State<K743StudioApp> createState() => _K743StudioAppState();
}

class _K743StudioAppState extends State<K743StudioApp> {
  late final StudioController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? StudioController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Redragon K743 Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0E1117),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFE53935),
          brightness: Brightness.dark,
          primary: const Color(0xFFFF8A80),
          onPrimary: const Color(0xFF3B0807),
          secondary: const Color(0xFF26C6DA),
          onSecondary: const Color(0xFF00363D),
          surface: const Color(0xFF161B22),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF161B22),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFF262D3A)),
          ),
        ),
      ),
      home: StudioShell(controller: _controller),
    );
  }
}

class StudioShell extends StatefulWidget {
  const StudioShell({super.key, required this.controller});
  final StudioController controller;

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final width = MediaQuery.sizeOf(context).width;
        final wide = width >= 820;
        final compact = width < 560;

        final pages = [
          ScreenStudioTab(controller: c),
          LightingTab(controller: c),
          KeymapTab(controller: c),
          SettingsTab(controller: c),
          PacketInspectorTab(controller: c),
        ];

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF12161E),
            surfaceTintColor: Colors.transparent,
            titleSpacing: 16,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFC62828),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'K743',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 0.8,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Studio',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
                const SizedBox(width: 8),
                if (!compact) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: const Text(
                      K743Constants.appVersionLabel,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Flexible(child: _ConnectionChip(controller: c)),
              ],
            ),
            actions: [
              if (c.isConnected) ...[
                IconButton(
                  tooltip: 'Sync Clock Now',
                  onPressed: c.isIoBusy ? null : c.syncClockNow,
                  icon: const Icon(Icons.schedule),
                ),
                IconButton(
                  tooltip: 'Read from Keyboard',
                  onPressed: c.isIoBusy ? null : c.readAllFromDevice,
                  icon: const Icon(Icons.refresh),
                ),
                if (compact)
                  IconButton(
                    tooltip: 'Disconnect',
                    onPressed: c.busy ? null : () => c.disconnect(),
                    icon: const Icon(Icons.link_off),
                  )
                else
                  TextButton.icon(
                    onPressed: c.busy ? null : () => c.disconnect(),
                    icon: const Icon(Icons.link_off),
                    label: const Text('Disconnect'),
                  ),
              ] else ...[
                if (compact) ...[
                  IconButton(
                    tooltip: 'Simulator Mode',
                    onPressed: c.isIoBusy ? null : c.connectSimulator,
                    icon: const Icon(Icons.developer_board),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IconButton.filled(
                      tooltip: 'Connect Keyboard',
                      onPressed: c.isIoBusy ? null : c.connectHardware,
                      icon: const Icon(Icons.usb),
                    ),
                  ),
                ] else ...[
                  TextButton.icon(
                    onPressed: c.isIoBusy ? null : c.connectSimulator,
                    icon: const Icon(Icons.developer_board),
                    label: const Text('Simulator Mode'),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: FilledButton.icon(
                      onPressed: c.isIoBusy ? null : c.connectHardware,
                      icon: const Icon(Icons.usb),
                      label: const Text('Connect Keyboard'),
                    ),
                  ),
                ],
              ],
            ],
          ),
          body: Column(
            children: [
              if (c.busy)
                const LinearProgressIndicator(
                  minHeight: 2,
                  semanticsLabel: 'Communicating with keyboard',
                ),
              if (c.errorMessage != null || c.statusMessage != null)
                _BannerStrip(
                  isError: c.errorMessage != null,
                  message: c.errorMessage ?? c.statusMessage!,
                  onDismiss: c.dismissMessages,
                ),
              Expanded(
                child: Row(
                  children: [
                    if (wide)
                      NavigationRail(
                        backgroundColor: const Color(0xFF12161E),
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) =>
                            setState(() => _tabIndex = i),
                        labelType: NavigationRailLabelType.all,
                        destinations: const [
                          NavigationRailDestination(
                            icon: Icon(Icons.tv_outlined),
                            selectedIcon: Icon(Icons.tv),
                            label: Text('TFT Screen'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.light_mode_outlined),
                            selectedIcon: Icon(Icons.light_mode),
                            label: Text('Lighting'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.keyboard_outlined),
                            selectedIcon: Icon(Icons.keyboard),
                            label: Text('Keymap'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.tune_outlined),
                            selectedIcon: Icon(Icons.tune),
                            label: Text('Settings'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.terminal_outlined),
                            selectedIcon: Icon(Icons.terminal),
                            label: Text('Packets'),
                          ),
                        ],
                      ),
                    Expanded(child: pages[_tabIndex]),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.tv),
                      label: 'Screen',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.light_mode),
                      label: 'RGB',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.keyboard),
                      label: 'Keymap',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.tune),
                      label: 'Settings',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.terminal),
                      label: 'Packets',
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip({required this.controller});
  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final connected = controller.isConnected;
    final sim = controller.isSimulator;
    final color = !connected
        ? Colors.white54
        : (sim
              ? Colors.amber
              : (controller.isWireless24g
                    ? const Color(0xFF26C6DA)
                    : const Color(0xFF00E676)));
    final text = !connected
        ? 'Disconnected'
        : (sim
              ? 'Simulator'
              : (controller.isWireless24g ? '2.4G Wireless' : 'USB-C Wired'));

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Connection status: $text',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerStrip extends StatelessWidget {
  const _BannerStrip({
    required this.isError,
    required this.message,
    required this.onDismiss,
  });
  final bool isError;
  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final bg = isError ? const Color(0xFF4A1818) : const Color(0xFF14352B);
    final fg = isError ? const Color(0xFFFFCDD2) : const Color(0xFFB2DFDB);
    return Semantics(
      container: true,
      liveRegion: true,
      label: isError ? 'Error: $message' : 'Status: $message',
      child: Container(
        width: double.infinity,
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                isError ? Icons.error_outline : Icons.check_circle_outline,
                size: 16,
                color: fg,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(fontSize: 12.5, color: fg)),
            ),
            IconButton(
              key: const ValueKey('banner_dismiss_button'),
              tooltip: 'Dismiss',
              onPressed: onDismiss,
              icon: Icon(Icons.close, size: 18, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}
