/// Choosing a microphone or a camera.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// A drop-down of [devices] with the system's default first: choosing it
/// gives null, which a recorder takes as "the system's default".
class MediaDevicePicker extends StatelessWidget {
  const MediaDevicePicker({
    super.key,
    required this.devices,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.defaultLabel = 'System default',
    this.emptyLabel = 'No device found',
    this.label,
  });

  final List<MediaDevice> devices;

  /// The device chosen; null for the system's default.
  final MediaDevice? selected;

  final ValueChanged<MediaDevice?> onChanged;

  /// False while a recording runs: the device cannot change then.
  final bool enabled;

  /// The entry for the system's default device.
  final String defaultLabel;

  /// What is shown when there is no device at all.
  final String emptyLabel;

  /// A label above the field (`Microphone`, `Camera`).
  final String? label;

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) {
      return InputDecorator(
        decoration: InputDecoration(labelText: label, enabled: false),
        child: Text(emptyLabel),
      );
    }
    // A device that went away is shown as the default rather than as a
    // value the list no longer has.
    final MediaDevice? value = selected != null && devices.contains(selected)
        ? selected
        : null;
    return DropdownButtonFormField<MediaDevice?>(
      key: ValueKey(value),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<MediaDevice?>(child: Text(defaultLabel)),
        for (final MediaDevice device in devices)
          DropdownMenuItem<MediaDevice?>(
            value: device,
            child: Text(device.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}
