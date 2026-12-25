import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

/// The device the demo runs on: what heads every report of this run.
class DevicePage extends StatelessWidget {
  const DevicePage({super.key, required this.device});

  final DemoDevice device;

  @override
  Widget build(BuildContext context) {
    final String text = device.toText();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Every report of this run starts with these lines, so that no '
          'figure is read without the machine it was measured on.',
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              text,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () =>
                unawaited(Clipboard.setData(ClipboardData(text: text))),
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
          ),
        ),
      ],
    );
  }
}
