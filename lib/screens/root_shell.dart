import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'products_screen.dart';
import 'report_screen.dart';
import 'today_screen.dart';

/// Main shell with the five bottom navigation destinations.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _index = 0;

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
    final sync = EcoScope.read(context).sync;
    switch (state) {
      case AppLifecycleState.resumed:
        sync.onAppResumed();
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        sync.stopAutoSync();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _selectTab(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  Color get _statusColor =>
      (_index == 0 || _index == 4) ? EcoColors.statusGray : EcoColors.headerDeep;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _statusColor,
      body: SafeArea(
        bottom: false,
        child: SizedBox.expand(
          child: IndexedStack(
            index: _index,
            children: [
              HomeScreen(onOpenTab: _selectTab),
              const ProductsScreen(),
              const TodayScreen(),
              const ReportScreen(),
              const MoreScreen(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: EcoColors.navBg,
          boxShadow: [
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 8,
              offset: Offset(0, -1),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                _NavItem(
                  key: const ValueKey('nav-home'),
                  label: 'Beranda',
                  icon: Icons.point_of_sale_outlined,
                  activeIcon: Icons.point_of_sale_rounded,
                  active: _index == 0,
                  onTap: () => _selectTab(0),
                ),
                _NavItem(
                  key: const ValueKey('nav-products'),
                  label: 'Produk',
                  icon: Icons.inventory_2_outlined,
                  activeIcon: Icons.inventory_2_rounded,
                  active: _index == 1,
                  onTap: () => _selectTab(1),
                ),
                _NavItem(
                  key: const ValueKey('nav-today'),
                  label: 'Hari Ini',
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  active: _index == 2,
                  onTap: () => _selectTab(2),
                ),
                _NavItem(
                  key: const ValueKey('nav-report'),
                  label: 'Laporan',
                  icon: Icons.insert_chart_outlined,
                  activeIcon: Icons.insert_chart_rounded,
                  active: _index == 3,
                  onTap: () => _selectTab(3),
                ),
                _NavItem(
                  key: const ValueKey('nav-more'),
                  label: 'Menu',
                  icon: Icons.menu_rounded,
                  activeIcon: Icons.menu_rounded,
                  active: _index == 4,
                  onTap: () => _selectTab(4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkResponse(
            onTap: onTap,
            radius: 30,
            containedInkWell: true,
            highlightShape: BoxShape.rectangle,
            child: SizedBox(
              height: 68,
              child: Center(
                child: active
                    ? Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: EcoColors.greenActive,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          activeIcon,
                          size: 24,
                          color: EcoColors.greenDeep,
                        ),
                      )
                    : Icon(icon, size: 27, color: const Color(0xFF707070)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
