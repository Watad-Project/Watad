import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/feedback/app_error_view.dart';
import 'package:watad/core/di/injection.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/router/routes/admin_profile_routes.dart';
import 'package:watad/core/supabase/app_session.dart';
import 'package:watad/features/profile/admin/presentation/pages/admin_profile_page.dart';
import 'package:watad/features/profile/shared/domain/entities/my_profile.dart';
import 'package:watad/features/profile/shared/domain/entities/profile_rating.dart';
import 'package:watad/features/settings/shared/presentation/pages/settings_page.dart';

import '../../../../helpers/fake_app_session.dart';
import '../../../../helpers/fake_profile_repository.dart';
import '../../../../helpers/fake_settings_repository.dart';
import '../../../../helpers/fake_splash_repository.dart';
import '../../../../helpers/pump_component.dart';
import '../../../../helpers/pump_router.dart';

void main() {
  const admin = MyProfile(
    id: 'b1e2c3d4-5f60-4a7b-8c9d-0e1f2a3b4c5d',
    fullName: 'خالد الزهراني',
    isSuspended: false,
  );

  late FakeProfileRepository repository;

  setUp(() {
    // The router opens at the splash page first. Its fake never answers.
    registerFakeSplashBloc(FakeSplashRepository());
    repository = FakeProfileRepository(profileResult: const Success(admin));
    registerFakeAdminProfile(repository);
  });

  tearDown(getIt.reset);

  Future<GoRouter> openProfile(
    WidgetTester tester, {
    double textScale = 1,
    bool boldText = false,
  }) async {
    final router = await pumpAppRouter(
      tester,
      session: FakeAppSession()..signIn(AppRole.admin),
      textScale: textScale,
      boldText: boldText,
    );
    router.goNamed(AdminProfileRoutes.profileName);
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('admin-profile opens «حسابي» at its path', (tester) async {
    final router = await openProfile(tester);

    expect(currentPath(router), AdminProfileRoutes.profilePath);
    expect(find.byType(AdminProfilePage), findsOneWidget);
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('خالد الزهراني'), findsOneWidget);
    expect(find.byKey(const Key('profile_menu_edit')), findsOneWidget);
    expect(find.byKey(const Key('profile_menu_settings')), findsOneWidget);
  });

  testWidgets('an admin sees no rating and no marketplace rows', (
    tester,
  ) async {
    repository.ratingResult = const Success(
      ProfileRating(count: 12, average: 4.75),
    );
    await openProfile(tester);

    expect(find.text('لا تقييمات بعد'), findsNothing);
    expect(find.textContaining('(١٢)'), findsNothing);
    for (final key in [
      'profile_menu_public_profile',
      'profile_menu_addresses',
      'profile_menu_orders',
      'profile_menu_listings',
      'profile_menu_sales',
      'profile_menu_help',
    ]) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
  });

  testWidgets('«الإعدادات» opens the settings, where they sign out', (
    tester,
  ) async {
    registerFakeSettings(FakeSettingsRepository());
    await openProfile(tester);

    await tester.tap(find.byKey(const Key('profile_menu_settings')));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
    // The list builds what's on screen: scroll down to signing out.
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_sign_out')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('settings_sign_out')), findsOneWidget);
  });

  testWidgets('a failed load shows the error, and retry loads it', (
    tester,
  ) async {
    repository.profileResult = const Failed(NetworkFailure());
    await openProfile(tester);

    expect(find.byType(AppErrorView), findsOneWidget);

    repository.profileResult = const Success(admin);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(find.text('خالد الزهراني'), findsOneWidget);
  });

  testWidgets('the admin\'s «حسابي» fits large, bold text', (tester) async {
    await openProfile(tester, textScale: largeTextScale, boldText: true);

    expect(find.byKey(const Key('profile_menu_settings')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
