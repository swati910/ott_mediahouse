import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/profile/firm_type.dart';
import 'package:media_house/app/widget/firm_type_dropdown.dart';
import 'package:media_house/data/themes/custom_theme.dart';

Future<List<String>> _changes(WidgetTester tester,
    {required String? value, required bool dark}) async {
  final changes = <String>[];
  await tester.pumpWidget(MaterialApp(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    home: Scaffold(
      body: FirmTypeDropdown(value: value, onChanged: changes.add),
    ),
  ));
  return changes;
}

void main() {
  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    final fg = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

    testWidgets('$mode: a legacy stored value is preselected as its '
        'registration option', (tester) async {
      await _changes(tester, value: 'Private Limited (Pvt Ltd)', dark: dark);
      expect(find.text('Private Limited'), findsOneWidget);
    });

    testWidgets('$mode: same options as registration, theme colours, and the '
        'registration value is submitted', (tester) async {
      final changes = await _changes(tester, value: null, dark: dark);
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      final button = tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>));
      expect(button.dropdownColor, theme.cardColor); // not black in Light
      expect(button.style!.color, fg); // selected value readable
      final decorator =
          tester.widget<InputDecorator>(find.byType(InputDecorator));
      expect(decorator.decoration.hintStyle!.color, fg.withValues(alpha: 0.55));

      await tester.tap(find.text('Select Firm Type'));
      await tester.pumpAndSettle();
      for (final option in FirmTypeValue.options) {
        expect(find.text(option), findsWidgets, reason: option);
      }
      await tester.tap(find.text(FirmTypeValue.proprietorship).last);
      await tester.pumpAndSettle();
      expect(changes, ['Proprietory']); // the value registration submits
    });
  }
}
