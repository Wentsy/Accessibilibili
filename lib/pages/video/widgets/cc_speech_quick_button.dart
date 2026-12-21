import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

class CcSpeechQuickButton extends StatelessWidget {
  const CcSpeechQuickButton({
    super.key,
    required this.speechOn,
    required this.onToggle,
    required this.onAdjustRate,
  });

  final bool speechOn;
  final VoidCallback onToggle;
  final VoidCallback onAdjustRate;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    excludeSemantics: true,
    button: true,
    // The control remains actionable even while subtitle speech is off.
    enabled: true,
    toggled: speechOn,
    label: '字幕朗讀',
    onTap: onToggle,
    customSemanticsActions: {
      const CustomSemanticsAction(label: '調整語速'): onAdjustRate,
    },
    child: TextButton.icon(
      icon: Icon(speechOn ? Icons.volume_up : Icons.volume_off),
      label: const Text('字幕朗讀'),
      onPressed: onToggle,
      onLongPress: onAdjustRate,
    ),
  );
}
