import 'package:atlas_api/atlas_api.dart'
    show
        ConsentChangeRequest,
        ConsentKind,
        ConsentsResponse,
        Date,
        LegalConsentRequest,
        LegalDocumentIdEnum,
        MeResponseAgeStatusEnum;
import 'package:flutter/foundation.dart';

import '../network/api_client.dart';
import 'ai_consents.dart';
import 'consent_gate.dart' show AccountStanding, AgeStatus;
import 'legal_document_kind.dart';

/// The document a wire id names (an id this app does not know: none).
LegalDocumentKind? _kindOf(LegalDocumentIdEnum id) => switch (id) {
  LegalDocumentIdEnum.privacy => LegalDocumentKind.privacy,
  LegalDocumentIdEnum.terms => LegalDocumentKind.terms,
  _ => null,
};

@immutable
class LegalSectionData {
  const LegalSectionData({required this.heading, required this.paragraphs});

  final String heading;

  /// A paragraph starting with [listItemPrefix] is a list item.
  final List<String> paragraphs;

  static const listItemPrefix = '• ';
}

@immutable
class LegalDocumentData {
  const LegalDocumentData({required this.title, required this.sections});

  final String title;
  final List<LegalSectionData> sections;
}

/// The current privacy policy and terms of use. Registration sends
/// [version] back as the accepted one.
@immutable
class LegalBundle {
  const LegalBundle({required this.version, required this.effectiveDate, required this.draft, required this.documents});

  final String version;

  /// `YYYY-MM-DD`.
  final String effectiveDate;

  /// Not yet reviewed by counsel (the screens say so).
  final bool draft;
  final Map<LegalDocumentKind, LegalDocumentData> documents;
}

/// GET /api/v1/legal (public, no session needed), and the signed-in user's
/// consent to the current texts. Throws `ApiFailure`.
class LegalRepository {
  LegalRepository(this._client);
  final AtlasApiClient _client;

  Future<LegalBundle> get() async {
    final r = await _client.call((api) => api.getLegalApi().getLegalDocuments());
    return LegalBundle(
      version: r.version,
      effectiveDate: r.effectiveDate,
      draft: r.draft,
      documents: {
        for (final d in r.documents)
          ?_kindOf(d.id): LegalDocumentData(
            title: d.title,
            sections: [
              for (final s in d.sections) LegalSectionData(heading: s.heading, paragraphs: s.paragraphs.toList()),
            ],
          ),
      },
    );
  }

  /// Whether the account must pass the consent step, and what its birth date
  /// says (GET /api/v1/auth/me).
  Future<AccountStanding> standing() async {
    final me = await _client.call((api) => api.getAuthApi().getMe());
    return AccountStanding(
      consentRequired: me.consentRequired,
      age: switch (me.ageStatus) {
        MeResponseAgeStatusEnum.missing => AgeStatus.missing,
        MeResponseAgeStatusEnum.underAge => AgeStatus.underAge,
        _ => AgeStatus.ok, // also a server from before the rule
      },
    );
  }

  /// POST /api/v1/legal/consent: the user, 18 or older, accepts [version]
  /// (the current texts). [birthDate] for an account that has none;
  /// [consents] the optional AI consents ticked with it.
  Future<void> accept({required String version, DateTime? birthDate, Set<ConsentPurpose> consents = const {}}) =>
      _client.callVoid(
        (api) => api.getLegalApi().acceptLegalDocuments(
          legalConsentRequest: LegalConsentRequest(
            (b) => b
              ..acceptedLegalVersion = version
              ..ageConfirmed = true
              ..birthDate = birthDate == null ? null : Date(birthDate.year, birthDate.month, birthDate.day)
              ..aiProcessingConsent = consents.contains(ConsentPurpose.aiProcessing)
              ..crossBorderConsent = consents.contains(ConsentPurpose.crossBorder),
          ),
        ),
      );

  /// GET /api/v1/consents.
  Future<AiConsents> consents() async => _consentsOf(await _client.call((api) => api.getLegalApi().listConsents()));

  /// PUT /api/v1/consents/{kind}: gives [purpose] to the texts of
  /// [acceptedLegalVersion], or withdraws it when that is null.
  Future<AiConsents> changeConsent(ConsentPurpose purpose, {required String? acceptedLegalVersion}) async =>
      _consentsOf(
        await _client.call(
          (api) => api.getLegalApi().changeConsent(
            kind: switch (purpose) {
              ConsentPurpose.aiProcessing => ConsentKind.aiProcessing,
              ConsentPurpose.crossBorder => ConsentKind.crossBorder,
            },
            consentChangeRequest: ConsentChangeRequest(
              (b) => b
                ..granted = acceptedLegalVersion != null
                ..acceptedLegalVersion = acceptedLegalVersion,
            ),
          ),
        ),
      );

  /// A kind this app does not know is left out.
  static AiConsents _consentsOf(ConsentsResponse r) => AiConsents({
    for (final c in r.consents)
      ?switch (c.kind) {
        ConsentKind.aiProcessing => ConsentPurpose.aiProcessing,
        ConsentKind.crossBorder => ConsentPurpose.crossBorder,
        _ => null,
      }: ConsentRecord(
        granted: c.granted,
        grantedAt: c.grantedAt,
        withdrawnAt: c.withdrawnAt,
      ),
  });
}
