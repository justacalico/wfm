import 'package:flutter/material.dart';

import 'shell.dart';

class ImageViewProvider {
  const ImageViewProvider._();

  static void show(
    BuildContext context, {
    required Widget image,
    required String closeLabel,
  }) {
    final chrome = LandingChrome.of(context);
    late OverlayEntry entry;
    void close() {
      chrome.unregister(close);
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: ModalBarrier(
                color: Colors.black.withValues(alpha: 0.88),
                dismissible: true,
                onDismiss: close,
              ),
            ),
            Dialog(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              insetPadding: const EdgeInsets.all(24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width =
                      constraints.maxWidth.clamp(280.0, 1200.0).toDouble();
                  final height =
                      constraints.maxHeight.clamp(220.0, 780.0).toDouble();
                  return SizedBox(
                    width: width,
                    height: height,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: ColoredBox(
                              color: Colors.black,
                              child: InteractiveViewer(
                                minScale: 0.6,
                                maxScale: 4,
                                child: SizedBox(
                                  width: width,
                                  height: height,
                                  child: image,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: IconButton.filled(
                            tooltip: closeLabel,
                            onPressed: close,
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
    chrome.register(close);
    chrome.overlay.insert(entry);
  }
}

class LightboxImage extends StatelessWidget {
  final Widget image;
  final Widget enlargedImage;
  final String tooltip;
  final String closeLabel;
  final BorderRadius borderRadius;

  const LightboxImage({
    super.key,
    required this.image,
    required this.enlargedImage,
    required this.tooltip,
    required this.closeLabel,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          mouseCursor: SystemMouseCursors.click,
          onTap: () => ImageViewProvider.show(
            context,
            image: enlargedImage,
            closeLabel: closeLabel,
          ),
          child: Ink(
            decoration: BoxDecoration(borderRadius: borderRadius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(borderRadius: borderRadius, child: image),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.58),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(7),
                      child: Icon(Icons.zoom_in, color: Colors.white, size: 18),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
