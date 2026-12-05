import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../app/localization/app_localizations.dart';
import '../app/theme/nexus_colors.dart';
import '../features/ai_assistant/ai_assistant_screen.dart';
import '../features/automation/automation_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/devices/devices_screen.dart';
import '../features/rooms/rooms_screen.dart';
import '../features/settings/settings_screen.dart';
import '../providers/app_providers.dart';
import '../shared/widgets/glass_navigation_bar.dart';
import '../simulation/simulation_engine.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  int _index = 0;
  bool _pausedByLifecycle = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final sim = ref.read(simulationEngineProvider);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (sim.status == SimulationStatus.running) {
        _pausedByLifecycle = true;
        sim.pause();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_pausedByLifecycle) {
        _pausedByLifecycle = false;
        sim.resume();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final pages = [
      DashboardScreen(
        onOpenAi: () => setState(() => _index = 3),
        onOpenRooms: () => setState(() => _index = 1),
        onOpenAutomation: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => Container(
                decoration: const BoxDecoration(
                    gradient: NexusColors.backgroundGradient),
                child: const AutomationScreen(),
              ),
            ),
          );
        },
      ),
      const RoomsScreen(),
      const DevicesScreen(),
      const AiAssistantScreen(),
      const SettingsScreen(),
    ];

    final navItems = [
      GlassNavItem(
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard_rounded,
        label: l10n.tr('الرئيسية', 'Home'),
      ),
      GlassNavItem(
        icon: Icons.meeting_room_outlined,
        activeIcon: Icons.meeting_room_rounded,
        label: l10n.tr('الغرف', 'Rooms'),
      ),
      GlassNavItem(
        icon: Icons.devices_outlined,
        activeIcon: Icons.devices_rounded,
        label: l10n.tr('الأجهزة', 'Devices'),
      ),
      GlassNavItem(
        icon: Icons.auto_awesome_outlined,
        activeIcon: Icons.auto_awesome_rounded,
        label: 'AURA',
      ),
      GlassNavItem(
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        label: l10n.tr('الإعدادات', 'Settings'),
      ),
    ];

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _index,
            children: pages,
          ),
        ),
        bottomNavigationBar: GlassNavigationBar(
          currentIndex: _index,
          onTap: (i) => setState(() => _index = i),
          items: navItems,
        ),
      ),
    );
  }
}
