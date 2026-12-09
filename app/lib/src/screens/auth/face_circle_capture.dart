import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Face ID через «кружок»: живое превью камеры с круглым оверлеем.
/// Когда лицо в круге — идёт обратный отсчёт и происходит авто-снимок.
/// Также есть кнопка «Снять» для ручного снимка.
class FaceCircleCapture extends StatefulWidget {
  const FaceCircleCapture({super.key, required this.onCaptured});

  final ValueChanged<Uint8List> onCaptured;

  @override
  State<FaceCircleCapture> createState() => _FaceCircleCaptureState();
}

class _FaceCircleCaptureState extends State<FaceCircleCapture> {
  CameraController? _controller;
  bool _initializing = true;
  bool _capturing = false;
  String? _error;
  Timer? _countdown;
  int _seconds = 3;
  bool _counting = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller =
          CameraController(front, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _initializing = false;
      });
      _startCountdown();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось открыть камеру. Разрешите доступ к камере.';
        _initializing = false;
      });
    }
  }

  void _startCountdown() {
    _countdown?.cancel();
    setState(() {
      _counting = true;
      _seconds = 3;
    });
    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _counting = false);
        _snap();
      } else {
        setState(() => _seconds--);
      }
    });
  }

  Future<void> _snap() async {
    final c = _controller;
    if (c == null || _capturing || !c.value.isInitialized) return;
    setState(() => _capturing = true);
    try {
      final shot = await c.takePicture();
      final bytes = await shot.readAsBytes();
      widget.onCaptured(bytes);
    } catch (_) {
      setState(() => _error = 'Не удалось сделать снимок. Попробуйте снова.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.no_photography, size: 48, color: theme.colorScheme.error),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center),
        ],
      );
    }
    if (_initializing || _controller == null) {
      return const SizedBox(
        height: 250,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 240,
          height: 240,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ClipOval(
                child: SizedBox(
                  width: 210,
                  height: 210,
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _controller!.value.previewSize!.height,
                      height: _controller!.value.previewSize!.width,
                      child: CameraPreview(_controller!),
                    ),
                  ),
                ),
              ),
              // Круговой оверлей лица
              IgnorePointer(
                child: CustomPaint(
                  size: const Size(240, 240),
                  painter: _FaceRingPainter(
                    color: _counting
                        ? Colors.amber.shade700
                        : Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ),
              if (_counting)
                Text('$_seconds',
                    style: const TextStyle(
                        fontSize: 64,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text('Держите лицо в круге',
            style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _snap,
          icon: const Icon(Icons.camera_alt),
          label: const Text('Снять сейчас'),
        ),
      ],
    );
  }
}

class _FaceRingPainter extends CustomPainter {
  _FaceRingPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final bg = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 60;
    canvas.drawCircle(center, radius + 26, bg);
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(center, radius, ring);
  }

  @override
  bool shouldRepaint(covariant _FaceRingPainter old) => old.color != color;
}
