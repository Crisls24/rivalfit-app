import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/features/profile/domain/body_limits.dart';

/// The data that the Terms and the Privacy Notice need, in one place. See
/// docs/textos-legales.md. An empty value shows as a [BLANK] in both texts.
abstract final class LegalDetails {
  /// Personal data: the repository is public, so these come from
  /// legal_details.json, which Git ignores, when the app is built with
  /// --dart-define-from-file=legal_details.json. Never write them here.
  static const owner = String.fromEnvironment('LEGAL_OWNER');
  static const address = String.fromEnvironment('LEGAL_ADDRESS');
  static const phone = String.fromEnvironment('LEGAL_PHONE');
  static const email = String.fromEnvironment('LEGAL_EMAIL');
  static const courts = String.fromEnvironment('LEGAL_COURTS');

  static const minimumAge = '${BodyLimits.minAge}';

  /// As people read it: "1 de febrero de 2027".
  static const date = '1 de enero de 2027';
  static const backupDays = '60';

  /// As people read it: "30 días".
  static const logPeriod = '30 días';

  /// Everyone is asked to accept again when this changes: letters, numbers,
  /// dots and dashes only.
  static const version = '2027-01';

  /// True only once the owner has approved the final text.
  static const approved = true;
}

/// Whether the texts can be shown as final and accepted.
const legalReady =
    LegalDetails.approved &&
    LegalDetails.owner != '' &&
    LegalDetails.address != '' &&
    LegalDetails.phone != '' &&
    LegalDetails.email != '' &&
    LegalDetails.courts != '' &&
    LegalDetails.date != '' &&
    LegalDetails.backupDays != '' &&
    LegalDetails.logPeriod != '' &&
    LegalDetails.version != '';

const _draftAllowed = bool.fromEnvironment('LEGAL_DRAFT');

/// A "division by zero" here means that this release would ship unfinished
/// legal texts. Fill in [LegalDetails], build with legal_details.json, or add
/// --dart-define=LEGAL_DRAFT=true if the build is only for testing.
const legalTextsAreNotReady =
    1 ~/ (kReleaseMode && !legalReady && !_draftAllowed ? 0 : 1);

/// The version people must accept. Null while the texts are a draft: nobody is
/// asked to accept it and no acceptance is saved.
final legalVersionProvider = Provider<String?>(
  (_) => legalReady ? LegalDetails.version : null,
);
