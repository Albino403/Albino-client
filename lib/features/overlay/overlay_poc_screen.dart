import 'package:albino_client/features/overlay/overlay_controller.dart';
import 'package:flutter/material.dart';

class OverlayPocScreen extends StatefulWidget {
  const OverlayPocScreen({super.key});

  @override
  State<OverlayPocScreen> createState() => _OverlayPocScreenState();
}

class _OverlayPocScreenState extends State<OverlayPocScreen> {
  final _controller = OverlayController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Albino')),
    body: Center(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, child) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('투명 오버레이 PoC'),
            Text(_controller.status),
            for (final action in <String, Future<void> Function()>{
              '오버레이 생성': _controller.create,
              '오버레이 표시': _controller.show,
              '오버레이 숨김': _controller.hide,
              '오버레이 종료': _controller.close,
            }.entries)
              TextButton(
                onPressed: _controller.busy ? null : action.value,
                child: Text(action.key),
              ),
          ],
        ),
      ),
    ),
  );
}
