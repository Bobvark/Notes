import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../../../../core/motion/haptics.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/context_extensions.dart';

enum PaperStyle { blank, ruled, grid }

class _InkPoint {
  const _InkPoint(this.offset, this.pressure);
  final Offset offset;
  final double pressure;
}

class _InkStroke {
  _InkStroke({
    required this.color,
    required this.baseWidth,
    required this.isEraser,
    required List<_InkPoint> points,
  }) : points = List.of(points);

  final Color color;
  final double baseWidth;
  final bool isEraser;
  final List<_InkPoint> points;
}

/// Opens the S-Pen paper / markup canvas and returns the saved PNG file path,
/// or `null` if discarded.
Future<String?> showSpenCanvasScreen(
  BuildContext context, {
  Uint8List? backgroundBytes,
  String? backgroundFilePath,
  String title = 'Paper Note',
}) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _SpenCanvasScreen(
        backgroundBytes: backgroundBytes,
        backgroundFilePath: backgroundFilePath,
        title: title,
      ),
    ),
  );
}

class _SpenCanvasScreen extends StatefulWidget {
  const _SpenCanvasScreen({
    this.backgroundBytes,
    this.backgroundFilePath,
    required this.title,
  });

  final Uint8List? backgroundBytes;
  final String? backgroundFilePath;
  final String title;

  @override
  State<_SpenCanvasScreen> createState() => _SpenCanvasScreenState();
}

class _SpenCanvasScreenState extends State<_SpenCanvasScreen> {
  static const _penColors = <({String label, Color color})>[
    (label: 'Black', color: Color(0xFF1A1A1A)),
    (label: 'Blue', color: Color(0xFF1565C0)),
    (label: 'Red', color: Color(0xFFC62828)),
  ];

  static const _penWidths = <double>[2.2, 4.5, 8.5];

  final List<_InkStroke> _strokes = [];
  final List<_InkStroke> _redoStack = [];
  _InkStroke? _activeStroke;
  int? _activePointer;
  bool _isErasingGesture = false;
  Offset? _eraserPos;

  Color _selectedColor = _penColors.first.color;
  double _selectedWidth = _penWidths[1];
  bool _isEraser = false;
  bool _stylusOnly = false;
  PaperStyle _paperStyle = PaperStyle.ruled;

  ui.Image? _backgroundImage;
  bool _saving = false;
  Size _canvasSize = const Size(1200, 1600);

  bool get _isMarkup =>
      widget.backgroundBytes != null || widget.backgroundFilePath != null;

  @override
  void initState() {
    super.initState();
    if (_isMarkup) {
      unawaited(_loadBackground());
    }
  }

  @override
  void dispose() {
    _backgroundImage?.dispose();
    super.dispose();
  }

