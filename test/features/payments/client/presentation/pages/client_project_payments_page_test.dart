import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/feedback/app_error_view.dart';
import 'package:watad/core/di/injection.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/router/routes/client_payments_routes.dart';
import 'package:watad/core/supabase/app_session.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/payments/client/domain/entities/client_sent_transfer.dart';
import 'package:watad/features/payments/client/domain/entities/client_transfer_status.dart';
import 'package:watad/features/payments/client/presentation/pages/client_new_payment_page.dart';
import 'package:watad/features/payments/client/presentation/pages/client_project_payments_page.dart';

import '../../../../../helpers/fake_app_session.dart';
import '../../../../../helpers/fake_client_payments_repository.dart';
import '../../../../../helpers/fake_splash_repository.dart';
import '../../../../../helpers/pump_component.dart';
import '../../../../../helpers/pump_router.dart';

void main() {
  ClientSentTransfer sent(
    String id,
    String title,
    ClientTransferStatus status, {
    String? paymentId,
    int sar = 4000,
    String? reason,
  }) => ClientSentTransfer(
    id: id,
    paymentId: paymentId ?? 'p-$id',
    stageNumber: 2,
    amount: Money.fromSar(sar),
    status: status,
    receiptPath: 'p-$id/receipt.pdf',
    receiptUrl: 'https://example.test/$id.pdf',
    createdAt: DateTime.utc(2026, 12, 9, 13),
    taskTitle: title,
    rejectionReason: reason,
  );

  late FakeClientPaymentsRepository repository;

  setUp(() {
    registerFakeSplashBloc(FakeSplashRepository());
    repository = FakeClientPaymentsRepository()
      ..transfersResult = Success([
        sent('t-1', 'حفر الأرض', ClientTransferStatus.pending),
        sent(
          't-2',
          'انشاء الأساسات',
          ClientTransferStatus.confirmed,
          sar: 8000,
        ),
        sent(
          't-3',
          'حديد',
          ClientTransferStatus.rejected,
          sar: 50,
          reason: 'لم يصل المبلغ',
        ),
      ]);
    registerFakeClientPayments(repository);
  });

  tearDown(getIt.reset);

  Future<GoRouter> open(
    WidgetTester tester, {
    double textScale = 1,
    bool boldText = false,
  }) async {
    final router = await pumpAppRouter(
      tester,
      session: FakeAppSession()..signIn(AppRole.client),
      textScale: textScale,
      boldText: boldText,
    );
    router.goNamed(
      ClientPaymentsRoutes.projectPaymentsName,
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

  testWidgets('opens at its path with every transfer and its status', (
    tester,
  ) async {
    final router = await open(tester);

    expect(currentPath(router), '/client/payments/project-1/history');
    expect(find.byType(ClientProjectPaymentsPage), findsOneWidget);
    expect(
      tester.widget<Text>(key('client_transfer_amount_t-1')).data,
      '٤٬٠٠٠ ر.س',
    );
    expect(find.text('حفر الأرض'), findsOneWidget);
    expect(find.text('استلمها المقاول'), findsWidgets);
    await scrollTo(tester, key('client_transfer_rejected_t-3'));
    expect(find.text('رفض المقاول هذا التحويل'), findsOneWidget);
    expect(find.text('لم يصل المبلغ'), findsOneWidget);
  });

  testWidgets('«الدفع من جديد» opens the payment for a rejected transfer', (
    tester,
  ) async {
    await open(tester);

    final payAgain = key('client_transfer_pay_again_t-3');
    await scrollTo(tester, payAgain);
    await tester.tap(payAgain);
    await tester.pumpAndSettle();

    expect(find.byType(ClientNewPaymentPage), findsOneWidget);
  });

  testWidgets('a rejected transfer already sent again has no «الدفع من جديد»', (
    tester,
  ) async {
    repository.transfersResult = Success([
      sent('new', 'حديد', ClientTransferStatus.pending, paymentId: 'p-x'),
      sent('old', 'حديد', ClientTransferStatus.rejected, paymentId: 'p-x'),
    ]);
    await open(tester);

    await scrollTo(tester, key('client_transfer_rejected_old'));
    expect(key('client_transfer_pay_again_old'), findsNothing);
  });

  testWidgets('no transfers yet says so', (tester) async {
    repository.transfersResult = const Success([]);
    await open(tester);

    expect(find.text('لم ترسل أي تحويل في هذا المشروع بعد'), findsOneWidget);
  });

  testWidgets('a page that couldn\'t load says why, and loads again', (
    tester,
  ) async {
    repository.transfersResult = const Failed(NetworkFailure());
    await open(tester);
    expect(find.byType(AppErrorView), findsOneWidget);

    repository.transfersResult = Success([
      sent('t-1', 'حفر الأرض', ClientTransferStatus.pending),
    ]);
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

    await scrollTo(tester, key('client_transfer_pay_again_t-3'));
    expect(tester.takeException(), isNull);
  });
}
