import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watad/core/enums/project_status.dart';
import 'package:watad/core/enums/task_status.dart';
import 'package:watad/core/enums/task_update_decision.dart';
import 'package:watad/core/supabase/app_storage_upload.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/projects/client/datasource/models/client_project_model.dart';
import 'package:watad/features/projects/client/datasource/models/client_project_offer_model.dart';
import 'package:watad/features/projects/client/datasource/models/client_project_task_model.dart';
import 'package:watad/features/projects/client/datasource/models/client_saved_address_model.dart';
import 'package:watad/features/projects/client/datasource/models/client_task_update_model.dart';
import 'package:watad/features/projects/client/domain/entities/client_new_project.dart';

abstract interface class ClientProjectsRemoteDataSource {
  Future<void> createProject(ClientNewProject project);
  Future<List<ClientSavedAddressModel>> getSavedAddresses();
  Future<ClientSavedAddressModel> createAddress({
    required String name,
    required String city,
    required String district,
    required String street,
    required String buildingNumber,
    required String postalCode,
  });
  Future<String> uploadProjectPhoto({required String filePath});
  Future<String> uploadDeedDocument({required String filePath});

  /// The client's projects (`v_my_projects`, `my_role = 'owner'`), newest
  /// first.
  Future<List<ClientProjectModel>> getMyProjects();

  Future<ClientProjectModel> getProject(String projectId);

  /// The offers on a project (`v_project_offers`), cheapest first.
  Future<List<ClientProjectOfferModel>> getOffers(String projectId);

  Future<void> acceptOffer(String offerId, Money expectedAmount);

  /// Uploads [filePath] to `project-deeds` and points the project at it; the
  /// deed goes back to review (trigger on `deed_storage_path`).
  Future<void> replaceDeed(String projectId, String filePath);

  /// The tasks of a project (`v_project_tasks`, `my_role = 'owner'`), by
  /// start date (tasks without one last), then by when they were added.
  Future<List<ClientProjectTaskModel>> getProjectTasks(String projectId);

  /// One task (`v_project_tasks`, `my_role = 'owner'`).
  Future<ClientProjectTaskModel> getProjectTask(String taskId);

  /// `set_task_status`: the client's answer to a proposed task.
  Future<void> setTaskStatus(String taskId, TaskStatus status);

  /// One update (`v_project_task_updates`, `my_role = 'owner'`), with the
  /// project's status and contractor (`v_my_projects`) and signed links to
  /// its evidence photos (`task-evidence`).
  Future<ClientTaskUpdateModel> getTaskUpdate(String updateId);

  /// `decide_task_update`: accepts or rejects a pending update.
  Future<void> decideTaskUpdate(
    String updateId,
    TaskUpdateDecision decision, {
    String? rejectionReason,
    String? rejectionDetails,
  });
}

