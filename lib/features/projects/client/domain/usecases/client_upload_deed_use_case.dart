import 'package:watad/core/error/result.dart';
import 'package:watad/core/usecase/usecase.dart';
import 'package:watad/features/projects/client/domain/repositories/client_projects_repository.dart';

/// Uploads the ownership deed picked for a new project, before the project
/// is saved: when it fails, nothing is published. Returns the deed's
/// storage path.
class ClientUploadDeedUseCase implements UseCase<String, String> {
  const ClientUploadDeedUseCase(this._repository);

  final ClientProjectsRepository _repository;

  @override
  Future<Result<String>> call(String filePath) =>
      _repository.uploadDeed(filePath);
}
