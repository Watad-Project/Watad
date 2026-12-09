import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:watad/core/localization/app_localization.dart';

/// How the payments screens write when a transfer was sent or decided
/// (GRA-80): the day and time on the phone's clock, e.g. «٩ ديسمبر ٤:٢٣ م»
/// or "Dec 9 4:23 PM".
abstract final class PaymentDates {
  static String dayAndTime(BuildContext context, DateTime at) =>
      DateFormat.MMMd(
        context.isArabic
            ? AppLocalization.arabic.languageCode
            : AppLocalization.english.languageCode,
      ).add_jm().format(at.toLocal());
}
