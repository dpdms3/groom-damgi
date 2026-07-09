import 'package:flutter/material.dart';

class CameraPreviewPane extends StatelessWidget {
  const CameraPreviewPane({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF211E26),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Text(
        'Chrome에서 카메라를 사용할 수 있어요',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Colors.white,
              fontSize: 16,
            ),
      ),
    );
  }
}

Future<String?> captureCameraFrame() async => null;
