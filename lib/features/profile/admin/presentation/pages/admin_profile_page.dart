import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:watad/core/components/layout/app_top_bar.dart';
import 'package:watad/features/profile/shared/presentation/widgets/profile_overview_body.dart';

/// «حسابي»: the admin's account tab. Who they are, editing their profile,
/// and the settings (language, notifications, signing out). An admin
/// doesn't buy, sell or get rated, so the rating and the marketplace rows
/// are left out.
class AdminProfilePage extends StatelessWidget {
  const AdminProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(title: context.tr('profile.admin.title')),
      body: const ProfileOverviewBody(isAdmin: true),
    );
  }
}
