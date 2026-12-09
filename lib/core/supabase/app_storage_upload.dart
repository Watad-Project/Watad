import 'dart:developer';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// A file type the storage buckets take (ARCHITECTURE.md §8).
enum AppUploadType {
  pdf('pdf', 'application/pdf'),
  jpeg('jpg', 'image/jpeg'),
  png('png', 'image/png'),
  webp('webp', 'image/webp');

  const AppUploadType(this.extension, this.contentType);

  /// The extension the object key gets, lower case.
  final String extension;

  /// The `Content-Type` sent with the upload.
  final String contentType;

  /// Photos: JPEG, PNG and WebP.
  static const Set<AppUploadType> images = {jpeg, png, webp};

  /// Documents (deeds, receipts, licences): PDF, JPEG and PNG.
  static const Set<AppUploadType> documents = {pdf, jpeg, png};

  /// The type of a file: from its first bytes when they say, otherwise from
  /// the extension of [fileName]. Null when it is none of these.
  static AppUploadType? of(Uint8List bytes, String fileName) =>
      _sniff(bytes) ?? _byExtension(AppStorageUpload.extensionOf(fileName));

  static AppUploadType? _byExtension(String? extension) => switch (extension) {
    'pdf' => pdf,
    'jpg' || 'jpeg' => jpeg,
    'png' => png,
    'webp' => webp,
    _ => null,
  };

  static AppUploadType? _sniff(Uint8List b) {
    bool starts(List<int> magic, [int at = 0]) {
      if (b.length < at + magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (b[at + i] != magic[i]) return false;
      }
      return true;
    }

    if (starts(const [0x25, 0x50, 0x44, 0x46])) return pdf; // %PDF
    if (starts(const [0xFF, 0xD8, 0xFF])) return jpeg;
    if (starts(const [0x89, 0x50, 0x4E, 0x47])) return png; // .PNG
    if (starts(const [0x52, 0x49, 0x46, 0x46]) && // RIFF....WEBP
        starts(const [0x57, 0x45, 0x42, 0x50], 8)) {
      return webp;
    }
    return null;
  }
}

/// Why a file couldn't be uploaded. `guardSupabaseCall` turns it into an
/// `UploadFailure` with its own message.
enum AppUploadProblem {
  /// Not one of the types the bucket takes.
  unsupportedType,

  /// Larger than the bucket takes.
  tooLarge,

  /// Storage refused it for another reason (the real error is logged).
  rejected,
}

/// Thrown by [AppStorageUpload.upload] when the file didn't reach storage.
final class AppUploadException implements Exception {
  const AppUploadException(this.problem, [this.cause]);

  final AppUploadProblem problem;

  /// The storage error behind it, for logs only.
  final Object? cause;

  @override
  String toString() => 'AppUploadException($problem, $cause)';
}

/// Every upload to Supabase Storage goes through here, so the object key
/// never holds the picked file's own name.
///
/// The key is `<folder>/<timestamp>_<random>.<ext>`: ASCII only. File names
/// can be Arabic, hold spaces or emoji, and iOS wraps them in invisible
/// direction marks (U+200E, U+2068, U+2069); Storage refuses such keys
/// with 400 "Invalid key". Keep the picked name for display only.
///
/// ```dart
/// final path = await AppStorageUpload.upload(
///   _client.storage.from('project-deeds'),
///   folder: userId,
///   bytes: await File(filePath).readAsBytes(),
///   fileName: pickedName,
///   types: AppUploadType.documents,
/// );
/// ```
abstract final class AppStorageUpload {
  static final Random _random = Random.secure();

  /// Invisible characters: zero-width, direction marks and isolates, BOM.
  static final RegExp _invisible = RegExp(
    r'[\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
  );

  /// Folders are ids joined by `/`, never user text.
  static final RegExp _safeFolder = RegExp(
    r'^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$',
  );

  /// The lower-case extension of [fileName], without invisible characters;
  /// null when it has none.
  static String? extensionOf(String fileName) {
    final name = fileName
        .replaceAll(_invisible, '')
        .split(RegExp(r'[\\/]'))
        .last
        .trim();
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return null;
    return name.substring(dot + 1).trim().toLowerCase();
  }

  /// A new object key in [folder] for a file of [type]:
  /// `<folder>/<milliseconds>_<16 random hex digits>.<ext>`.
  static String objectKey(String folder, AppUploadType type, {DateTime? now}) {
    if (!_safeFolder.hasMatch(folder)) {
      throw ArgumentError.value(folder, 'folder', 'ids and "/" only');
    }
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final random = [
      for (var i = 0; i < 8; i++)
        _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return '$folder/${stamp}_$random.${type.extension}';
  }

  /// Uploads [bytes] into [folder] of [bucket] under a new key, and returns
  /// the key (the path to save in the database).
  ///
  /// [fileName] is the picked file's name, used only to tell its type when
  /// the bytes don't. Throws [AppUploadException] when the type isn't in
  /// [types] or storage refuses the file; a lost connection or an expired
  /// session is rethrown as it is.
  static Future<String> upload(
    StorageFileApi bucket, {
    required String folder,
    required Uint8List bytes,
    required String fileName,
    Set<AppUploadType> types = const {...AppUploadType.values},
  }) async {
    final type = AppUploadType.of(bytes, fileName);
    if (type == null || !types.contains(type)) {
      log(
        'Upload refused before sending: unsupported type',
        name: 'watad.storage',
        error: 'bucket=${bucket.bucketId} type=$type',
      );
      throw const AppUploadException(AppUploadProblem.unsupportedType);
    }
    final key = objectKey(folder, type);
    try {
      await bucket.uploadBinary(
        key,
        bytes,
        fileOptions: FileOptions(contentType: type.contentType),
      );
    } on StorageException catch (error, stackTrace) {
      log(
        'Upload failed: bucket=${bucket.bucketId} key=$key '
        'status=${error.statusCode} error=${error.error}',
        name: 'watad.storage',
        error: error,
        stackTrace: stackTrace,
      );
      // An expired session is the auth error it is.
      if (error.statusCode == '401') rethrow;
      throw AppUploadException(_problemOf(error), error);
    }
    return key;
  }

  static AppUploadProblem _problemOf(StorageException error) {
    final text = '${error.error} ${error.message}'.toLowerCase();
    if (error.statusCode == '413' ||
        text.contains('too large') ||
        text.contains('maximum allowed size')) {
      return AppUploadProblem.tooLarge;
    }
    if (error.statusCode == '415' || text.contains('mime')) {
      return AppUploadProblem.unsupportedType;
    }
    return AppUploadProblem.rejected;
  }
}