  Future<void> _loadBackground() async {
    try {
      Uint8List bytes;
      if (widget.backgroundBytes != null) {
        bytes = widget.backgroundBytes!;
      } else {
        bytes = await File(widget.backgroundFilePath!).readAsBytes();
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() => _backgroundImage = frame.image);
      } else {
        frame.image.dispose();
      }
    } catch (_) {}
  }

  bool _acceptsPointer(PointerEvent event) {
    final kind = event.kind;
    if (kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus) {
      return true;
    }
    if (_stylusOnly) return false;
    return kind == PointerDeviceKind.touch || kind == PointerDeviceKind.mouse;
  }

  double _pressureOf(PointerEvent event) {
    if (event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return 0.65;
    }
    if (event.pressureMax > event.pressureMin) {
      final norm =
          (event.pressure - event.pressureMin) /
          (event.pressureMax - event.pressureMin);
      return norm.clamp(0.25, 1.4);
    }
    return 0.7;
  }

  bool _isStylusButtonErase(PointerEvent event) {
    if (event.kind == PointerDeviceKind.invertedStylus) return true;
    if (event.kind == PointerDeviceKind.stylus) {
      return (event.buttons &
              (kPrimaryStylusButton | kSecondaryStylusButton)) !=
          0;
    }
    return false;
  }

  double _distToSegmentSq(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq == 0) {
      final d = p - a;
      return d.dx * d.dx + d.dy * d.dy;
    }
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq)
        .clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
    final d = p - proj;
    return d.dx * d.dx + d.dy * d.dy;
  }

  bool _strokeHitBy(_InkStroke stroke, Offset pos) {
    final radius = 14.0 + stroke.baseWidth * 0.6;
    final rSq = radius * radius;
    final pts = stroke.points;
    if (pts.isEmpty) return false;
    if (pts.length == 1) {
      final d = pos - pts.first.offset;
      return d.dx * d.dx + d.dy * d.dy <= rSq;
    }
    for (var i = 0; i < pts.length - 1; i++) {
      if (_distToSegmentSq(pos, pts[i].offset, pts[i + 1].offset) <= rSq) {
        return true;
      }
    }
    return false;
  }

  void _eraseStrokesNear(Offset pos) {
    final hit = <_InkStroke>[];
    for (final stroke in _strokes) {
      if (_strokeHitBy(stroke, pos)) hit.add(stroke);
    }
    if (hit.isEmpty) return;
    Haptics.selection();
    _strokes.removeWhere(hit.contains);
    _redoStack.addAll(hit);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!_acceptsPointer(event) || _activePointer != null) return;
    _activePointer = event.pointer;
    final useEraser = _isEraser || _isStylusButtonErase(event);
    _isErasingGesture = useEraser;
    if (useEraser) {
      setState(() {
        _eraserPos = event.localPosition;
        _eraseStrokesNear(event.localPosition);
      });
      return;
    }
    setState(() {
      _redoStack.clear();
      _activeStroke = _InkStroke(
        color: _selectedColor,
        baseWidth: _selectedWidth,
        isEraser: false,
        points: [_InkPoint(event.localPosition, _pressureOf(event))],
      );
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    if (!_isErasingGesture && _isStylusButtonErase(event)) {
      _isErasingGesture = true;
      _activeStroke = null;
    }
    if (_isErasingGesture) {
      setState(() {
        _eraserPos = event.localPosition;
        _eraseStrokesNear(event.localPosition);
      });
      return;
    }
    if (_activeStroke == null) return;
    setState(() {
      _activeStroke!.points.add(
        _InkPoint(event.localPosition, _pressureOf(event)),
      );
    });
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _finishStroke();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _finishStroke();
  }

  void _finishStroke() {
    _activePointer = null;
    final wasErasing = _isErasingGesture;
    _isErasingGesture = false;
    final stroke = _activeStroke;
    if (wasErasing || stroke == null) {
      setState(() {
        _activeStroke = null;
        _eraserPos = null;
      });
      return;
    }
    setState(() {
      _activeStroke = null;
      _eraserPos = null;
      if (stroke.points.isNotEmpty) {
        _strokes.add(stroke);
      }
    });
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    Haptics.selection();
    setState(() => _redoStack.add(_strokes.removeLast()));
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    Haptics.selection();
    setState(() => _strokes.add(_redoStack.removeLast()));
  }

  void _clear() {
    if (_strokes.isEmpty) return;
    Haptics.medium();
    setState(() {
      _redoStack.addAll(_strokes.reversed);
      _strokes.clear();
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final size = _canvasSize;
      const pixelRatio = 2.0;
      final outW = (size.width * pixelRatio).round().clamp(100, 4096);
      final outH = (size.height * pixelRatio).round().clamp(100, 4096);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      );
      canvas.scale(outW / size.width, outH / size.height);

      _CanvasPainter(
        strokes: _strokes,
        activeStroke: null,
        backgroundImage: _backgroundImage,
        paperStyle: _isMarkup ? PaperStyle.blank : _paperStyle,
        isMarkup: _isMarkup,
      ).paint(canvas, size);

      final picture = recorder.endRecording();
      final image = await picture.toImage(outW, outH);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();

      if (byteData == null) throw Exception('Failed to encode PNG');
      final dir = await getTemporaryDirectory();
      final prefix = _isMarkup ? 'markup' : 'paper_note';
      final filePath = path.join(
        dir.path,
        '${prefix}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await File(filePath).writeAsBytes(byteData.buffer.asUint8List());
      Haptics.success();
      if (mounted) Navigator.of(context).pop(filePath);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.anchor;
    return Scaffold(
      backgroundColor: _isMarkup
          ? const Color(0xFF121212)
          : const Color(0xFFFDFBF7),
      appBar: AppBar(
        backgroundColor: colors.appSurface,
        foregroundColor: colors.appText,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.title,
          style: AppTypography.row.copyWith(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: _stylusOnly
                ? 'S-Pen only (tap to allow finger)'
                : 'Pen + Finger (tap for S-Pen only)',
            icon: Icon(
              _stylusOnly ? LucideIcons.penTool : LucideIcons.hand,
              color: _stylusOnly ? colors.accentStrong : colors.appText,
            ),
            onPressed: () {
              Haptics.selection();
              setState(() => _stylusOnly = !_stylusOnly);
            },
          ),
          if (!_isMarkup)
            IconButton(
              tooltip: 'Paper style',
              icon: Icon(
                _paperStyle == PaperStyle.grid
                    ? LucideIcons.grid3x3
                    : LucideIcons.alignJustify,
              ),
              onPressed: () {
                Haptics.selection();
                setState(() {
                  _paperStyle = PaperStyle
                      .values[(_paperStyle.index + 1) % PaperStyle.values.length];
                });
              },
            ),
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(LucideIcons.undo2),
            onPressed: _strokes.isEmpty ? null : _undo,
          ),
          IconButton(
            tooltip: 'Redo',
            icon: const Icon(LucideIcons.redo2),
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(LucideIcons.trash2),
            onPressed: _strokes.isEmpty ? null : _clear,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                if (size.width > 0 && size.height > 0) {
                  _canvasSize = size;
                }
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _CanvasPainter(
                      strokes: _strokes,
                      activeStroke: _activeStroke,
                      backgroundImage: _backgroundImage,
                      paperStyle: _isMarkup ? PaperStyle.blank : _paperStyle,
                      isMarkup: _isMarkup,
                      eraserPos: _eraserPos,
                    ),
                  ),
                );
              },
            ),
          ),
          _PenToolbar(
            colors: _penColors,
            widths: _penWidths,
            selectedColor: _selectedColor,
            selectedWidth: _selectedWidth,
            isEraser: _isEraser,
            onSelectColor: (c) => setState(() {
              _selectedColor = c;
              _isEraser = false;
            }),
            onSelectWidth: (w) => setState(() => _selectedWidth = w),
            onToggleEraser: () => setState(() => _isEraser = !_isEraser),
          ),
        ],
      ),
    );
  }
}

