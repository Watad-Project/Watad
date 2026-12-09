import 'package:watad/core/enums/task_update_decision.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/supabase/supabase_guard.dart';
import 'package:watad/features/projects/client/datasource/remote/client_projects_remote_data_source.dart';
import 'package:watad/features/projects/client/domain/entities/client_accept_offer_params.dart';
import 'package:watad/features/projects/client/domain/entities/client_new_project.dart';
import 'package:watad/features/projects/client/domain/entities/client_project.dart';
import 'package:watad/features/projects/client/domain/entities/client_project_offer.dart';
import 'package:watad/features/projects/client/domain/entities/client_project_task.dart';
import 'package:watad/features/projects/client/domain/entities/client_replace_deed_params.dart';
import 'package:watad/features/projects/client/domain/entities/client_saved_address.dart';
import 'package:watad/features/projects/client/domain/entities/client_task_status_params.dart';
import 'package:watad/features/projects/client/domain/entities/client_task_update.dart';
import 'package:watad/features/projects/client/domain/entities/client_task_update_rejection.dart';
import 'package:watad/features/projects/client/domain/repositories/client_projects_repository.dart';

class ClientProjectsRepositoryImpl implements ClientProjectsRepository {
  const ClientProjectsRepositoryImpl(this._remote);

  final ClientProjectsRemoteDataSource _remote;

  @override
  Future<Result<String>> uploadDeed(String filePath) =>
      guardSupabaseCall(() => _remote.uploadDeedDocument(filePath: filePath));

  @override
  Future<Result<void>> createProject(ClientNewProject project) =>
      guardSupabaseCall(() => _remote.createProject(project));

  @override
  Future<Result<List<ClientSavedAddress>>> getSavedAddresses() =>
      guardSupabaseCall(_remote.getSavedAddresses);

  @override
  Future<Result<ClientSavedAddress>> createAddress({
    required String name,
    required String city,
    required String district,
    required String street,
    required String buildingNumber,
    required String postalCode,
  }) => guardSupabaseCall(
    () => _remote.createAddress(
      name: name,
      city: city,
      district: district,
      street: street,
      buildingNumber: buildingNumber,
      postalCode: postalCode,
    ),
  );

  @override
  Future<Result<List<ClientProject>>> getMyProjects() =>
      guardSupabaseCall(_remote.getMyProjects);

  @override
  Future<Result<ClientProject>> getProject(String projectId) =>
      guardSupabaseCall(() => _remote.getProject(projectId));

  @override
  Future<Result<List<ClientProjectOffer>>> getOffers(String projectId) =>
      guardSupabaseCall(() => _remote.getOffers(projectId));

  @override
  Future<Result<void>> acceptOffer(ClientAcceptOfferParams params) =>
      guardSupabaseCall(
        () => _remote.acceptOffer(params.offerId, params.expectedAmount),
      );

  @override
  Future<Result<void>> replaceDeed(ClientReplaceDeedParams params) =>
      guardSupabaseCall(
        () => _remote.replaceDeed(params.projectId, params.filePath),
      );

  @override
  Future<Result<List<ClientProjectTask>>> getProjectTasks(String projectId) =>
      guardSupabaseCall(() => _remote.getProjectTasks(projectId));

  @override
  Future<Result<ClientProjectTask>> getProjectTask(String taskId) =>
      guardSupabaseCall(() => _remote.getProjectTask(taskId));

  @override
  Future<Result<void>> setTaskStatus(ClientTaskStatusParams params) =>
      guardSupabaseCall(
        () => _remote.setTaskStatus(params.taskId, params.status),
      );

  @override
  Future<Result<ClientTaskUpdate>> getTaskUpdate(String updateId) =>
      guardSupabaseCall(() => _remote.getTaskUpdate(updateId));

  @override
  Future<Result<void>> acceptTaskUpdate(String updateId) => guardSupabaseCall(
    () => _remote.decideTaskUpdate(updateId, TaskUpdateDecision.accepted),
  );

  @override
  Future<Result<void>> rejectTaskUpdate(ClientTaskUpdateRejection rejection) =>
      guardSupabaseCall(
        () => _remote.decideTaskUpdate(
          rejection.updateId,
          TaskUpdateDecision.rejected,
          rejectionReason: rejection.reason,
          rejectionDetails: rejection.details,
        ),
      );
}
