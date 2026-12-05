import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:terron/core/theme/app_theme.dart';

class MainShell extends StatefulWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;

  final List<_NavItem> _navItems = [
    _NavItem(icon: Icons.dashboard_rounded, label: 'Home', path: '/dashboard'),
    _NavItem(icon: Icons.agriculture_rounded, label: 'Farms', path: '/farm-registration'),
    _NavItem(icon: Icons.map_rounded, label: 'Map', path: '/gps-mapping'),
    _NavItem(icon: Icons.verified_user_rounded, label: 'Verify', path: '/verification'),
    _NavItem(icon: Icons.co2_rounded, label: 'Carbon', path: '/carbon-calculator'),
  ];

  void _onNavTap(int index) {
    if (index == _selectedIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = index);
    context.go(_navItems[index].path);
  }

  @override
  Widget build(BuildContext context) {
    // Sync selected index with current route
    final location = GoRouterState.of(context).uri.toString();
    final idx = _navItems.indexWhere((item) => location.startsWith(item.path));
    if (idx != -1 && idx != _selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedIndex = idx);
      });
    }

    return Scaffold(
      backgroundColor: TerronColors.darkBg,
      body: widget.child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: TerronColors.darkCard,
          border: const Border(top: BorderSide(color: TerronColors.darkBorder)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: NavigationBar(
          height: 68,
          backgroundColor: TerronColors.darkCard,
          indicatorColor: TerronColors.emerald.withValues(alpha: 0.22),
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onNavTap,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: _navItems.map((item) {
            return NavigationDestination(
              icon: Icon(item.icon, color: TerronColors.textMuted),
              selectedIcon: Icon(item.icon, color: TerronColors.mint),
              label: item.label,
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String path;
  _NavItem({required this.icon, required this.label, required this.path});
}