class ClientProjectsRemoteDataSourceImpl
    implements ClientProjectsRemoteDataSource {
  const ClientProjectsRemoteDataSourceImpl(this._client);

  final SupabaseClient _client;

  /// The signed-in user's id: the first folder of every upload path
  /// (ARCHITECTURE.md §8).
  String _userId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw const AuthException('Not signed in', statusCode: '401');
    }
    return userId;
  }

  static Future<Uint8List> _readFile(String filePath, String what) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw FileSystemException('$what not found on device', filePath);
    }
    return file.readAsBytes();
  }

  @override
  Future<void> createProject(ClientNewProject project) async {
    final photoPaths = <String>[
      for (final photoPath in project.photos)
        await uploadProjectPhoto(filePath: photoPath),
    ];

    // Only the INSERT columns allowed on `projects` (ARCHITECTURE.md §3a).
    await _client.from('projects').insert({
      'title': project.title,
      'description': project.description,
      'budget': project.budget?.toJson(),
      'city': project.city,
      'district': project.district,
      'address_id': project.addressId,
      'status': (project.publish ? ProjectStatus.open : ProjectStatus.draft)
          .toJson(),
      'photo_paths': photoPaths,
      'deed_storage_path': ?project.deedStoragePath,
    });
  }

  @override
  Future<String> uploadProjectPhoto({required String filePath}) async {
    final bytes = await _readFile(filePath, 'Project photo');
    // <user id>/projects/<new name>: never the picked file's own name.
    return AppStorageUpload.upload(
      _client.storage.from('images'),
      folder: '${_userId()}/projects',
      bytes: bytes,
      fileName: filePath,
      types: AppUploadType.images,
    );
  }

  @override
  Future<String> uploadDeedDocument({required String filePath}) async {
    final bytes = await _readFile(filePath, 'Project ownership deed file');
    // <owner id>/<new name>: the picked name (often Arabic, wrapped in
    // direction marks on iOS) is for display only.
    return AppStorageUpload.upload(
      _client.storage.from('project-deeds'),
      folder: _userId(),
      bytes: bytes,
      fileName: filePath,
      types: AppUploadType.documents,
    );
  }

  @override
  Future<List<ClientSavedAddressModel>> getSavedAddresses() async {
    final response = await _client
        .from('v_my_addresses')
        .select()
        .order('created_at', ascending: false);
    return (response as List<dynamic>)
        .map(
          (json) =>
              ClientSavedAddressModel.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<ClientSavedAddressModel> createAddress({
    required String name,
    required String city,
    required String district,
    required String street,
    required String buildingNumber,
    required String postalCode,
  }) async {
    // Only the 6 allowed INSERT columns for `addresses` (ARCHITECTURE.md §3a).
    final response = await _client
        .from('addresses')
        .insert({
          'name': name.trim(),
          'city': city.trim(),
          'district': district.trim(),
          'street': street.trim(),
          'building_number': buildingNumber.trim(),
          'postal_code': postalCode.trim(),
        })
        .select()
        .single();
    return ClientSavedAddressModel.fromJson(response);
  }

  static const String _projectColumns =
      'id, title, status, city, district, budget, pending_offer_count, '
      'created_at, deed_status, deed_rejection_reason, photo_paths, '
      'taker_id, taker_company_name, agreed_amount';

  @override
  Future<List<ClientProjectModel>> getMyProjects() async {
    final rows = await _client
        .from('v_my_projects')
        .select(_projectColumns)
        .eq('my_role', 'owner')
        .order('created_at', ascending: false);
    return _withPhotosAndTasks(rows);
  }

  @override
  Future<ClientProjectModel> getProject(String projectId) async {
    final row = await _client
        .from('v_my_projects')
        .select(_projectColumns)
        .eq('my_role', 'owner')
        .eq('id', projectId)
        .single();
    return (await _withPhotosAndTasks([row])).single;
  }

  /// [rows] with their first photo's public URL (`images` is a public
  /// bucket) and their tasks counted, in one `v_project_tasks` read.
  Future<List<ClientProjectModel>> _withPhotosAndTasks(
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = [for (final row in rows) row['id'] as String];
    final tasks = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('v_project_tasks')
              .select('project_id, status')
              .inFilter('project_id', ids);
    final counted = <String, int>{};
    final approved = <String, int>{};
    for (final task in tasks) {
      final status = task['status'] as String?;
      // A rejected task isn't part of the work.
      if (status == 'rejected') continue;
      final projectId = task['project_id'] as String;
      counted.update(projectId, (n) => n + 1, ifAbsent: () => 1);
      if (status == 'approved') {
        approved.update(projectId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final images = _client.storage.from('images');
    return [
      for (final row in rows)
        ClientProjectModel.fromJson({
          ...row,
          'photo_url': switch (row['photo_paths']) {
            [final String first, ...] when first.isNotEmpty =>
              images.getPublicUrl(first),
            _ => null,
          },
          'task_count': counted[row['id']] ?? 0,
          'approved_task_count': approved[row['id']] ?? 0,
        }),
    ];
  }

  @override
  Future<List<ClientProjectOfferModel>> getOffers(String projectId) async {
    final rows = await _client
        .from('v_project_offers')
        .select(
          'id, project_id, provider_id, amount, status, message, created_at, '
          'provider_company_name, provider_is_verified, provider_rating_avg, '
          'provider_rating_count',
        )
        .eq('project_id', projectId)
        // Cheapest first, as in the design.
        .order('amount', ascending: true);
    return rows.map(ClientProjectOfferModel.fromJson).toList();
  }

  @override
  Future<void> acceptOffer(String offerId, Money expectedAmount) async {
    await _client.rpc<void>(
      'accept_offer',
      params: {
        'p_offer_id': offerId,
        'p_expected_amount': expectedAmount.toJson(),
      },
    );
  }

  @override
  Future<void> replaceDeed(String projectId, String filePath) async {
    final path = await uploadDeedDocument(filePath: filePath);
    // Only the UPDATE column allowed on `projects` (ARCHITECTURE.md §3a).
    await _client
        .from('projects')
        .update({'deed_storage_path': path})
        .eq('id', projectId);
  }

  static const String _taskColumns =
      'id, title, description, amount, status, payment_status, start_date, '
      'finish_date, last_update_id';

  @override
  Future<List<ClientProjectTaskModel>> getProjectTasks(String projectId) async {
    final rows = await _client
        .from('v_project_tasks')
        .select(_taskColumns)
        .eq('project_id', projectId)
        .eq('my_role', 'owner')
        // Postgrest sorts descending unless asked; empty start dates last.
        .order('start_date', ascending: true)
        .order('created_at', ascending: true);
    return rows.map(ClientProjectTaskModel.fromJson).toList();
  }

  @override
  Future<ClientProjectTaskModel> getProjectTask(String taskId) async {
    final row = await _client
        .from('v_project_tasks')
        .select(_taskColumns)
        .eq('id', taskId)
        .eq('my_role', 'owner')
        .single();
    return ClientProjectTaskModel.fromJson(row);
  }

  @override
  Future<void> setTaskStatus(String taskId, TaskStatus status) async {
    await _client.rpc<void>(
      'set_task_status',
      params: {'p_task_id': taskId, 'p_status': status.toJson()},
    );
  }

  static const String _updateColumns =
      'id, project_id, task_title, task_amount, proposed_state, note, '
      'photo_paths, decision, rejection_reason, rejection_details, created_at';

  /// How long a link to an evidence photo works.
  static const int _signedUrlSeconds = 10 * 60;

  @override
  Future<ClientTaskUpdateModel> getTaskUpdate(String updateId) async {
    final row = await _client
        .from('v_project_task_updates')
        .select(_updateColumns)
        .eq('id', updateId)
        .eq('my_role', 'owner')
        .single();
    final project = await _client
        .from('v_my_projects')
        .select('status, taker_company_name, taker_avatar_path')
        .eq('id', row['project_id'] as String)
        .eq('my_role', 'owner')
        .single();
    final evidence = _client.storage.from('task-evidence');
    final paths = [
      for (final path in row['photo_paths'] as List<dynamic>? ?? const [])
        path as String,
    ];
    final links = await Future.wait(
      paths.map((path) => _signedUrl(evidence, path)),
    );
    final avatar = project['taker_avatar_path'] as String?;
    return ClientTaskUpdateModel.fromJson({
      ...row,
      'photo_urls': [for (final link in links) ?link],
      'project_status': project['status'],
      'contractor_name': project['taker_company_name'],
      // Photos of people are in the public `avatars` bucket.
      'contractor_avatar_url': avatar == null || avatar.isEmpty
          ? null
          : _client.storage.from('avatars').getPublicUrl(avatar),
    });
  }

  /// A short-lived link to [path] in a private bucket, or null when the
  /// file isn't there (never uploaded, or removed): the rest still shows.
  Future<String?> _signedUrl(StorageFileApi bucket, String path) async =>
      await bucket.exists(path)
      ? await bucket.createSignedUrl(path, _signedUrlSeconds)
      : null;

  @override
  Future<void> decideTaskUpdate(
    String updateId,
    TaskUpdateDecision decision, {
    String? rejectionReason,
    String? rejectionDetails,
  }) async {
    await _client.rpc<void>(
      'decide_task_update',
      params: {
        'p_update_id': updateId,
        'p_decision': decision.toJson(),
        'p_rejection_reason': rejectionReason,
        'p_rejection_details': rejectionDetails,
      },
    );
  }
}
