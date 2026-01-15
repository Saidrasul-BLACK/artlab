import 'package:flutter/material.dart';
import '../../data/providers.dart';

bool isValidEmail(String email) {
  // Basic format validation; server-side validation is still required.
  return RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$')
      .hasMatch(email);
}

bool isValidPassword(String password) => password.length >= 8;

void showSuccess(BuildContext context, String message) {
  // Lightweight UX feedback; caller should ensure context is still mounted after async gaps.
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Colors.green,
      duration: const Duration(seconds: 2),
    ),
  );
}

void showError(BuildContext context, String message) {
  // Errors are longer to read; keep duration slightly higher than success.
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Colors.red,
      duration: const Duration(seconds: 3),
    ),
  );
}

class CanvasPainter extends CustomPainter {
  final DrawingState state;

  CanvasPainter(this.state);

  @override
  void paint(Canvas canvas, Size size) {
    // Always paint a solid base; export relies on having a non-transparent background.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = Colors.white,
    );

    // Background is pre-decoded (ui.Image) so painter stays synchronous.
    final bg = state.background;
    if (bg != null) {
      final src =
      Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble());
      final dst = Rect.fromLTWH(0, 0, size.width, size.height);
      canvas.drawImageRect(bg, src, dst, Paint());
    }

    // Stroke rendering: consecutive points are connected with rounded caps for smoother lines.
    for (final stroke in state.strokes) {
      for (int i = 0; i < stroke.length - 1; i++) {
        final p1 = stroke[i];
        final p2 = stroke[i + 1];
        canvas.drawLine(
          p1.offset,
          p2.offset,
          Paint()
            ..color = p1.isEraser ? Colors.white : p1.color
            ..strokeWidth = p1.size
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) {
    // Returning true forces repaint; correct but can be expensive.
    // Ideally compare oldDelegate.state vs state and repaint only when inputs changed. [web:155]
    return true;
  }
}
