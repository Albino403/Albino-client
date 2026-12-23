import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Error and notice cards (WD-G). None of them reflects a real failure.
class StatusExamplesDialog extends StatefulWidget {
  const StatusExamplesDialog({super.key});

  @override
  State<StatusExamplesDialog> createState() => _StatusExamplesDialogState();
}

class _StatusExamplesDialogState extends State<StatusExamplesDialog> {
  static const _examples = [
    StatusInfos.targetClosed,
    StatusInfos.accessDenied,
    StatusInfos.unsupported,
    StatusInfos.noText,
    StatusInfos.serverFailed,
    StatusInfos.retrying,
    StatusInfos.minimized,
  ];

  int _index = 0;

  VoidCallback? get _action => switch (_examples[_index].action) {
    StatusAction.none => null,
    StatusAction.retry => () => setState(
      () => _index = _examples.indexOf(StatusInfos.retrying),
    ),
    final action => () => Navigator.pop(context, action),
  };

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExampleTabs(
                labels: [for (final example in _examples) example.badge],
                selected: _index,
                onSelected: (index) => setState(() => _index = index),
              ),
              const SizedBox(height: 10),
              StatusCard(
                info: _examples[_index],
                note: '예시',
                onClose: () => Navigator.pop(context),
                onAction: _action,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
