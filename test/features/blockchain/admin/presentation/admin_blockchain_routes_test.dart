import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/feedback/app_confirm_dialog.dart';
import 'package:watad/core/components/feedback/app_status_card.dart';
import 'package:watad/core/di/injection.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/router/routes/admin_blockchain_routes.dart';
import 'package:watad/core/supabase/app_session.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_health_problem.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_node.dart';
import 'package:watad/features/blockchain/admin/domain/entities/admin_blockchain_uptime.dart';
import 'package:watad/features/blockchain/admin/presentation/pages/admin_blockchain_page.dart';
import 'package:watad/features/blockchain/admin/presentation/pages/admin_blockchain_project_page.dart';
import 'package:watad/features/blockchain/admin/presentation/widgets/admin_blockchain_project_card.dart';
import 'package:watad/features/evidence/shared/presentation/pages/evidence_export_page.dart';

import '../../../../helpers/fake_admin_blockchain_repository.dart';
import '../../../../helpers/fake_app_session.dart';
import '../../../../helpers/fake_evidence_repository.dart';
import '../../../../helpers/fake_splash_repository.dart';
import '../../../../helpers/pump_component.dart';
import '../../../../helpers/pump_router.dart';

void main() {
  late FakeAdminBlockchainRepository repository;

  setUp(() {
    // The router opens at the splash page first. Its fake never answers.
    registerFakeSplashBloc(FakeSplashRepository());
    repository = FakeAdminBlockchainRepository();
    registerFakeAdminBlockchain(repository);
  });

  tearDown(getIt.reset);

  Future<GoRouter> openMonitor(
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
    router.goNamed(AdminBlockchainRoutes.blockchainName);
    await tester.pumpAndSettle();
    return router;
  }

  Future<GoRouter> openProject(
    WidgetTester tester, {
    String projectId = 'p-failed',
    double textScale = 1,
    bool boldText = false,
  }) async {
    final router = await pumpAppRouter(
      tester,
      session: FakeAppSession()..signIn(AppRole.admin),
      textScale: textScale,
      boldText: boldText,
    );
    router.goNamed(
      AdminBlockchainRoutes.blockchainProjectName,
      pathParameters: {'projectId': projectId},
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('admin-blockchain opens the monitor at its path', (tester) async {
    final router = await openMonitor(tester);

    expect(currentPath(router), AdminBlockchainRoutes.blockchainPath);
    expect(find.byType(AdminBlockchainPage), findsOneWidget);
    // A project needs attention: the overall card is red.
    expect(
      find.descendant(
        of: find.byKey(const Key('admin_blockchain_overall')),
        matching: find.text('يحتاج مراجعة'),
      ),
      findsOneWidget,
    );
    expect(find.text('سليمة'), findsOneWidget);
    expect(find.text('فحص الآن'), findsOneWidget);
    expect(repository.healthChecks, 1);
  });

  testWidgets('the uptime of the last 24 hours shows next to the ledger', (
    tester,
  ) async {
    await openMonitor(tester);
    final uptime = find.byKey(const Key('admin_blockchain_uptime'));
    await tester.ensureVisible(uptime);
    await tester.pumpAndSettle();

    expect(find.text('توفّر الشبكة، آخر ٢٤ ساعة'), findsOneWidget);
    Finder inUptime(String text) =>
        find.descendant(of: uptime, matching: find.text(text));
    expect(inUptime('٩٩٫٨٦٪'), findsOneWidget);
    expect(inUptime('٧١٧ من ٧١٨'), findsOneWidget);
    expect(inUptime('تعمل'), findsOneWidget);
    expect(inUptime('يعمل كل دقيقتين'), findsOneWidget);
  });

  testWidgets('a stopped monitor says the network state is unknown', (
    tester,
  ) async {
    repository.uptimeResult = Success(
      AdminBlockchainUptime(
        checks: 0,
        healthy: 0,
        lastCheckAt: DateTime.utc(2026, 11, 18, 18),
        lastCheckOk: true,
        isMonitorRunning: false,
      ),
    );
    await openMonitor(tester);
    await tester.ensureVisible(
      find.byKey(const Key('admin_blockchain_uptime')),
    );
    await tester.pumpAndSettle();

    expect(find.text('لا فحوص في آخر ٢٤ ساعة'), findsOneWidget);
    expect(find.text('غير معروف (لا فحص حديث)'), findsOneWidget);
    expect(find.text('متوقف'), findsOneWidget);
  });

  testWidgets('an uptime that cannot load says so, the rest stays', (
    tester,
  ) async {
    repository.uptimeResult = const Failed(NetworkFailure());
    await openMonitor(tester);
    await tester.ensureVisible(
      find.byKey(const Key('admin_blockchain_uptime')),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعذّر التحميل'), findsOneWidget);
    expect(find.text('سليمة'), findsOneWidget);
  });

  testWidgets('the projects show those that need attention first', (
    tester,
  ) async {
    await openMonitor(tester);
    await tester.ensureVisible(find.byType(AdminBlockchainProjectCard).first);
    await tester.pumpAndSettle();

    final titles = tester
        .widgetList<AdminBlockchainProjectCard>(
          find.byType(AdminBlockchainProjectCard),
        )
        .map((card) => card.project.title);
    expect(titles, ['بناء ملحق', 'فيلا سكنية']);
    // The client without a name, and the start of the last error.
    expect(find.text('العميل: بلا اسم'), findsOneWidget);
    expect(
      find.textContaining('project created was refused (400)'),
      findsOneWidget,
    );
  });

  testWidgets('a chip shows the projects of its state', (tester) async {
    await openMonitor(tester);
    await tester.ensureVisible(find.text('متزامنة ١'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('متزامنة ١'));
    await tester.pumpAndSettle();

    expect(find.byType(AdminBlockchainProjectCard), findsOneWidget);
    expect(find.text('فيلا سكنية'), findsOneWidget);
  });

  testWidgets('a ledger that does not answer says why', (tester) async {
    repository.healthResult = Success(
      AdminBlockchainHealth(
        isHealthy: false,
        checkedAt: DateTime.utc(2026, 10, 27, 8, 30),
        problem: AdminBlockchainHealthProblem.unreachable,
        error: 'the blockchain server is not reachable',
      ),
    );
    await openMonitor(tester);

    expect(find.text('فشل'), findsOneWidget);
    expect(find.text('تعذّر الوصول إلى خادم البلوك تشين'), findsOneWidget);
    expect(find.text('the blockchain server is not reachable'), findsOneWidget);
    expect(find.textContaining('الشبكة غير متصلة'), findsOneWidget);
  });

  testWidgets('a healthy ledger shows its nodes and channel', (tester) async {
    repository.healthResult = Success(
      AdminBlockchainHealth(
        isHealthy: true,
        checkedAt: DateTime.utc(2026, 10, 27, 8, 30),
        httpStatus: 200,
        networkStatus: 'healthy',
        nodes: const [
          AdminBlockchainNode(name: 'orderer', status: 'up'),
          AdminBlockchainNode(name: 'peer0.platform', status: 'up'),
        ],
        isInSync: true,
        blockHeight: 42,
      ),
    );
    await openMonitor(tester);

    expect(find.text('سليمة'), findsOneWidget);
    expect(find.text('orderer'), findsOneWidget);
    expect(find.text('peer0.platform'), findsOneWidget);
    expect(find.text('العُقد متزامنة'), findsOneWidget);
    expect(find.text('ارتفاع الكتل'), findsOneWidget);
  });

  for (final (failure, message) in [
    (const AuthFailure(), 'انتهت جلستك. سجّل الدخول من جديد ثم افحص مرة أخرى.'),
    (const PermissionFailure(), 'هذا الفحص للمشرفين فقط.'),
    (const ServerFailure(), 'خدمة الفحص لا تستجيب الآن. حاول بعد قليل.'),
  ]) {
    testWidgets('a check that cannot run says why: ${failure.runtimeType}', (
      tester,
    ) async {
      repository.healthResult = Failed(failure);
      await openMonitor(tester);

      expect(find.text('تعذّر الفحص'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.text('حدث خطأ ما. حاول مرة أخرى.'), findsNothing);
    });
  }

  testWidgets('«فحص الآن» checks the ledger again', (tester) async {
    await openMonitor(tester);

    await tester.tap(find.text('فحص الآن'));
    await tester.pumpAndSettle();

    expect(repository.healthChecks, 2);
  });

  testWidgets('a monitor that cannot load offers to try again', (tester) async {
    repository.overviewResult = const Failed(NetworkFailure());
    await openMonitor(tester);

    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('a tap on a project opens its sync page', (tester) async {
    await openMonitor(tester);
    await tester.ensureVisible(find.text('بناء ملحق'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('بناء ملحق'));
    await tester.pumpAndSettle();

    expect(find.byType(AdminBlockchainProjectPage), findsOneWidget);
  });

  testWidgets('the project page exports its record, for the demo', (
    tester,
  ) async {
    final evidence = FakeEvidenceRepository();
    registerFakeEvidence(evidence);
    await openProject(tester);

    await tester.tap(find.byKey(const Key('admin_blockchain_project_export')));
    await tester.pumpAndSettle();

    expect(evidence.exports, ['p-failed']);
    expect(find.byType(EvidenceExportPage), findsOneWidget);
  });

  testWidgets('admin-blockchain-project opens the project at its path', (
    tester,
  ) async {
    final router = await openProject(tester);

    expect(currentPath(router), '/admin/blockchain/p-failed');
    expect(find.byType(AdminBlockchainProjectPage), findsOneWidget);
    expect(find.byType(AppStatusCard), findsOneWidget);
    // Why a person has to look, and the full last message.
    expect(
      find.textContaining('البلوك تشين يحفظ الدفعات إلى الأبد'),
      findsOneWidget,
    );
    expect(
      find.text(
        'project created was refused (400): project: "owner" is required '
        'and must be a non-empty string',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the resync asks first, then is sent and reloads', (
    tester,
  ) async {
    await openProject(tester);
    // The button is under the details, past what the list builds at first.
    await tester.dragUntilVisible(
      find.text('إعادة المزامنة الآن'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إعادة المزامنة الآن'));
    await tester.pumpAndSettle();
    expect(find.byType(AppConfirmDialog), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(repository.resynced, isEmpty);

    await tester.tap(find.text('إعادة المزامنة الآن'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppConfirmDialog),
        matching: find.text('إعادة المزامنة الآن'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.resynced, ['p-failed']);
    expect(find.text('أُرسلت إعادة المزامنة'), findsOneWidget);

    // The page reads the project again once the sync had time to run.
    await tester.pump(AdminBlockchainProjectPage.refreshAfterResync);
    await tester.pumpAndSettle();
  });

  testWidgets('a project that is not contracted says so', (tester) async {
    await openProject(tester, projectId: 'p-unknown');

    expect(find.text('هذا المشروع غير متعاقد عليه'), findsOneWidget);
  });

  testWidgets('the monitor fits large bold text', (tester) async {
    await openMonitor(tester, textScale: largeTextScale, boldText: true);

    expect(find.byType(AdminBlockchainPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the project page fits large bold text', (tester) async {
    await openProject(tester, textScale: largeTextScale, boldText: true);

    expect(find.byType(AdminBlockchainProjectPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
