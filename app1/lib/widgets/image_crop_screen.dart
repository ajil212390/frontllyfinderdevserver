import 'dart:io' show File;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class ImageCropScreen extends StatefulWidget {
  final String imagePath;

  const ImageCropScreen({
    super.key,
    required this.imagePath,
  });

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformController = TransformationController();
  
  int _rotationQuarterTurns = 0;
  double _aspectRatio = 1.0; // Default 1:1 square
  String _selectedPreset = '1:1';
  bool _isProcessing = false;

  final List<Map<String, dynamic>> _presets = [
    {'label': '1:1', 'ratio': 1.0, 'icon': Icons.crop_square_rounded},
    {'label': '4:5', 'ratio': 4 / 5, 'icon': Icons.crop_portrait_rounded},
    {'label': '16:9', 'ratio': 16 / 9, 'icon': Icons.crop_16_9_rounded},
    {'label': 'Free', 'ratio': 0.0, 'icon': Icons.crop_free_rounded},
  ];

  void _rotate() {
    HapticFeedback.selectionClick();
    setState(() {
      _rotationQuarterTurns = (_rotationQuarterTurns + 1) % 4;
      _transformController.value = Matrix4.identity();
    });
  }

  void _reset() {
    HapticFeedback.selectionClick();
    setState(() {
      _rotationQuarterTurns = 0;
      _selectedPreset = '1:1';
      _aspectRatio = 1.0;
      _transformController.value = Matrix4.identity();
    });
  }

  Future<void> _applyCrop() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    HapticFeedback.mediumImpact();

    try {
      final boundary = _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Could not access crop viewport');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Could not encode cropped image');
      }

      final buffer = byteData.buffer.asUint8List();
      String returnPath;
      if (kIsWeb) {
        returnPath = Uri.dataFromBytes(buffer, mimeType: 'image/png').toString();
      } else {
        final tempDir = await getTemporaryDirectory();
        final croppedFile = File('${tempDir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.png');
        await croppedFile.writeAsBytes(buffer);
        returnPath = croppedFile.path;
      }

      if (mounted) {
        Navigator.pop(context, returnPath);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to crop image: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF1E293B), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Crop & Adjust',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: ElevatedButton.icon(
                onPressed: _isProcessing ? null : _applyCrop,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0EA5E9),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                icon: _isProcessing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: const Text(
                  'Done',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Crop Viewport Canvas
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: AspectRatio(
                    aspectRatio: _aspectRatio > 0 ? _aspectRatio : 1.0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF0EA5E9), width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(
                              key: _cropKey,
                              child: RotatedBox(
                                quarterTurns: _rotationQuarterTurns,
                                child: InteractiveViewer(
                                  transformationController: _transformController,
                                  minScale: 0.8,
                                  maxScale: 4.5,
                                  boundaryMargin: const EdgeInsets.all(double.infinity),
                                  child: (kIsWeb || widget.imagePath.startsWith('blob:') || widget.imagePath.startsWith('http') || widget.imagePath.startsWith('data:'))
                                      ? Image.network(
                                          widget.imagePath,
                                          fit: BoxFit.cover,
                                          errorBuilder: (ctx, err, stack) => const Center(
                                            child: Icon(Icons.broken_image_rounded, color: Colors.grey, size: 64),
                                          ),
                                        )
                                      : Image.file(
                                          File(widget.imagePath),
                                          fit: BoxFit.cover,
                                        ),
                                ),
                              ),
                            ),
                            // Rule of thirds grid lines
                            IgnorePointer(
                              child: CustomPaint(
                                painter: _CropGridPainter(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom Controls Bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 10,
                    offset: Offset(0, -3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Aspect Ratio Presets
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _presets.map((preset) {
                      final isSelected = _selectedPreset == preset['label'];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedPreset = preset['label'];
                              _aspectRatio = preset['ratio'];
                              _transformController.value = Matrix4.identity();
                            });
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFFCBD5E1),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  preset['icon'],
                                  size: 16,
                                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  preset['label'],
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 14),

                  // Rotation and Reset Action Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildActionButton(
                        icon: Icons.rotate_right_rounded,
                        label: 'Rotate 90°',
                        onTap: _rotate,
                      ),
                      Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                      _buildActionButton(
                        icon: Icons.refresh_rounded,
                        label: 'Reset',
                        onTap: _reset,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF0EA5E9)),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.35)
      ..strokeWidth = 1.0;

    // Horizontal lines
    final rowHeight = size.height / 3;
    canvas.drawLine(Offset(0, rowHeight), Offset(size.width, rowHeight), paint);
    canvas.drawLine(Offset(0, rowHeight * 2), Offset(size.width, rowHeight * 2), paint);

    // Vertical lines
    final colWidth = size.width / 3;
    canvas.drawLine(Offset(colWidth, 0), Offset(colWidth, size.height), paint);
    canvas.drawLine(Offset(colWidth * 2, 0), Offset(colWidth * 2, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
