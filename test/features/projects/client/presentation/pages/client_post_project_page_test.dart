import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/feedback/app_status_card.dart';
import 'package:watad/core/components/inputs/app_text_field.dart';
import 'package:watad/core/components/inputs/app_upload_zone.dart';
import 'package:watad/core/error/failure.dart';
import 'package:watad/core/error/result.dart';
import 'package:watad/core/localization/app_localization.dart';
import 'package:watad/core/utils/money.dart';
import 'package:watad/features/projects/client/domain/entities/client_deed_verification_status.dart';
import 'package:watad/features/projects/client/domain/entities/client_project_type.dart';
import 'package:watad/features/projects/client/domain/entities/client_saved_address.dart';
import 'package:watad/features/projects/client/domain/usecases/client_create_project_use_case.dart';
import 'package:watad/features/projects/client/domain/usecases/client_upload_deed_use_case.dart';
import 'package:watad/features/projects/client/presentation/bloc/client_post_project_bloc.dart';
import 'package:watad/features/projects/client/presentation/pages/client_post_project_page.dart';

import '../../../../../helpers/fake_client_projects_repository.dart';
import '../../../../../helpers/pump_component.dart';

const _testAddress = ClientSavedAddress(
  id: 'addr_1',
  name: 'موقعي',
  city: 'الرياض',
  district: 'حي المروج',
  formattedAddress: 'الرياض · حي المروج',
);

