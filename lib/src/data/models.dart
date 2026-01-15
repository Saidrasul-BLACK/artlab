import 'dart:ui';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';

class DrawingPoint {
  final Offset offset;
  final Color color;
  final double size;
  final bool isEraser;

  const DrawingPoint({
    required this.offset,
    required this.color,
    required this.size,
    required this.isEraser,
  });
}

class ImageMetadata {
  final String id;
  final String title;
  final DateTime createdAt;
  final String authorId;

  final String imageUrl;

  // Used to render Image.memory quickly; persisted to Firestore as Blob when present.
  final Uint8List? pngBytes;

  const ImageMetadata({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.authorId,
    required this.imageUrl,
    this.pngBytes,
  });

  Map<String, dynamic> toFirestore() {
    final map = <String, dynamic>{
      'id': id,
      'title': title,
      // Store dates as Firestore Timestamp for sorting/queries. [web:146]
      'createdAt': Timestamp.fromDate(createdAt), // [web:146]
      'authorId': authorId,
      'imageUrl': imageUrl,
    };

    // Firestore binary field is Blob, backed by Uint8List. [web:140]
    if (pngBytes != null && pngBytes!.isNotEmpty) {
      map['png'] = Blob(pngBytes!); // [web:140]
    }

    return map;
  }

  factory ImageMetadata.fromFirestore(Map<String, dynamic> json) {
    final createdAt = json['createdAt'];

    Uint8List? bytes;
    final png = json['png'];
    if (png is Blob) {
      bytes = png.bytes; // Blob.bytes returns Uint8List. [web:140]
    }

    return ImageMetadata(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      // Timestamp -> DateTime via toDate(). [web:146]
      createdAt: createdAt is Timestamp ? createdAt.toDate() : DateTime.now(), // [web:146]
      authorId: (json['authorId'] ?? '') as String,
      imageUrl: (json['imageUrl'] ?? '') as String,
      pngBytes: bytes,
    );
  }
}
