import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/feedback/app_error_view.dart';
import 'package:watad/core/di/injection.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/router/routes/contractor_payments_routes.dart';
import 'package:watad/core/supabase/app_session.dart';
import 'package:watad/core/utils/app_notification_links.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_project_transfer.dart';
import 'package:watad/features/payments/contractor/domain/entities/contractor_transfer_status.dart';
import 'package:watad/features/payments/contractor/presentation/pages/contractor_project_payments_page.dart';

import '../../../../../helpers/fake_app_session.dart';
import '../../../../../helpers/fake_contractor_payments_repository.dart';
import '../../../../../helpers/fake_splash_repository.dart';
import '../../../../../helpers/pump_component.dart';
import '../../../../../helpers/pump_router.dart';

void main() {
  ContractorProjectTransfer transfer(
    String id,
    String title, {
    ContractorTransferStatus status = ContractorTransferStatus.pending,
    int sar = 4000,
    String? reason,
    DateTime? createdAt,
  }) => ContractorProjectTransfer(
    id: id,
    paymentId: 'p-$id',
    stageNumber: 1,
    amount: Money.fromSar(sar),
    status: status,
    // PDFs: a button, no network image in tests.
    receiptPath: 'p-$id/receipt.pdf',
    receiptUrl: 'https://example.test/$id.pdf',
    createdAt: createdAt ?? DateTime.utc(2026, 12, 9, 13),
    taskTitle: title,
    rejectionReason: reason,
  );

  late FakeContractorPaymentsRepository repository;

  setUp(() {
    registerFakeSplashBloc(FakeSplashRepository());
    repository = FakeContractorPaymentsRepository()
      ..transfers = [
        transfer('t-1', 'حفر الأرض'),
        transfer(
          't-2',
          'انشاء الأساسات',
          status: ContractorTransferStatus.confirmed,
          sar: 8000,
          createdAt: DateTime.utc(2026, 12, 8),
        ),
        transfer(
          't-3',
          'حديد',
          status: ContractorTransferStatus.rejected,
          sar: 50,
          reason: 'لم يصل المبلغ',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      ];
    registerFakeContractorPayments(repository);
  });

  tearDown(() async {
    await getIt.reset();
    AppNotificationLinks.clear();
  });

  Future<GoRouter> open(
    WidgetTester tester, {
    double textScale = 1,
    bool boldText = false,
  }) async {
    final router = await pumpAppRouter(
      tester,
      session: FakeAppSession()..signIn(AppRole.contractor),
      textScale: textScale,
      boldText: boldText,
    );
    router.goNamed(
      ContractorPaymentsRoutes.projectPaymentsName,
      pathParameters: {'projectId': 'project-1'},
    );
    await tester.pumpAndSettle();
    return router;
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  // The list builds what's on screen: scroll to a card first.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await scrollTo(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('opens at its path with the totals and every transfer', (
    tester,
  ) async {
    final router = await open(tester);

    expect(currentPath(router), '/contractor/payments/projects/project-1');
    expect(find.byType(ContractorProjectPaymentsPage), findsOneWidget);
    // The amount in SAR, formatted, never Money.toJson()'s "4000.0".
    expect(
      tester.widget<Text>(key('contractor_transfer_amount_t-1')).data,
      '٤٬٠٠٠ ر.س',
    );
    expect(find.text('حفر الأرض'), findsOneWidget);
    expect(find.text('بانتظار تأكيدك'), findsWidgets);
    await scrollTo(tester, find.text('انشاء الأساسات'));
    // Only the pending one can be decided.
    expect(key('contractor_transfer_confirm_t-1'), findsOneWidget);
    expect(key('contractor_transfer_confirm_t-2'), findsNothing);
    expect(find.text('مستلمة'), findsOneWidget);
    expect(find.text('فتح الإيصال (PDF)'), findsWidgets);
  });

  testWidgets('«تأكيد الاستلام» asks first, then confirms it', (tester) async {
    await open(tester);

    await tapVisible(tester, key('contractor_transfer_confirm_t-1'));
    expect(find.text('تأكيد استلام المبلغ؟'), findsOneWidget);
    // The dialog's own confirm button.
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(AppButton, 'تأكيد الاستلام'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.decisions, ['confirm t-1']);
    expect(find.text('أُكّد استلام الدفعة'), findsOneWidget);
    expect(key('contractor_transfer_confirm_t-1'), findsNothing);
  });

  testWidgets('«رفض التحويل» needs a reason, then rejects it', (tester) async {
    await open(tester);

    await tapVisible(tester, key('contractor_transfer_reject_t-1'));
    expect(find.text('رفض التحويل؟'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      'المبلغ لم يصل',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(AppButton, 'رفض التحويل'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.decisions, ['reject t-1 المبلغ لم يصل']);
    expect(find.text('رُفض التحويل وأُبلغ العميل بالسبب'), findsOneWidget);
    await scrollTo(tester, find.text('سبب الرفض: المبلغ لم يصل'));
    expect(find.text('سبب الرفض: المبلغ لم يصل'), findsOneWidget);
  });

  testWidgets('a decision the server refuses says so', (tester) async {
    repository.decideResult = const Failed(ServerFailure());
    await open(tester);

    await tapVisible(tester, key('contractor_transfer_confirm_t-1'));
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(AppButton, 'تأكيد الاستلام'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.decisions, isEmpty);
    expect(key('contractor_transfer_confirm_t-1'), findsOneWidget);
  });

  testWidgets('no transfers yet says so', (tester) async {
    repository.transfers = [];
    await open(tester);

    expect(find.text('لم يرسل العميل أي تحويل بعد'), findsOneWidget);
  });

  testWidgets('a page that couldn\'t load says why, and loads again', (
    tester,
  ) async {
    repository.transfersResult = const Failed(NetworkFailure());
    await open(tester);
    expect(find.byType(AppErrorView), findsOneWidget);

    repository.transfersResult = null;
    await tester.tap(
      find.descendant(
        of: find.byType(AppErrorView),
        matching: find.byType(AppButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حفر الأرض'), findsOneWidget);
  });

  testWidgets('fits large, bold text', (tester) async {
    await open(tester, textScale: largeTextScale, boldText: true);

    await scrollTo(tester, key('contractor_transfer_reject_t-1'));
    expect(tester.takeException(), isNull);
  });
}
