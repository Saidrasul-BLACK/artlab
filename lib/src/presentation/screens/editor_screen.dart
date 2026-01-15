import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Editor screen for drawing:
/// - Works both in "create new" and "edit existing" modes (via [image]).
/// - Uses Riverpod for drawing state and side-effects (upload/local save).
/// - Exports the rendered canvas via [RepaintBoundary] snapshot.
class EditorScreen extends ConsumerStatefulWidget {
  final ImageMetadata? image;

  const EditorScreen({super.key, this.image});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  /// Key to locate the [RenderRepaintBoundary] for PNG capture.
  /// Keeping it inside State (not rebuild-dependent) avoids snapshot targeting issues.
  final GlobalKey _repaintKey = GlobalKey();

  /// UI/UX guard: blocks repeated taps and concurrent async operations.
  /// Reused for both cloud save and gallery export.
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    // Run after first frame so that providers and render tree are ready.
    // Also avoids doing heavy work synchronously in initState.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final n = ref.read(drawingProvider.notifier);

      // Always start with a clean drawing state when opening the editor.
      // If this is an "edit" flow, background bytes are restored below.
      n.reset();

      // When editing: restore background from stored PNG bytes.
      // (Strokes/overlays are assumed to be stored in drawingProvider state or baked into the PNG.)
      final bytes = widget.image?.pngBytes;
      if (bytes != null && bytes.isNotEmpty) {
        await n.setBackgroundBytes(bytes);
      }
    });
  }

  /// Pick a background image from the gallery and set it as canvas background.
  Future<void> _pickBackground() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    await ref.read(drawingProvider.notifier).setBackgroundBytes(bytes);
  }

  /// Captures the canvas widget subtree into PNG bytes.
  ///
  /// Note:
  /// - The output resolution scales with [pixelRatio]. Higher = sharper but more memory/time. [web:1]
  /// - This captures exactly what's inside [RepaintBoundary] (background + strokes + any overlays inside it).
  Future<Uint8List?> _capturePng({double pixelRatio = 3.0}) async {
    final ctx = _repaintKey.currentContext;
    if (ctx == null) return null;

    final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;

    // pixelRatio scales the output image size (higher = sharper, more memory). [web:1]
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;

    return byteData.buffer.asUint8List();
  }

  /// Saves the current canvas:
  /// 1) Validates user session.
  /// 2) Captures PNG snapshot.
  /// 3) Uploads to backend (cloud).
  /// 4) Attempts local persistence for faster reload/offline.
  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final userId = ref.read(currentUserIdProvider);
      if (userId == null) {
        if (mounted) showError(context, 'Нужно войти в аккаунт');
        return;
      }

      final pngBytes = await _capturePng();
      if (pngBytes == null || pngBytes.isEmpty) {
        if (mounted) showError(context, 'Не удалось сохранить: пустое изображение');
        return;
      }

      // Keep stable id when editing; generate a new one when creating.
      final isEdit = widget.image != null;
      final id = isEdit ? widget.image!.id : const Uuid().v4();

      // Metadata policy:
      // - On edit: preserve createdAt/title (current implementation).
      // - If "updatedAt" is needed, it should be added to the model.
      final meta = ImageMetadata(
        id: id,
        title: isEdit ? widget.image!.title : 'Рисунок ${DateTime.now().toLocal()}',
        createdAt: isEdit ? widget.image!.createdAt : DateTime.now(),
        authorId: userId,
        imageUrl: '',
      );

      // Upload is delegated to provider to keep UI thin and testable.
      await ref.read(uploadImageProvider((pngBytes, meta)).future);

      // Local save is best-effort: user flow should succeed even if it fails.
      final localPath = await ref.read(drawingServiceProvider).saveImageLocally(pngBytes, id);

      // mounted-check protects against using context after async work.
      if (mounted) {
        String message = localPath != null
            ? 'Сохранено в облако и на устройство'
            : 'Сохранено в облако (локальное сохранение не удалось)';
        showSuccess(context, message);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showError(context, 'Ошибка сохранения: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Shares the current canvas as a PNG file using share_plus. [web:13]
  Future<void> _share() async {
    try {
      final pngBytes = await _capturePng();
      if (pngBytes == null || pngBytes.isEmpty) return;

      await Share.shareXFiles(
        [XFile.fromData(pngBytes, name: 'drawing.png', mimeType: 'image/png')],
        text: 'Сделано в ArtLab',
      );
    } catch (e) {
      if (mounted) showError(context, 'Ошибка шаринга: $e');
    }
  }

  /// Saves the captured PNG to the device gallery.
  /// The plugin returns a Map that includes success flag and optional file path. [web:9]
  Future<void> _downloadToGallery() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      // Keep pixelRatio explicit for gallery export quality. [web:1]
      final pngBytes = await _capturePng(pixelRatio: 3.0);
      if (pngBytes == null || pngBytes.isEmpty) {
        if (mounted) showError(context, 'Не удалось сохранить: пустое изображение');
        return;
      }

      final result = await ImageGallerySaverPlus.saveImage(
        pngBytes,
        name: 'drawing_${DateTime.now().millisecondsSinceEpoch}',
        quality: 100,
        // isReturnImagePathOfIOS: true, // enable if you need the saved path on iOS
      ); // result: {"isSuccess": true, "filePath": "..."} [web:9]

      final ok = result['isSuccess'] == true;
      final filePath = result['filePath'];

      if (!mounted) return;
      ok
          ? showSuccess(context, 'Сохранено в галерею${filePath != null ? ': $filePath' : ''}')
          : showError(context, 'Не удалось сохранить: ${result['errorMessage'] ?? result}');
    } catch (e) {
      if (mounted) showError(context, 'Ошибка сохранения: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Fixed color palette dialog (faster UX vs full color picker).
  void _showColorPalette() {
    final drawing = ref.read(drawingProvider);
    final colors = [
      // White & grays
      Colors.white,
      const Color(0xFFE0E0E0),
      const Color(0xFFC0C0C0),
      const Color(0xFF808080),
      const Color(0xFF404040),
      Colors.black,

      // Blues
      const Color(0xFF003366),
      const Color(0xFF0066CC),
      const Color(0xFF0099FF),
      const Color(0xFF00CCFF),
      const Color(0xFF00FFFF),

      // Purples
      const Color(0xFF330066),
      const Color(0xFF6600CC),
      const Color(0xFF9900FF),
      const Color(0xFFCC00FF),
      const Color(0xFFFF00FF),

      // Reds
      const Color(0xFF660000),
      const Color(0xFFCC0000),
      const Color(0xFFFF0000),
      const Color(0xFFFF3333),
      const Color(0xFFFF6666),

      // Oranges
      const Color(0xFF663300),
      const Color(0xFFCC6600),
      const Color(0xFFFF9900),
      const Color(0xFFFFCC00),
      const Color(0xFFFFFF00),

      // Yellows
      const Color(0xFF666600),
      const Color(0xFFCCCC00),
      const Color(0xFFFFFF00),
      const Color(0xFFFFFF66),
      const Color(0xFFFFFFCC),

      // Greens
      const Color(0xFF006600),
      const Color(0xFF00CC00),
      const Color(0xFF00FF00),
      const Color(0xFF66FF66),
      const Color(0xFFCCFFCC),
    ];

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выберите цвет'),
        content: SizedBox(
          width: 320,
          child: GridView.count(
            shrinkWrap: true,
            crossAxisCount: 6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final color in colors)
                GestureDetector(
                  onTap: () {
                    ref.read(drawingProvider.notifier).setColor(color);
                    Navigator.pop(ctx);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        // Selected color highlight.
                        color: drawing.color == color
                            ? Colors.white
                            : Colors.transparent,
                        width: drawing.color == color ? 3 : 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Brush size quick controls.
  /// Uses Consumer to rebuild only the sheet content, not the whole screen.
  void _showBrushSizeSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1a1a1a),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Consumer(
          builder: (context, ref, child) {
            final drawingState = ref.watch(drawingProvider);

            return Row(
              children: [
                Expanded(
                  child: Slider(
                    value: drawingState.brushSize,
                    min: 1,
                    max: 20,
                    activeColor: const Color(0xFF888888),
                    inactiveColor: const Color(0xFF2a2a2a),
                    onChanged: (v) =>
                        ref.read(drawingProvider.notifier).setBrushSize(v),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 30,
                  child: Text(
                    drawingState.brushSize.toStringAsFixed(0),
                    style: const TextStyle(
                      color: Color(0xFF888888),
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Reusable UI helper for a tool button (currently not used in this file).
  /// Keeping it can be useful for future refactoring to remove duplicated button layout code.
  Widget _toolButton({
    required bool selected,
    required VoidCallback onTap,
    required String asset,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 45,
        height: 45,
        decoration: BoxDecoration(
          color: const Color(0xFF2a2a2a),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Colors.green : Colors.transparent,
            width: 2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(
            asset,
            width: 20,
            height: 20,
            color: selected ? Colors.green : Colors.white,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    // Rebuild the screen when drawing state changes (tool, color, strokes, etc.).
    final drawing = ref.watch(drawingProvider);

    // Read notifier once; calling methods on it should not cause rebuilds by itself.
    final n = ref.read(drawingProvider.notifier);

    final isDownloadSelected = drawing.activeTool == ToolType.download;
    final isBackgroundSelected = drawing.activeTool == ToolType.background;
    final isPenSelected = drawing.activeTool == ToolType.pen;
    final isEraserSelected = drawing.activeTool == ToolType.eraser;
    final isColorSelected = drawing.activeTool == ToolType.color;

    return Scaffold(
      backgroundColor: Colors.black, // background behind rounded corners
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(20),
          ),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: AppBar(
              title: const Text(
                'Новое изображение',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              centerTitle: true,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              actions: [
                IconButton(
                  // Avoid sending multiple uploads while one is in progress.
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check, color: Colors.white),
                ),
              ],
              backgroundColor: const Color(0x351C75).withOpacity(0.65),
              elevation: 0,
            ),
          ),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Static background layers (not part of exported canvas).
          Image.asset('assets/images/bg_gradient.jpg', fit: BoxFit.fill),
          Image.asset('assets/images/bg_pattern.jpg', fit: BoxFit.fill),

          Column(
            children: [
              // Tools row.
              Container(
                color: Colors.transparent,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const SizedBox(width: 12),

                    // Download
                    GestureDetector(
                      onTap: () {
                        // Tool selection is reflected in UI highlight.
                        n.setActiveTool(ToolType.download);
                        _downloadToGallery();
                      },
                      child: Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2a2a2a),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDownloadSelected ? Colors.green : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset(
                            'assets/icons/Frame1.png',
                            width: 20,
                            height: 20,
                            color: isDownloadSelected ? Colors.green : Colors.white,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Layers/Folder
                    GestureDetector(
                      onTap: () async {
                        n.setActiveTool(ToolType.background);
                        await _pickBackground();
                      },
                      child: Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2a2a2a),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isBackgroundSelected ? Colors.green : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset(
                            'assets/icons/Frame5.png',
                            width: 20,
                            height: 20,
                            color: isBackgroundSelected ? Colors.green : Colors.white,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Pen/Draw
                    GestureDetector(
                      onTap: () {
                        n.setActiveTool(ToolType.pen);

                        // Ensure we leave eraser mode when switching back to pen.
                        n.setColor(drawing.color); // выключает ластик (isEraser=false)

                        _showBrushSizeSheet();
                      },
                      child: Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2a2a2a),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isPenSelected ? Colors.green : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset(
                            'assets/icons/Frame4.png',
                            width: 20,
                            height: 20,
                            color: isPenSelected ? Colors.green : Colors.white,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Eraser
                    GestureDetector(
                      onTap: () {
                        n.setActiveTool(ToolType.eraser);

                        // Toggle only if not already in eraser mode (prevents accidental off-switch).
                        if (!drawing.isEraser) n.toggleEraser(); // включаем, если ещё не включен
                      },
                      child: Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2a2a2a),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isEraserSelected ? Colors.green : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/icons/Frame3.png',
                            width: 20,
                            height: 20,
                            color: isEraserSelected ? Colors.green : Colors.white,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Color picker
                    GestureDetector(
                      onTap: () {
                        n.setActiveTool(ToolType.color);
                        _showColorPalette();
                      },
                      child: Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2a2a2a),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isColorSelected ? Colors.green : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/icons/Frame2.png',
                            width: 20,
                            height: 20,
                            color: isColorSelected ? Colors.green : Colors.white,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Canvas area.
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: AspectRatio(
                      // Fixed aspect ratio makes output predictable across devices.
                      aspectRatio: 2.5 / 4,
                      child: RepaintBoundary(
                        // Everything inside is what will be exported as PNG.
                        key: _repaintKey,
                        child: GestureDetector(
                          // Drawing input goes to the drawing provider (keeps UI stateless).
                          onPanStart: (d) => ref.read(drawingProvider.notifier).startStroke(d.localPosition),
                          onPanUpdate: (d) => ref.read(drawingProvider.notifier).addPoint(d.localPosition),
                          onPanEnd: (d) => ref.read(drawingProvider.notifier).endStroke(),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              decoration: BoxDecoration(
                                // Explicit background prevents exporting transparent/black canvas.
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: CustomPaint(
                                painter: CanvasPainter(drawing),
                                size: Size.infinite,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
