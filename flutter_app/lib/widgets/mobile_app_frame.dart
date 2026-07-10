import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/cloud_dex_tokens.dart';

class MobileAppFrame extends StatelessWidget {
  const MobileAppFrame({
    super.key,
    required this.child,
    this.maxWidth = 430,
    this.maxHeight = 900,
  });

  final Widget child;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktopFrame = constraints.maxWidth > maxWidth + 48;
        final horizontalInset = desktopFrame ? 24.0 : 0.0;
        final verticalInset =
            desktopFrame && constraints.maxHeight > 720 ? 20.0 : 0.0;
        final frameWidth =
            math.min(maxWidth, constraints.maxWidth - horizontalInset * 2);
        final availableHeight = constraints.maxHeight - verticalInset * 2;
        final frameHeight = desktopFrame
            ? math.min(maxHeight, availableHeight)
            : constraints.maxHeight;
        final mediaQuery = MediaQuery.of(context);

        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFBEDE7),
                Color(0xFFF5F0F4),
                Color(0xFFE7F2F8),
              ],
            ),
          ),
          child: Center(
            child: Container(
              width: frameWidth,
              height: frameHeight,
              decoration: BoxDecoration(
                color: CloudColors.background,
                borderRadius: desktopFrame
                    ? BorderRadius.circular(30)
                    : BorderRadius.zero,
                border: desktopFrame
                    ? Border.all(
                        color: Colors.white.withValues(alpha: 0.70),
                        width: 1,
                      )
                    : null,
                boxShadow: desktopFrame
                    ? [
                        BoxShadow(
                          color:
                              CloudColors.textPrimary.withValues(alpha: 0.10),
                          blurRadius: 34,
                          offset: const Offset(0, 18),
                        ),
                      ]
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: MediaQuery(
                data: mediaQuery.copyWith(
                  size: Size(frameWidth, frameHeight),
                  padding: desktopFrame ? EdgeInsets.zero : mediaQuery.padding,
                  viewPadding:
                      desktopFrame ? EdgeInsets.zero : mediaQuery.viewPadding,
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
