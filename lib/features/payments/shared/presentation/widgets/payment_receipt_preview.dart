import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watad/core/components/buttons/app_button.dart';
import 'package:watad/core/components/display/app_card.dart';
import 'package:watad/core/components/display/app_image_viewer.dart';
import 'package:watad/core/components/display/app_network_image.dart';
import 'package:watad/core/theme/app_colors.dart';
import 'package:watad/core/theme/app_spacing.dart';
import 'package:watad/core/theme/app_text_styles.dart';

/// A bank transfer's receipt, through a short-lived signed link (GRA-80),
/// for the client who sent it and the contractor who checks it. An image
/// shows here and opens full screen to zoom in; a PDF opens in the phone's
/// viewer. Without a link (the file can't be read) it says so.
class PaymentReceiptPreview extends StatelessWidget {
  const PaymentReceiptPreview({
    required this.url,
    required this.isPdf,
    super.key,
  });

  final String? url;
  final bool isPdf;

  /// The image's height here; full screen shows all of it.
  static const double imageHeight = 200;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final title = context.tr('payments.receipt');
    if (url == null) {
      return Row(
        children: [
          const Icon(
            Icons.report_gmailerrorred_outlined,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              context.tr('payments.receipt_missing'),
              style: AppTextStyles.caption,
            ),
          ),
        ],
      );
    }
    if (isPdf) {
      return AppButton(
        label: context.tr('payments.receipt_open_pdf'),
        icon: Icons.picture_as_pdf_outlined,
        variant: AppButtonVariant.secondary,
        onPressed: () =>
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      );
    }
    return Semantics(
      button: true,
      label: context.tr('payments.receipt_view_full'),
      excludeSemantics: true,
      child: AppCard(
        padding: EdgeInsetsDirectional.zero,
        onTap: () => AppImageViewer.show(context, url: url, title: title),
        child: Stack(
          children: [
            AppNetworkImage(
              url: url,
              height: imageHeight,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            PositionedDirectional(
              end: AppSpacing.xs,
              bottom: AppSpacing.xs,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.ink.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsetsDirectional.all(AppSpacing.xs),
                  child: Icon(
                    Icons.zoom_out_map_rounded,
                    color: AppColors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