void main() {
  Widget buildPage({
    ClientPostProjectBloc? bloc,
    Future<void> Function(BuildContext context)? onPickDeed,
    Future<void> Function(BuildContext context)? onPickPhoto,
  }) {
    return BlocProvider(
      create: (_) => bloc ?? ClientPostProjectBloc(),
      child: ClientPostProjectPage(
        onPickDeed: onPickDeed,
        onPickPhoto: onPickPhoto,
      ),
    );
  }

  group('ClientPostProjectPage - starts on the details', () {
    testWidgets('the first step is the details, with the type to choose', (
      tester,
    ) async {
      await pumpLocalizedApp(tester, buildPage());

      expect(find.text('الخطوة 1 من 3'), findsOneWidget);
      expect(find.text('تفاصيل المشروع'), findsOneWidget);
      expect(find.text('اختر النوع'), findsOneWidget);
      expect(find.text('التالي'), findsOneWidget);
      final next = tester.widget<AppButton>(
        find.byKey(const Key('client_post_project_next_button')),
      );
      expect(next.onPressed, isNull);
    });

    testWidgets('the type is chosen in the details step', (tester) async {
      final bloc = ClientPostProjectBloc();
      await pumpLocalizedApp(tester, buildPage(bloc: bloc));

      await tester.tap(find.text('اختر النوع'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إصلاحات داخل المنزل').last);
      await tester.pumpAndSettle();

      expect(bloc.state.projectType, ClientProjectType.repairs);
      expect(bloc.state.currentStep, 1);
      expect(find.text('الخطوة 1 من 2'), findsOneWidget);
    });

    testWidgets('renders English strings for the details step', (tester) async {
      await pumpLocalizedApp(
        tester,
        buildPage(),
        locale: AppLocalization.english,
      );

      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Select type'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
    });
  });

  group('ClientPostProjectPage - Details', () {
    testWidgets(
      'Variant A: renders deed-required fields, photo row, and deed next button',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(
            const ClientPostProjectTypeSelected(ClientProjectType.renovation),
          )
          ..add(const ClientPostProjectAddressSelected(_testAddress));

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        expect(find.text('الخطوة 1 من 3'), findsOneWidget);
        expect(find.text('تفاصيل المشروع'), findsOneWidget);
        expect(find.text('ترميم منزل'), findsOneWidget);
        expect(find.text('يتطلب صك'), findsOneWidget);
        expect(find.text('نطاق العمل'), findsOneWidget);
        expect(find.text('الميزانية (ر.س)'), findsOneWidget);
        expect(find.text('موقع المشروع'), findsOneWidget);
        expect(find.text('الرياض · حي المروج'), findsOneWidget);
        expect(find.text('تغيير العنوان'), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);
        expect(
          find.byKey(const Key('client_post_project_add_photo_button')),
          findsOneWidget,
        );

        final nextButton = tester.widget<AppButton>(find.byType(AppButton));
        expect(nextButton.onPressed, isNull);
      },
    );

    testWidgets(
      'the location field opens one sheet: saved addresses and the map (GRA-34)',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(
            const ClientPostProjectTypeSelected(ClientProjectType.renovation),
          )
          ..add(const ClientPostProjectAddressSelected(_testAddress));

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        // Step 2 is taller than the test screen.
        final field = find.byKey(
          const Key('client_post_project_change_location_button'),
        );
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();

        expect(
          find.byKey(ValueKey('addr_radio_${_testAddress.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('client_post_project_sheet_pick_map_button')),
          findsOneWidget,
        );
        // No manual address form any more.
        expect(
          find.byKey(const Key('submit_new_address_button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Variant B: renders repairs fields, info banner, and review next button',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(const ClientPostProjectTypeSelected(ClientProjectType.repairs))
          ..add(const ClientPostProjectAddressSelected(_testAddress));

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        expect(find.text('الخطوة 1 من 2'), findsOneWidget);
        expect(find.text('تفاصيل المشروع'), findsOneWidget);
        expect(find.text('إصلاحات داخل المنزل'), findsOneWidget);
        expect(find.text('لا يلزم صك'), findsOneWidget);
        expect(find.text('لا حاجة لصك الملكية'), findsOneWidget);
        expect(
          find.text('يُنشر المشروع مباشرة بعد المراجعة وتُفتح العروض.'),
          findsOneWidget,
        );
        expect(find.byType(AppStatusCard), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);
      },
    );

    testWidgets(
      'entering valid scope and budget enables next button in step 2',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(const ClientPostProjectTypeSelected(ClientProjectType.repairs))
          ..add(const ClientPostProjectAddressSelected(_testAddress));

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        final textFields = find.byType(AppTextField);
        // Scope field
        await tester.enterText(textFields.at(0), 'Leak repair');
        // Min budget
        await tester.enterText(textFields.at(1), '2000');
        // Max budget
        await tester.enterText(textFields.at(2), '4000');
        await tester.pumpAndSettle();

        expect(bloc.state.canProceedFromDetails, isTrue);
        final nextButton = tester.widget<AppButton>(find.byType(AppButton));
        expect(nextButton.onPressed, isNotNull);
      },
    );

    testWidgets(
      'changing project type in step 2 dynamically updates variant and step count',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(
            const ClientPostProjectTypeSelected(ClientProjectType.renovation),
          );

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        expect(find.text('الخطوة 1 من 3'), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);

        // Open dropdown in Step 2
        await tester.tap(find.text('ترميم منزل'));
        await tester.pumpAndSettle();

        // Switch to repairs
        await tester.tap(find.text('إصلاحات داخل المنزل'));
        await tester.pumpAndSettle();

        expect(find.text('الخطوة 1 من 2'), findsOneWidget);
        expect(find.text('التالي'), findsOneWidget);
        expect(find.text('لا حاجة لصك الملكية'), findsOneWidget);
      },
    );

    testWidgets('renders English strings for step 2', (tester) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse));

      await pumpLocalizedApp(
        tester,
        buildPage(bloc: bloc),
        locale: AppLocalization.english,
      );
      await tester.pumpAndSettle();

      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Project details'), findsOneWidget);
      expect(find.text('Scope of work'), findsOneWidget);
      expect(find.text('Budget (SAR)'), findsOneWidget);
      expect(find.text('Project location'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
    });
  });

  group('ClientPostProjectPage - Deed', () {
    testWidgets('renders Step 3 initial upload state when deed is required', (
      tester,
    ) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectStepAdvanced());

      await pumpLocalizedApp(tester, buildPage(bloc: bloc));
      await tester.pumpAndSettle();

      expect(find.text('الخطوة 2 من 3'), findsOneWidget);
      expect(find.text('صك ملكية العقار أو الأرض'), findsOneWidget);
      expect(
        find.text(
          'مطلوب لمشاريع التأسيس والترميم فقط. بعد اعتماده يصبح المشروع مرئياً للمقاولين وتُفتح العروض.',
        ),
        findsOneWidget,
      );
      expect(find.text('١ · لم يُرفع بعد — تصوير أو رفع الصك'), findsOneWidget);
      expect(find.byType(AppUploadZone), findsOneWidget);
      expect(find.text('التالي'), findsOneWidget);

      final nextButton = tester.widget<AppButton>(find.byType(AppButton));
      expect(nextButton.onPressed, isNull);
    });

    testWidgets('tapping upload zone uploads deed and shows pending notice', (
      tester,
    ) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectAddressSelected(_testAddress))
        ..add(const ClientPostProjectStepAdvanced());

      await pumpLocalizedApp(
        tester,
        buildPage(
          bloc: bloc,
          onPickDeed: (context) async {
            context.read<ClientPostProjectBloc>().add(
              const ClientPostProjectDeedSelected(
                filePath: '/path/to/deed.pdf',
                fileName: 'deed.pdf',
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppUploadZone));
      await tester.pumpAndSettle();

      expect(bloc.state.deedFileName, 'deed.pdf');
      expect(
        find.byKey(const Key('client_post_project_deed_pending_notice')),
        findsOneWidget,
      );
      expect(find.text('تم اختيار الملف: deed.pdf'), findsOneWidget);

      final nextButton = tester.widget<AppButton>(
        find.byKey(const Key('client_post_project_next_button')),
      );
      expect(nextButton.onPressed, isNotNull);
    });

    testWidgets('renders verified deed state and enables next button', (
      tester,
    ) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectStepAdvanced())
        ..add(
          const ClientPostProjectDeedStatusChanged(
            ClientDeedVerificationStatus.verified,
          ),
        );

      await pumpLocalizedApp(tester, buildPage(bloc: bloc));
      await tester.pumpAndSettle();

      expect(find.text('٣ · موثّق'), findsOneWidget);
      expect(
        find.text(
          'المشروع منشور، والعروض مفتوحة. تظهر علامة «ملكية موثّقة» للمقاولين.',
        ),
        findsOneWidget,
      );

      final nextButton = tester.widget<AppButton>(
        find.byKey(const Key('client_post_project_next_button')),
      );
      expect(nextButton.onPressed, isNotNull);
    });

    testWidgets(
      'renders rejected deed card with retry button and disables next',
      (tester) async {
        final bloc = ClientPostProjectBloc()
          ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
          ..add(const ClientPostProjectStepAdvanced())
          ..add(
            const ClientPostProjectDeedStatusChanged(
              ClientDeedVerificationStatus.rejected,
              rejectionReason: 'مرفوض — اسم المالك لا يطابق الهوية',
            ),
          );

        await pumpLocalizedApp(tester, buildPage(bloc: bloc));
        await tester.pumpAndSettle();

        expect(find.text('مرفوض — اسم المالك لا يطابق الهوية'), findsOneWidget);
        expect(find.text('إعادة الرفع'), findsOneWidget);

        // Next button is disabled
        final nextButton = tester.widget<AppButton>(
          find.byWidgetPredicate((w) => w is AppButton && w.label == 'التالي'),
        );
        expect(nextButton.onPressed, isNull);

        // Tap retry button
        await tester.tap(find.text('إعادة الرفع'));
        await tester.pumpAndSettle();

        expect(bloc.state.deedStatus, ClientDeedVerificationStatus.none);
        expect(find.byType(AppUploadZone), findsOneWidget);
        expect(
          find.text('١ · لم يُرفع بعد — تصوير أو رفع الصك'),
          findsOneWidget,
        );
      },
    );

    testWidgets('renders English strings for step 3', (tester) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectStepAdvanced());

      await pumpLocalizedApp(
        tester,
        buildPage(bloc: bloc),
        locale: AppLocalization.english,
      );
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Property or Land Ownership Deed'), findsOneWidget);
      expect(
        find.text('1 · Not uploaded yet — Photograph or upload deed'),
        findsOneWidget,
      );
      expect(find.text('Next'), findsOneWidget);
    });
  });

  group('ClientPostProjectPage - Review & Publish', () {
    testWidgets('renders review step for repairs (Step 2 of 2) and publishes', (
      tester,
    ) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.repairs))
        ..add(const ClientPostProjectScopeChanged('Repair kitchen sink'))
        ..add(ClientPostProjectMinBudgetChanged(Money.fromSar(500)))
        ..add(ClientPostProjectMaxBudgetChanged(Money.fromSar(1500)))
        ..add(const ClientPostProjectLocationChanged('الرياض · حي النرجس'))
        ..add(const ClientPostProjectStepAdvanced()); // step 3 (review)

      await pumpLocalizedApp(tester, buildPage(bloc: bloc));
      await tester.pumpAndSettle();

      expect(find.text('الخطوة 2 من 2'), findsOneWidget);
      expect(find.text('مراجعة تفاصيل المشروع'), findsOneWidget);
      expect(
        find.text(
          'راجع بيانات المشروع قبل النشر. بعد النشر ستصلك عروض الأسعار من المقاولين المعتمدين.',
        ),
        findsOneWidget,
      );
      expect(find.text('إصلاحات داخل المنزل'), findsOneWidget);
      expect(find.text('Repair kitchen sink'), findsOneWidget);
      expect(find.text('500 — 1500 ر.س'), findsOneWidget);
      expect(find.text('الرياض · حي النرجس'), findsOneWidget);
      expect(find.text('لا يلزم صك'), findsOneWidget);
      expect(find.text('نشر المشروع'), findsOneWidget);

      final publishButton = tester.widget<AppButton>(find.byType(AppButton));
      expect(publishButton.onPressed, isNotNull);

      // Tap publish
      await tester.tap(find.text('نشر المشروع'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('تم نشر المشروع بنجاح'), findsOneWidget);
    });

    testWidgets('renders review step for deed project (Step 3 of 3)', (
      tester,
    ) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectScopeChanged('Build modern villa'))
        ..add(ClientPostProjectMinBudgetChanged(Money.fromSar(300000)))
        ..add(ClientPostProjectMaxBudgetChanged(Money.fromSar(600000)))
        ..add(const ClientPostProjectLocationChanged('الرياض · حي المروج'))
        ..add(
          const ClientPostProjectDeedSelected(
            filePath: 'deed.pdf',
            fileName: 'deed.pdf',
          ),
        )
        ..add(
          const ClientPostProjectDeedStatusChanged(
            ClientDeedVerificationStatus.underReview,
          ),
        )
        ..add(const ClientPostProjectStepAdvanced()) // step 3
        ..add(const ClientPostProjectStepAdvanced()); // step 4 (review)

      await pumpLocalizedApp(tester, buildPage(bloc: bloc));
      await tester.pumpAndSettle();

      expect(find.text('الخطوة 3 من 3'), findsOneWidget);
      expect(find.text('تأسيس منزل'), findsOneWidget);
      expect(find.text('300000 — 600000 ر.س'), findsOneWidget);
      // Picked, not uploaded: not under review yet.
      expect(find.text('قيد مراجعة الصك'), findsNothing);
      expect(find.text('deed.pdf · يُرسل للمراجعة بعد رفعه'), findsOneWidget);
      expect(find.text('نشر المشروع'), findsOneWidget);
    });

    testWidgets('a deed that fails to upload is not shown as under review', (
      tester,
    ) async {
      final repo = FakeClientProjectsRepository()
        ..uploadDeedResult = const Failed(UploadFailure());
      final bloc =
          ClientPostProjectBloc(
              createProjectUseCase: ClientCreateProjectUseCase(repo),
              uploadDeedUseCase: ClientUploadDeedUseCase(repo),
            )
            ..add(
              const ClientPostProjectTypeSelected(ClientProjectType.newHouse),
            )
            ..add(const ClientPostProjectScopeChanged('Build modern villa'))
            ..add(const ClientPostProjectLocationChanged('الرياض · حي المروج'))
            ..add(
              const ClientPostProjectDeedSelected(
                filePath: '/tmp/\u200E\u2068صك تجريبي\u2069.pdf',
                fileName: '\u200E\u2068صك تجريبي\u2069.pdf',
              ),
            )
            ..add(const ClientPostProjectStepAdvanced())
            ..add(const ClientPostProjectStepAdvanced()); // review

      await pumpLocalizedApp(tester, buildPage(bloc: bloc));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نشر المشروع'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('تعذّر رفع الملف. جرّب ملفًا آخر.'), findsOneWidget);
      expect(find.text('حدث خطأ من جهتنا. حاول لاحقًا.'), findsNothing);
      expect(find.text('قيد مراجعة الصك'), findsNothing);
      expect(
        find.byKey(const Key('client_post_project_deed_upload_failed')),
        findsOneWidget,
      );
      expect(find.text('اختيار ملف آخر'), findsOneWidget);
      expect(find.text('تم نشر المشروع بنجاح'), findsNothing);
    });

    testWidgets('renders English strings for review step', (tester) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.repairs))
        ..add(const ClientPostProjectScopeChanged('Plumbing'))
        ..add(ClientPostProjectMinBudgetChanged(Money.fromSar(200)))
        ..add(ClientPostProjectMaxBudgetChanged(Money.fromSar(400)))
        ..add(const ClientPostProjectLocationChanged('Riyadh'))
        ..add(const ClientPostProjectStepAdvanced());

      await pumpLocalizedApp(
        tester,
        buildPage(bloc: bloc),
        locale: AppLocalization.english,
      );
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 2'), findsOneWidget);
      expect(find.text('Review Project Details'), findsOneWidget);
      expect(find.text('Publish Project'), findsOneWidget);
    });
  });

  group('ClientPostProjectPage - large, bold text', () {
    Future<void> pumpLarge(WidgetTester tester, ClientPostProjectBloc bloc) =>
        pumpLocalizedApp(
          tester,
          buildPage(bloc: bloc),
          textScale: largeTextScale,
          boldText: true,
        );

    for (final type in ClientProjectType.values) {
      testWidgets('the details step fits (${type.name})', (tester) async {
        await pumpLarge(
          tester,
          ClientPostProjectBloc()
            ..add(ClientPostProjectTypeSelected(type))
            ..add(const ClientPostProjectAddressSelected(_testAddress)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the deed and review steps fit', (tester) async {
      final bloc = ClientPostProjectBloc()
        ..add(const ClientPostProjectTypeSelected(ClientProjectType.newHouse))
        ..add(const ClientPostProjectScopeChanged('بناء فيلا من دورين'))
        ..add(ClientPostProjectMinBudgetChanged(Money.fromSar(450000)))
        ..add(ClientPostProjectMaxBudgetChanged(Money.fromSar(520000)))
        ..add(const ClientPostProjectAddressSelected(_testAddress))
        ..add(const ClientPostProjectStepAdvanced());
      await pumpLarge(tester, bloc);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      bloc
        ..add(
          const ClientPostProjectDeedSelected(
            filePath: '/tmp/deed.pdf',
            fileName: 'deed.pdf',
          ),
        )
        ..add(const ClientPostProjectStepAdvanced());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
