// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

html.VideoElement? _activeVideoElement;

Future<String?> captureCameraFrame() async {
  final video = _activeVideoElement;
  if (video == null || video.videoWidth == 0 || video.videoHeight == 0) {
    return null;
  }

  final canvas = html.CanvasElement(
    width: video.videoWidth,
    height: video.videoHeight,
  );
  canvas.context2D.drawImageScaled(
    video,
    0,
    0,
    video.videoWidth,
    video.videoHeight,
  );
  return canvas.toDataUrl('image/jpeg', 0.86);
}

class CameraPreviewPane extends StatefulWidget {
  const CameraPreviewPane({super.key});

  @override
  State<CameraPreviewPane> createState() => _CameraPreviewPaneState();
}

class _CameraPreviewPaneState extends State<CameraPreviewPane> {
  late final html.VideoElement _videoElement;
  late final String _viewType;
  html.MediaStream? _stream;
  String? _errorMessage;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _viewType = 'groom-damgi-camera-${DateTime.now().microsecondsSinceEpoch}';
    _videoElement = html.VideoElement()
      ..autoplay = true
      ..muted = true
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.backgroundColor = '#211E26';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _videoElement,
    );
    _activeVideoElement = _videoElement;

    _startCamera();
  }

  Future<void> _startCamera() async {
    try {
      final mediaDevices = html.window.navigator.mediaDevices;
      if (mediaDevices == null) {
        throw StateError('Camera is not available in this browser.');
      }

      final stream = await mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'environment',
        },
      });

      _stream = stream;
      _videoElement.srcObject = stream;
      await _videoElement.play();

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '카메라 권한을 허용하면 하늘을 촬영할 수 있어요';
        });
      }
    }
  }

  @override
  void dispose() {
    final tracks = _stream?.getTracks() ?? const <html.MediaStreamTrack>[];
    for (final track in tracks) {
      track.stop();
    }
    if (_activeVideoElement == _videoElement) {
      _activeVideoElement = null;
    }
    _videoElement.srcObject = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        HtmlElementView(viewType: _viewType),
        if (_isLoading || _errorMessage != null)
          Container(
            color: const Color(0xFF211E26),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(28),
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 16,
                          height: 1.5,
                        ),
                  ),
          ),
      ],
    );
  }
}
