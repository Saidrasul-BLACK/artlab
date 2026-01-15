import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/painting.dart' as painting;

import 'models.dart';
import 'services.dart';

// SERVICE PROVIDERS (DI)

final authServiceProvider = Provider((ref) => AuthService());
final storageServiceProvider = Provider((ref) => StorageService());
final drawingServiceProvider = Provider((ref) => DrawingService());

// AUTH STATE

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(authStateProvider).value?.uid;
});

enum ToolType { download, background, pen, color, eraser, more }

// DRAWING STATE (strokes + undo/redo + optional background ui.Image)

class DrawingState {
  final List<List<DrawingPoint>> strokes; // list of strokes; each stroke is list of points
  final List<List<DrawingPoint>> undone; // redo stack
  final Color color;
  final double brushSize;
  final bool isEraser;
  final ToolType activeTool;

  // Pre-decoded image so painter stays synchronous.
  final ui.Image? background;

  const DrawingState({
    this.strokes = const [],
    this.undone = const [],
    this.color = Colors.black,
    this.brushSize = 5.0,
    this.isEraser = false,
    this.background,
    this.activeTool = ToolType.pen,
  });

  bool get canUndo => strokes.isNotEmpty;
  bool get canRedo => undone.isNotEmpty;

  DrawingState copyWith({
    List<List<DrawingPoint>>? strokes,
    List<List<DrawingPoint>>? undone,
    Color? color,
    double? brushSize,
    bool? isEraser,
    ToolType? activeTool,
    ui.Image? background,
  }) {
    return DrawingState(
      strokes: strokes ?? this.strokes,
      undone: undone ?? this.undone,
      color: color ?? this.color,
      brushSize: brushSize ?? this.brushSize,
      isEraser: isEraser ?? this.isEraser,
      activeTool: activeTool ?? this.activeTool,
      background: background ?? this.background,
    );
  }
}

class DrawingNotifier extends Notifier<DrawingState> {
  @override
  DrawingState build() => const DrawingState();

  void reset() {
    state = const DrawingState();
  }

  void setActiveTool(ToolType tool) {
    state = state.copyWith(activeTool: tool);
  }

  void startStroke(Offset offset) {
    final p = DrawingPoint(
      offset: offset,
      color: state.isEraser ? Colors.white : state.color,
      size: state.brushSize,
      isEraser: state.isEraser,
    );

    state = state.copyWith(
      strokes: [...state.strokes, [p]],
      undone: const [], // new action clears redo history
    );
  }

  void addPoint(Offset offset) {
    if (state.strokes.isEmpty) {
      startStroke(offset);
      return;
    }

    final lastStroke = state.strokes.last;
    final p = DrawingPoint(
      offset: offset,
      color: state.isEraser ? Colors.white : state.color,
      size: state.brushSize,
      isEraser: state.isEraser,
    );

    final updatedLastStroke = [...lastStroke, p];
    final updatedStrokes = [...state.strokes]..removeLast();
    updatedStrokes.add(updatedLastStroke);

    state = state.copyWith(strokes: updatedStrokes);
  }

  void endStroke() {
    // no-op (stroke is already persisted in strokes)
  }

  void setColor(Color color) {
    state = state.copyWith(color: color, isEraser: false);
  }

  void setBrushSize(double size) {
    state = state.copyWith(brushSize: size);
  }

  void toggleEraser() {
    state = state.copyWith(isEraser: !state.isEraser);
  }

  void clearCanvas() {
    state = state.copyWith(strokes: const [], undone: const []);
  }

  void undo() {
    if (state.strokes.isEmpty) return;

    final updatedStrokes = [...state.strokes];
    final last = updatedStrokes.removeLast();

    state = state.copyWith(
      strokes: updatedStrokes,
      undone: [...state.undone, last],
    );
  }

  void redo() {
    if (state.undone.isEmpty) return;

    final updatedUndone = [...state.undone];
    final lastUndone = updatedUndone.removeLast();

    state = state.copyWith(
      strokes: [...state.strokes, lastUndone],
      undone: updatedUndone,
    );
  }

  Future<void> setBackgroundBytes(Uint8List bytes) async {
    // For animated images, decodeImageFromList returns the first frame. [web:92]
    final ui.Image image = await painting.decodeImageFromList(bytes); // [web:92]
    state = state.copyWith(background: image);
  }

  void removeBackground() {
    state = state.copyWith(background: null);
  }
}

final drawingProvider =
NotifierProvider<DrawingNotifier, DrawingState>(DrawingNotifier.new);

// ============================================================================
// GALLERY / IMAGES
// ============================================================================
final fetchImagesProvider = FutureProvider<List<ImageMetadata>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return [];
  return ref.watch(storageServiceProvider).fetchUserImages(userId);
});

final uploadImageProvider =
FutureProvider.family<void, (Uint8List, ImageMetadata)>((ref, args) async {
  final (pngBytes, metadata) = args;

  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) throw 'User not authenticated';

  final drawing = ref.watch(drawingServiceProvider);
  final storage = ref.watch(storageServiceProvider);

  final compressed = drawing.compressPng(pngBytes);
  await storage.uploadImage(
    userId: userId,
    pngBytes: compressed,
    metadata: metadata,
  );

  // Refresh list after upload (refresh = invalidate + immediate read). [web:108]
  ref.refresh(fetchImagesProvider);
});

final deleteImageProvider =
FutureProvider.family<void, String>((ref, imageId) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) throw 'User not authenticated';

  await ref
      .watch(storageServiceProvider)
      .deleteImage(userId: userId, imageId: imageId);

  // Refresh list after delete. [web:108]
  ref.refresh(fetchImagesProvider);
});
