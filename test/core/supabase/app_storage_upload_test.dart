import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watad/core/supabase/app_storage_upload.dart';

/// A picked file name as iOS gives it: Arabic, wrapped in direction marks.
const String _arabicDeed = '\u200E\u2068صك تجريبي\u2069.pdf';

final Uint8List _pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 test'));
final Uint8List _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
]);

/// Storage on localhost: records each upload's path and answers [status].
class _FakeStorage {
  late final HttpServer _server;
  final List<String> paths = [];
  int status = 200;
  Map<String, Object?> body = const {'Key': 'ok'};

  Future<SupabaseClient> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      await request.drain<void>();
      paths.add(request.uri.path);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
    return SupabaseClient(
      'http://${_server.address.host}:${_server.port}',
      'anon_key',
    );
  }

  Future<void> stop() => _server.close(force: true);
}

void main() {
  group('extensionOf', () {
    test('ignores direction marks, spaces and case', () {
      expect(AppStorageUpload.extensionOf(_arabicDeed), 'pdf');
      expect(AppStorageUpload.extensionOf('/tmp/x/My Deed .PDF\u200F'), 'pdf');
      expect(AppStorageUpload.extensionOf('photo 😀.JPEG'), 'jpeg');
      expect(AppStorageUpload.extensionOf('no-extension'), isNull);
      expect(AppStorageUpload.extensionOf('.hidden'), isNull);
    });
  });

  group('AppUploadType.of', () {
    test('reads the type from the bytes first, then the name', () {
      expect(AppUploadType.of(_pdf, 'scan.jpg'), AppUploadType.pdf);
      expect(AppUploadType.of(_png, 'photo'), AppUploadType.png);
      expect(AppUploadType.of(Uint8List(0), _arabicDeed), AppUploadType.pdf);
      expect(AppUploadType.of(Uint8List(0), 'a.jpeg'), AppUploadType.jpeg);
      expect(AppUploadType.of(Uint8List(0), 'a.heic'), isNull);
    });
  });

  group('objectKey', () {
    test('is <folder>/<timestamp>_<random>.<ext>, ASCII only', () {
      final key = AppStorageUpload.objectKey(
        'a1b2c3d4-0000-4000-8000-000000000000/projects',
        AppUploadType.jpeg,
        now: DateTime.fromMillisecondsSinceEpoch(1765280000000),
      );

      expect(
        key,
        matches(
          RegExp(
            r'^a1b2c3d4-0000-4000-8000-000000000000/projects/'
            r'1765280000000_[0-9a-f]{16}\.jpg$',
          ),
        ),
      );
    });

    test('is new every time', () {
      final keys = {
        for (var i = 0; i < 50; i++)
          AppStorageUpload.objectKey('user', AppUploadType.pdf),
      };
      expect(keys, hasLength(50));
    });

    test('refuses a folder with user text', () {
      expect(
        () => AppStorageUpload.objectKey('user/صك', AppUploadType.pdf),
        throwsArgumentError,
      );
      expect(
        () => AppStorageUpload.objectKey('', AppUploadType.pdf),
        throwsArgumentError,
      );
    });
  });

  group('upload', () {
    late _FakeStorage storage;
    late SupabaseClient client;

    setUp(() async {
      storage = _FakeStorage();
      client = await storage.start();
    });

    tearDown(() async {
      await client.dispose();
      await storage.stop();
    });

    for (final name in [
      _arabicDeed,
      'my deed scan.pdf',
      'deed 😀.pdf',
      '\u200Edeed.pdf',
    ]) {
      test('a deed named ${jsonEncode(name)} gets a safe key', () async {
        final key = await AppStorageUpload.upload(
          client.storage.from('project-deeds'),
          folder: 'user-1',
          bytes: _pdf,
          fileName: name,
          types: AppUploadType.documents,
        );

        expect(key, matches(RegExp(r'^user-1/\d+_[0-9a-f]{16}\.pdf$')));
        expect(storage.paths.single, '/storage/v1/object/project-deeds/$key');
      });
    }

    test('a type the bucket does not take is not sent', () async {
      await expectLater(
        AppStorageUpload.upload(
          client.storage.from('project-deeds'),
          folder: 'user-1',
          bytes: Uint8List(0),
          fileName: 'photo.webp',
          types: AppUploadType.documents,
        ),
        throwsA(
          isA<AppUploadException>().having(
            (e) => e.problem,
            'problem',
            AppUploadProblem.unsupportedType,
          ),
        ),
      );
      expect(storage.paths, isEmpty);
    });

    test('storage refusing the file is an upload problem', () async {
      storage
        ..status = 400
        ..body = const {
          'statusCode': '400',
          'error': 'InvalidKey',
          'message': 'Invalid key',
        };

      await expectLater(
        AppStorageUpload.upload(
          client.storage.from('project-deeds'),
          folder: 'user-1',
          bytes: _pdf,
          fileName: _arabicDeed,
        ),
        throwsA(
          isA<AppUploadException>()
              .having((e) => e.problem, 'problem', AppUploadProblem.rejected)
              .having((e) => e.cause, 'cause', isA<StorageException>()),
        ),
      );
    });

    test('a file too large is its own problem', () async {
      storage
        ..status = 413
        ..body = const {
          'statusCode': '413',
          'error': 'Payload too large',
          'message': 'The object exceeded the maximum allowed size',
        };

      await expectLater(
        AppStorageUpload.upload(
          client.storage.from('images'),
          folder: 'user-1/projects',
          bytes: _png,
          fileName: 'big.png',
        ),
        throwsA(
          isA<AppUploadException>().having(
            (e) => e.problem,
            'problem',
            AppUploadProblem.tooLarge,
          ),
        ),
      );
    });

    test('an expired session stays an auth error', () async {
      storage
        ..status = 401
        ..body = const {
          'statusCode': '401',
          'error': 'Unauthorized',
          'message': 'jwt expired',
        };

      await expectLater(
        AppStorageUpload.upload(
          client.storage.from('images'),
          folder: 'user-1/projects',
          bytes: _png,
          fileName: 'a.png',
        ),
        throwsA(isA<StorageException>()),
      );
    });
  });
}
