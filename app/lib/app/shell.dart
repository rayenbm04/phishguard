import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/core/utils/l10n.dart';

/// The five tabs (Home, Analyze, History, Insights, Settings) and their bar.
/// Each tab keeps its own state; the analysis and the result open above it.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    NavigationDestination tab(String key, IconData icon, IconData selected, String label) =>
        NavigationDestination(
          key: Key(key),
          icon: Icon(icon),
          selectedIcon: Icon(selected),
          label: label,
          tooltip: label,
        );

    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (index) =>
              shell.goBranch(index, initialLocation: index == shell.currentIndex),
          destinations: [
            tab('nav-home', Icons.home_outlined, Icons.home_rounded, l.navHome),
            tab('nav-analyze', Icons.shield_outlined, Icons.shield_rounded, l.navAnalyze),
            tab('nav-history', Icons.history_rounded, Icons.history_rounded, l.navHistory),
            tab('nav-insights', Icons.insights_outlined, Icons.insights_rounded, l.navInsights),
            tab('nav-settings', Icons.settings_outlined, Icons.settings_rounded, l.navSettings),
          ],
        ),
      ),
    );
  }
}
