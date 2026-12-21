import 'package:flutter/material.dart';

import '../core/profile/firm_type.dart';

/// The one Firm Type dropdown of the portal, used by Production House
/// registration and Edit Profile alike: same options and submitted values
/// ([FirmTypeValue]), same look (registration's), and every colour from the
/// current theme so it reads correctly in Light and Dark.
///
/// [value] is the stored firmType; a legacy value is normalized, and a value
/// outside the list is kept as an extra option so it is never lost.
class FirmTypeDropdown extends StatelessWidget {
  const FirmTypeDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Firm Type',
    this.isRequired = true,
    this.validator,
  });

  final String? value;
  final ValueChanged<String> onChanged;
  final String label;
  final bool isRequired;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = FirmTypeValue.normalize(value);
    final options = FirmTypeValue.optionsIncluding(current);
    final text = theme.canvasColor; // this app's foreground colour
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: text,
                ),
                children: [
                  TextSpan(text: label),
                  if (isRequired)
                    const TextSpan(
                      text: ' *',
                      style: TextStyle(color: Colors.red),
                    ),
                ],
              ),
            ),
          ),
          DropdownButtonFormField<String>(
            // A value loaded after the first build (e.g. Edit Profile
            // fetching the profile) must still be shown.
            key: ValueKey('firmType:$current'),
            initialValue: current != null && options.contains(current)
                ? current
                : null,
            isExpanded: true,
            items: [
              for (final type in options)
                DropdownMenuItem<String>(
                  value: type,
                  child: Text(type),
                ),
            ],
            onChanged: (selected) {
              if (selected != null) onChanged(selected);
            },
            validator: validator,
            style: TextStyle(fontSize: 14, color: text),
            dropdownColor: theme.cardColor,
            iconEnabledColor: text.withValues(alpha: 0.7),
            iconDisabledColor: text.withValues(alpha: 0.38),
            decoration: InputDecoration(
              filled: true,
              fillColor: theme.inputDecorationTheme.fillColor ??
                  theme.cardColor.withValues(alpha: 0.05),
              hintText: 'Select Firm Type',
              hintStyle: TextStyle(
                fontSize: 14,
                color: text.withValues(alpha: 0.55),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: border(theme.dividerColor, 1),
              enabledBorder: border(theme.dividerColor.withValues(alpha: 0.6), 1),
              focusedBorder: border(theme.primaryColor, 1.5),
              errorBorder: border(Colors.red, 1.2),
              focusedErrorBorder: border(Colors.red, 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
