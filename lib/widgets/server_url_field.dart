import 'package:flutter/material.dart';
import '../models/server_preset.dart';

/// Server selection: one chip per [kServerPresets] entry plus a free-text URL
/// field for anything else.
///
/// The chips follow whatever is in [controller] instead of keeping their own
/// state, so a typed custom URL simply clears the highlight and re-saving a
/// preset is always unambiguous.
class ServerUrlField extends StatelessWidget {
  const ServerUrlField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.onChanged,
  });

  /// Owns the URL text.
  final TextEditingController controller;

  /// Set to `false` while a request is in flight.
  final bool enabled;

  /// Called with the new URL after a chip tap or an edit of the text field.
  final ValueChanged<String>? onChanged;

  static IconData _iconFor(String presetId) {
    switch (presetId) {
      case 'lan':
        return Icons.wifi;
      default:
        return Icons.public;
    }
  }

  void _select(ServerPreset preset) {
    controller.text = preset.url;
    controller.selection = TextSelection.collapsed(offset: preset.url.length);
    onChanged?.call(preset.url);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (BuildContext context, TextEditingValue value, Widget? child) {
        final selected = serverPresetFor(value.text);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final preset in kServerPresets)
                  ChoiceChip(
                    key: Key('server-preset-${preset.id}'),
                    label: Text(preset.label),
                    avatar: Icon(_iconFor(preset.id), size: 18),
                    tooltip: '${preset.description}\n${preset.url}',
                    selected: selected?.id == preset.id,
                    onSelected: enabled ? (_) => _select(preset) : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('server-url-field'),
              controller: controller,
              enabled: enabled,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Server URL',
                hintText: kServerPresets.first.url,
                helperText: 'Tap a server above or type your own URL.',
                prefixIcon: const Icon(Icons.cloud_outlined, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
