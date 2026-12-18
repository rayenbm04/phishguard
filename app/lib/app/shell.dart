import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/motion.dart';

/// The five tabs (Home, Analyze, History, Insights, Settings) and their bar.
/// Each tab keeps its own state; the analysis and the result open above it.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      body: shell,
      bottomNavigationBar: _NavBar(
        index: shell.currentIndex,
        onSelect: (index) => shell.goBranch(index, initialLocation: index == shell.currentIndex),
        items: [
          _NavItem('nav-home', Icons.home_outlined, Icons.home_rounded, l.navHome),
          _NavItem('nav-analyze', Icons.shield_outlined, Icons.shield_rounded, l.navAnalyze),
          _NavItem('nav-history', Icons.history_rounded, Icons.history_rounded, l.navHistory),
          _NavItem('nav-insights', Icons.insights_outlined, Icons.insights_rounded, l.navInsights),
          _NavItem('nav-settings', Icons.settings_outlined, Icons.settings_rounded, l.navSettings),
        ],
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.key, this.icon, this.selectedIcon, this.label);

  final String key;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// A quiet surface bar with a mint pill that glides to the chosen tab.
/// The tab is also marked by its filled icon and label weight, never by
/// colour alone.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onSelect, required this.items});

  final int index;
  final ValueChanged<int> onSelect;
  final List<_NavItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduced = AppMotion.reducedOf(context);
    final height = (theme.navigationBarTheme.height ?? 68);
    final glide = reduced ? Duration.zero : const Duration(milliseconds: 280);
    final n = items.length;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              AnimatedAlign(
                duration: glide,
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional(n == 1 ? 0 : -1 + 2 * index / (n - 1), -1),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 32,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < n; i++)
                    Expanded(child: _NavButton(item: items[i], selected: i == index, onTap: () => onSelect(i))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: InkResponse(
          key: Key(item.key),
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              children: [
                Icon(selected ? item.selectedIcon : item.icon, size: 24, color: color),
                const SizedBox(height: 10),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
