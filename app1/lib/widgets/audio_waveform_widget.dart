import 'package:flutter/material.dart';

class AudioWaveformWidget extends StatelessWidget {
  final List<double> waveforms;
  final double progress; // 0.0 to 1.0
  final Color activeColor;
  final Color inactiveColor;
  final bool isLive;

  const AudioWaveformWidget({
    Key? key,
    required this.waveforms,
    required this.progress,
    this.activeColor = Colors.white,
    this.inactiveColor = Colors.white54,
    this.isLive = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (waveforms.isEmpty) {
      return Container(
        height: 30,
        color: Colors.transparent,
      );
    }
    
    return CustomPaint(
      size: const Size(double.infinity, 30),
      painter: WaveformPainter(
        waveforms: waveforms,
        progress: progress,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        isLive: isLive,
      ),
    );
  }
}

class WaveformPainter extends CustomPainter {
  final List<double> waveforms;
  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final bool isLive;

  WaveformPainter({
    required this.waveforms,
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
    this.isLive = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (waveforms.isEmpty) return;
    
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;
      
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;

    final barWidth = 2.5;
    final spacing = 2.0;
    
    // How many bars can fit?
    final totalBars = (size.width / (barWidth + spacing)).floor();
    if (totalBars <= 0) return;
    
    List<double> barsToDraw;
    if (isLive) {
      // In live mode, show the most recent bars filling up to totalBars smoothly
      if (waveforms.length >= totalBars) {
        barsToDraw = waveforms.sublist(waveforms.length - totalBars);
      } else {
        final padding = List.filled(totalBars - waveforms.length, 0.08);
        barsToDraw = [...padding, ...waveforms];
      }
    } else {
      barsToDraw = _resample(waveforms, totalBars);
    }
    
    // Pre-calculate rects
    final List<RRect> rects = [];
    for (int i = 0; i < barsToDraw.length; i++) {
      final x = i * (barWidth + spacing);
      final height = (barsToDraw[i].clamp(0.08, 1.0)) * size.height;
      final y = (size.height - height) / 2;
      rects.add(RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barWidth, height),
        const Radius.circular(3),
      ));
    }

    if (isLive) {
      for (final rect in rects) {
        canvas.drawRRect(rect, activePaint);
      }
    } else {
      // Draw inactive
      for (final rect in rects) {
        canvas.drawRRect(rect, inactivePaint);
      }

      // Clip and draw active
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
      for (final rect in rects) {
        canvas.drawRRect(rect, activePaint);
      }
      canvas.restore();
    }
  }

  List<double> _resample(List<double> original, int targetCount) {
    if (original.isEmpty) return [];
    if (targetCount <= 0) return [];
    if (original.length == targetCount) return original;
    
    final result = <double>[];
    final ratio = original.length / targetCount;
    for (int i = 0; i < targetCount; i++) {
      final startIndex = (i * ratio).floor();
      final endIndex = ((i + 1) * ratio).floor().clamp(0, original.length - 1);
      
      double sum = 0;
      int count = 0;
      for (int j = startIndex; j <= endIndex; j++) {
        sum += original[j];
        count++;
      }
      result.add(count > 0 ? sum / count : 0.0);
    }
    return result;
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.waveforms != waveforms;
  }
}
