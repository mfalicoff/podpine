import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';
import '../l10n/generated/app_localizations_en.dart';

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      AppLocalizationsEn();
}

/// Strings for code without a [BuildContext] (controllers, models, errors
/// shown later): the device language if supported, else English.
AppLocalizations get appStrings {
  final locale = PlatformDispatcher.instance.locale;
  final supported = AppLocalizations.supportedLocales.any(
    (candidate) => candidate.languageCode == locale.languageCode,
  );
  return supported
      ? lookupAppLocalizations(Locale(locale.languageCode))
      : AppLocalizationsEn();
}

extension ShortLength on AppLocalizations {
  /// "45 min", "1 hr", "1 hr 25 min".
  String lengthShort(int minutes) {
    if (minutes < 60) return minutesShort(minutes);
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? hoursShort(hours) : hoursMinutesShort(hours, rest);
  }
}
