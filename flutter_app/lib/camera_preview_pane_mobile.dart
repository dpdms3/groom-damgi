import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

CameraController? _activeCameraController;

Future<String?> captureCameraFrame() async {
  final controller = _activeCameraController;
  if (controller == null || !controller.value.isInitialized) {
    return null;
  }
  if (controller.value.isTakingPicture) {
    return null;
  }

  try {
    final file = await controller.takePicture();
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return null;
    }
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  } catch (_) {
    return null;
  }
}

class CameraPreviewPane extends StatefulWidget {
  const CameraPreviewPane({super.key});

  @override
  State<CameraPreviewPane> createState() => _CameraPreviewPaneState();
}

class _CameraPreviewPaneState extends State<CameraPreviewPane> {
  CameraController? _controller;
  String? _errorMessage;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw StateError('No cameras available.');
      }

      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _controller = controller;
      _activeCameraController = controller;
      setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '카메라 권한을 허용하면 하늘을 촬영할 수 있어요.';
        });
      }
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (_activeCameraController == controller) {
      _activeCameraController = null;
    }
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_isLoading || _errorMessage != null || controller == null) {
      return _CameraStatusPane(
        isLoading: _isLoading,
        message: _errorMessage,
      );
    }

    if (!controller.value.isInitialized) {
      return const _CameraStatusPane(isLoading: true);
    }

    return Container(
      color: const Color(0xFF211E26),
      child: ClipRect(
        child: Transform.scale(
          scale: _previewScale(context, controller),
          child: Center(
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }

  double _previewScale(BuildContext context, CameraController controller) {
    final size = MediaQuery.sizeOf(context);
    final screenRatio = size.aspectRatio;
    final previewRatio = controller.value.aspectRatio;
    final scale = previewRatio / screenRatio;
    return scale < 1 ? 1 / scale : scale;
  }
}

class _CameraStatusPane extends StatelessWidget {
  const _CameraStatusPane({
    required this.isLoading,
    this.message,
  });

  final bool isLoading;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF211E26),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(28),
      child: isLoading
          ? const CircularProgressIndicator(color: Colors.white)
          : Text(
              message ?? '카메라를 준비하지 못했어요.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.white,
                    fontSize: 16,
                    height: 1.5,
                  ),
            ),
    );
  }
}