class _PenToolbar extends StatelessWidget {
  const _PenToolbar({
    required this.colors,
    required this.widths,
    required this.selectedColor,
    required this.selectedWidth,
    required this.isEraser,
    required this.onSelectColor,
    required this.onSelectWidth,
    required this.onToggleEraser,
  });

  final List<({String label, Color color})> colors;
  final List<double> widths;
  final Color selectedColor;
  final double selectedWidth;
  final bool isEraser;
  final ValueChanged<Color> onSelectColor;
  final ValueChanged<double> onSelectWidth;
  final VoidCallback onToggleEraser;

  @override
  Widget build(BuildContext context) {
    final theme = context.anchor;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: theme.appSurface,
          border: Border(
            top: BorderSide(color: theme.appText.withValues(alpha: 0.08)),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              spacing: 12,
              children: [
                for (final item in colors)
                  GestureDetector(
                    onTap: () {
                      Haptics.selection();
                      onSelectColor(item.color);
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: item.color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: !isEraser && selectedColor == item.color
                              ? theme.accentStrong
                              : Colors.white.withValues(alpha: 0.4),
                          width: !isEraser && selectedColor == item.color
                              ? 3
                              : 1.5,
                        ),
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: () {
                    Haptics.selection();
                    onToggleEraser();
                  },
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isEraser
                          ? theme.accentStrong.withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isEraser
                            ? theme.accentStrong
                            : theme.appText.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.eraser,
                      size: 18,
                      color: isEraser ? theme.accentStrong : theme.appText,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                for (final w in widths)
                  GestureDetector(
                    onTap: () {
                      Haptics.selection();
                      onSelectWidth(w);
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selectedWidth == w
                            ? theme.accentStrong.withValues(alpha: 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Container(
                        width: w * 2.2,
                        height: w * 2.2,
                        decoration: BoxDecoration(
                          color: theme.appText,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.strokes,
    required this.activeStroke,
    required this.backgroundImage,
    required this.paperStyle,
    required this.isMarkup,
    this.eraserPos,
  });

  final List<_InkStroke> strokes;
  final _InkStroke? activeStroke;
  final ui.Image? backgroundImage;
  final PaperStyle paperStyle;
  final bool isMarkup;
  final Offset? eraserPos;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = isMarkup ? const Color(0xFF121212) : const Color(0xFFFDFBF7);
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (backgroundImage != null) {
      final img = backgroundImage!;
      final fitted = applyBoxFit(
        BoxFit.contain,
        Size(img.width.toDouble(), img.height.toDouble()),
        size,
      );
      final dst = Alignment.center.inscribe(
        fitted.destination,
        Offset.zero & size,
      );
      final src = Rect.fromLTWH(
        0,
        0,
        img.width.toDouble(),
        img.height.toDouble(),
      );
      canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else if (paperStyle == PaperStyle.ruled) {
      final linePaint = Paint()
        ..color = const Color(0xFFDCE4EE)
        ..strokeWidth = 1;
      for (double y = 40; y < size.height; y += 36) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
      }
      final marginPaint = Paint()
        ..color = const Color(0xFFF1C6C6)
        ..strokeWidth = 1.2;
      canvas.drawLine(
        const Offset(52, 0),
        Offset(52, size.height),
        marginPaint,
      );
    } else if (paperStyle == PaperStyle.grid) {
      final dotPaint = Paint()..color = const Color(0xFFCBD5E1);
      for (double y = 24; y < size.height; y += 28) {
        for (double x = 24; x < size.width; x += 28) {
          canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
        }
      }
    }

    canvas.saveLayer(Offset.zero & size, Paint());
    for (final stroke in strokes) {
      _drawStroke(canvas, stroke);
    }
    if (activeStroke != null) {
      _drawStroke(canvas, activeStroke!);
    }
    canvas.restore();

    if (eraserPos != null) {
      final ring = Paint()
        ..color = isMarkup ? Colors.white70 : Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(eraserPos!, 14, ring);
    }
  }

  void _drawStroke(Canvas canvas, _InkStroke stroke) {
    final pts = stroke.points;
    if (pts.isEmpty) return;

    final paint = Paint()
      ..color = stroke.isEraser ? Colors.transparent : stroke.color
      ..blendMode = stroke.isEraser ? BlendMode.clear : BlendMode.srcOver
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (pts.length == 1) {
      paint.style = PaintingStyle.fill;
      canvas.drawCircle(
        pts.first.offset,
        (stroke.baseWidth * pts.first.pressure) / 2,
        paint,
      );
      return;
    }

    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      paint.strokeWidth =
          stroke.baseWidth * ((p0.pressure + p1.pressure) * 0.5);
      canvas.drawLine(p0.offset, p1.offset, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}
