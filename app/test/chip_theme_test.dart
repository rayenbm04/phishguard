import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phishguard/app/theme/app_theme.dart';

void main() {
  // The selected chip has a dark fill: its label must stay readable (it used to stay dark).
  for (final (name, theme) in [('light', AppTheme.light()), ('dark', AppTheme.dark())]) {
    testWidgets('selected chip label uses onInverseSurface ($name)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: [
                FilterChip(label: const Text('On'), selected: true, onSelected: (_) {}),
                FilterChip(label: const Text('Off'), selected: false, onSelected: (_) {}),
              ],
            ),
          ),
        ),
      );
      Color colorOf(String label) => tester
          .widget<DefaultTextStyle>(
            find.ancestor(of: find.text(label), matching: find.byType(DefaultTextStyle)).first,
          )
          .style
          .color!;
      expect(colorOf('On'), theme.colorScheme.onInverseSurface);
      expect(colorOf('Off'), theme.colorScheme.onSurface);
    });
  }
}
