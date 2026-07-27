// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

html.VideoElement? _activeVideoElement;
String? _activeTestPhotoDataUrl;

Future<String?> captureCameraFrame() async {
  final testPhoto = _activeTestPhotoDataUrl;
  if (testPhoto != null && testPhoto.startsWith('data:image/')) {
    return testPhoto;
  }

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
  String? _selectedPhotoDataUrl;
  String? _selectedPhotoName;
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
      ..style.pointerEvents = 'none'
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

      final stream = await _openCameraStream(mediaDevices);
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
          _errorMessage = '카메라를 열지 못했어요.\n테스트 이미지를 선택해서 분석을 확인할 수 있어요.';
        });
      }
    }
  }

  Future<html.MediaStream> _openCameraStream(
    html.MediaDevices mediaDevices,
  ) async {
    try {
      return await mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'environment',
        },
      });
    } catch (_) {
      return mediaDevices.getUserMedia({
        'audio': false,
        'video': true,
      });
    }
  }

  Future<void> _pickTestImage() async {
    final input = html.FileUploadInputElement()
      ..accept = 'image/*'
      ..multiple = false;

    input.click();
    await input.onChange.first;
    final file = input.files?.isEmpty ?? true ? null : input.files!.first;
    if (file == null) {
      return;
    }

    final reader = html.FileReader();
    reader.readAsDataUrl(file);
    await Future.any([
      reader.onLoad.first,
      reader.onError.first,
    ]);

    final result = reader.result;
    if (result is! String || !result.startsWith('data:image/')) {
      if (mounted) {
        setState(() {
          _errorMessage = '이미지를 불러오지 못했어요. 다른 사진을 선택해 주세요.';
        });
      }
      return;
    }

    _activeTestPhotoDataUrl = result;
    if (mounted) {
      setState(() {
        _selectedPhotoDataUrl = result;
        _selectedPhotoName = file.name;
        _isLoading = false;
      });
    }
  }

  void _clearTestImage() {
    if (_activeTestPhotoDataUrl == _selectedPhotoDataUrl) {
      _activeTestPhotoDataUrl = null;
    }
    setState(() {
      _selectedPhotoDataUrl = null;
      _selectedPhotoName = null;
    });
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
    if (_activeTestPhotoDataUrl == _selectedPhotoDataUrl) {
      _activeTestPhotoDataUrl = null;
    }
    _videoElement.srcObject = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedPhotoDataUrl = _selectedPhotoDataUrl;
    final hasSelectedPhoto = selectedPhotoDataUrl != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasSelectedPhoto)
          Container(
            color: const Color(0xFF211E26),
            alignment: Alignment.center,
            child: Image.network(
              selectedPhotoDataUrl,
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
            ),
          )
        else
          HtmlElementView(viewType: _viewType),
        if (_isLoading || (_errorMessage != null && !hasSelectedPhoto))
          _CameraStatusOverlay(
            isLoading: _isLoading,
            message: _errorMessage,
          ),
        Positioned(
          top: 78,
          right: 18,
          child: _WebTestImageButton(onPressed: _pickTestImage),
        ),
        if (hasSelectedPhoto)
          Positioned(
            left: 18,
            right: 18,
            bottom: 144,
            child: _SelectedTestImageBanner(
              fileName: _selectedPhotoName,
              onClear: _clearTestImage,
            ),
          ),
      ],
    );
  }
}

class _CameraStatusOverlay extends StatelessWidget {
  const _CameraStatusOverlay({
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

class _WebTestImageButton extends StatelessWidget {
  const _WebTestImageButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        foregroundColor: const Color(0xFF211E26),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      icon: const Icon(Icons.image_rounded, size: 18),
      label: const Text('테스트 이미지 선택'),
    );
  }
}

class _SelectedTestImageBanner extends StatelessWidget {
  const _SelectedTestImageBanner({
    required this.fileName,
    required this.onClear,
  });

  final String? fileName;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                fileName == null || fileName!.isEmpty
                    ? '선택한 이미지로 테스트 중'
                    : fileName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
              ),
            ),
            TextButton(
              onPressed: onClear,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('지우기'),
            ),
          ],
        ),
      ),
    );
  }
}
