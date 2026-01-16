import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image/image.dart' as img;
import 'models.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Single source of truth for auth session changes (login/logout/session restore).
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<UserCredential> register(String email, String password) async {
    try {
      return await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('REGISTER FirebaseAuthException code=${e.code} message=${e.message}');
      throw _mapFirebaseError(e); // пока оставь
    } catch (e) {
      debugPrint('REGISTER Unknown error: $e');
      rethrow;
    }
  }

  Future<UserCredential> login(String email, String password) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('LOGIN FirebaseAuthException code=${e.code} message=${e.message}');
      throw _mapFirebaseError(e);
    } catch (e) {
      debugPrint('LOGIN Unknown error: $e');
      rethrow;
    }
  }

  Future<void> signOut() => _auth.signOut();

  // Maps Firebase error codes to user-friendly RU messages.
  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'Пользователь не найден';
      case 'wrong-password':
        return 'Неверный пароль';
      case 'email-already-in-use':
        return 'Email уже используется';
      case 'invalid-email':
        return 'Некорректный email';
      case 'weak-password':
        return 'Слишком слабый пароль';
      case 'user-disabled':
        return 'Пользователь отключен';
      case 'network-request-failed':
        return 'Проблема сети. Попробуйте другую сеть/VPN.';
      case 'configuration-not-found':
        return 'Firebase Auth: configuration-not-found (проверь проект/ключ/сеть).';
      default:
        return 'Ошибка авторизации: ${e.message ?? e.code}';
    }
  }
}

class StorageService {
  final _db = FirebaseFirestore.instance;

  // Keep images scoped per user: users/{uid}/images/{imageId}.
  CollectionReference<Map<String, dynamic>> _imagesCol(String userId) =>
      _db.collection('users').doc(userId).collection('images');

  Future<void> uploadImage({
    required String userId,
    required Uint8List pngBytes,
    required ImageMetadata metadata,
  }) async {
    // Firestore document max size is 1 MiB; storing raw image bytes here requires aggressive compression.
    if (pngBytes.length > 950 * 1024) {
      throw 'Слишком большой файл для Firestore. Сильнее сожми/уменьши.';
    }

    await _imagesCol(userId).doc(metadata.id).set({
      'id': metadata.id,
      'title': metadata.title,
      'createdAt': Timestamp.fromDate(metadata.createdAt),
      'authorId': metadata.authorId,
      'png': Blob(pngBytes), // Firestore supports Blob bytes from Uint8List.
    });
  }

  Future<List<ImageMetadata>> fetchUserImages(String userId) async {
    final snap = await _imagesCol(userId)
        .orderBy('createdAt', descending: true)
        .get();

    return snap.docs.map((d) {
      final data = d.data();

      final png = data['png'];

      Uint8List? bytes;
      if (png is Blob) {
        bytes = png.bytes;
      } else if (png is List && png.isNotEmpty && png.first is int) {
        bytes = Uint8List.fromList(png.cast<int>());
      } else if (png is Uint8List) {
        bytes = png;
      }

      return ImageMetadata(
        id: (data['id'] as String?) ?? d.id,
        title: (data['title'] as String?) ?? '',
        createdAt: (data['createdAt'] as Timestamp).toDate(),
        authorId: (data['authorId'] as String?) ?? userId,
        imageUrl: '',
        pngBytes: bytes,
      );
    }).toList();
  }

  Future<void> deleteImage({
    required String userId,
    required String imageId,
  }) async {
    await _imagesCol(userId).doc(imageId).delete();
  }
}

class DrawingService {
  /// Input is expected to be PNG bytes (from RepaintBoundary).
  /// Output is a PNG optimized to fit Firestore size constraints.
  Uint8List compressPng(Uint8List pngBytes, {int targetWidth = 1080}) {
    final decoded = img.decodeImage(pngBytes);
    if (decoded == null) return pngBytes;

    final resized = decoded.width > targetWidth ? img.copyResize(decoded, width: targetWidth) : decoded;

    return Uint8List.fromList(img.encodePng(resized, level: 9));
  }

  Future<Uint8List> repaintBoundaryToPng(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return Uint8List(0);
    return data.buffer.asUint8List();
  }

  /// Best-effort local persistence for quick reload/offline access.
  Future<String?> saveImageLocally(Uint8List pngBytes, String imageId) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$imageId.png');
      await file.writeAsBytes(pngBytes);
      debugPrint('Сохранено локально: ${file.path}');
      return file.path;
    } catch (e) {
      debugPrint('Ошибка локального сохранения: $e');
      return null;
    }
  }
}

extension _ImageMetadataCopy on ImageMetadata {
  // Local utility to clone metadata with partial changes (kept private to this file).
  ImageMetadata copyWith({
    String? id,
    String? title,
    DateTime? createdAt,
    String? authorId,
    String? imageUrl,
  }) {
    return ImageMetadata(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      authorId: authorId ?? this.authorId,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}
