import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';
import '../l10n/generated/app_localizations_en.dart';

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      AppLocalizationsEn();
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
