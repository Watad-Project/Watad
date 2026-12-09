import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/di/injection.dart';
import 'package:watad/core/router/routes/admin_profile_routes.dart';
import 'package:watad/features/profile/admin/presentation/pages/admin_profile_page.dart';
import 'package:watad/features/profile/shared/presentation/bloc/profile_overview_bloc.dart';

final List<RouteBase> adminProfileRoutes = [
  GoRoute(
    name: AdminProfileRoutes.profileName,
    path: AdminProfileRoutes.profilePath,
    builder: (context, state) => BlocProvider(
      create: (_) =>
          getIt<ProfileOverviewBloc>()..add(const ProfileOverviewFetched()),
      child: const AdminProfilePage(),
    ),
  ),
];
