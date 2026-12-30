// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'serializers.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

Serializers _$serializers =
    (Serializers().toBuilder()
          ..add(AiReport.serializer)
          ..add(AiReportKind.serializer)
          ..add(AiReportReason.serializer)
          ..add(AiReportRequest.serializer)
          ..add(AiReportResponse.serializer)
          ..add(AppFeatures.serializer)
          ..add(AppLandingResponse.serializer)
          ..add(AppLanguageResponse.serializer)
          ..add(AppMaintenance.serializer)
          ..add(AppSupportResponse.serializer)
          ..add(AppVersionResponse.serializer)
          ..add(ApplePurchaseRequest.serializer)
          ..add(AuthResponse.serializer)
          ..add(CalendarDay.serializer)
          ..add(CalendarDayRequest.serializer)
          ..add(CalendarDayResponse.serializer)
          ..add(CalendarResponse.serializer)
          ..add(ClientErrorReport.serializer)
          ..add(ClientErrorReportKindEnum.serializer)
          ..add(ClientErrorReportPlatformEnum.serializer)
          ..add(ClientErrorsRequest.serializer)
          ..add(ColorAnalysisResponse.serializer)
          ..add(ColorAnalysisResponseColorProfile.serializer)
          ..add(ColorAnalysisResponseColorProfileContrastLevel.serializer)
          ..add(ColorAnalysisResponseColorProfileSecondaryConfidence.serializer)
          ..add(ColorProfileResponse.serializer)
          ..add(ColorProfileResponseOneOf.serializer)
          ..add(ColorProfileResponseOneOf1.serializer)
          ..add(ColorProfileResponseOneOf1ColorProfile.serializer)
          ..add(ColorProfileResponseOneOf1StatusEnum.serializer)
          ..add(ColorProfileResponseOneOfStatusEnum.serializer)
          ..add(Consent.serializer)
          ..add(ConsentChangeRequest.serializer)
          ..add(ConsentKind.serializer)
          ..add(ConsentsResponse.serializer)
          ..add(ConversationListResponse.serializer)
          ..add(ConversationListResponseConversationsInner.serializer)
          ..add(ConversationResponse.serializer)
          ..add(ConversationResponseConversation.serializer)
          ..add(CorrectionLogEntry.serializer)
          ..add(EmailCodeResponse.serializer)
          ..add(EmailLinkResponse.serializer)
          ..add(EmailLinkVerifyRequest.serializer)
          ..add(EmailSignInCodeRequest.serializer)
          ..add(EmailVerifyRequest.serializer)
          ..add(EntitlementSource.serializer)
          ..add(ErrorResponse.serializer)
          ..add(ErrorResponseCodeEnum.serializer)
          ..add(ErrorResponseDetailsInner.serializer)
          ..add(GooglePurchaseRequest.serializer)
          ..add(HealthResponse.serializer)
          ..add(HealthResponseDatabaseEnum.serializer)
          ..add(HealthResponseStatusEnum.serializer)
          ..add(ImageObject.serializer)
          ..add(Language.serializer)
          ..add(LegalConsentRequest.serializer)
          ..add(LegalDocument.serializer)
          ..add(LegalDocumentIdEnum.serializer)
          ..add(LegalResponse.serializer)
          ..add(LegalSection.serializer)
          ..add(LoginRequest.serializer)
          ..add(MeResponse.serializer)
          ..add(MeResponseAgeStatusEnum.serializer)
          ..add(MeUser.serializer)
          ..add(MediaQuery.serializer)
          ..add(MethodProof.serializer)
          ..add(MethodProofChannel.serializer)
          ..add(MethodProofCode.serializer)
          ..add(MethodProofCodeRequest.serializer)
          ..add(MethodProofVerifyRequest.serializer)
          ..add(MobileAuthResponse.serializer)
          ..add(MobileLogoutRequest.serializer)
          ..add(MobileRefreshRequest.serializer)
          ..add(OkResponse.serializer)
          ..add(OutfitDetail.serializer)
          ..add(OutfitDetailItem.serializer)
          ..add(OutfitDetailItemItem.serializer)
          ..add(OutfitDetailResponse.serializer)
          ..add(OutfitFeedbackRequest.serializer)
          ..add(OutfitFeedbackRequestFeedbackEnum.serializer)
          ..add(OutfitFeedbackResponse.serializer)
          ..add(OutfitFeedbackResponseFeedback.serializer)
          ..add(OutfitGenerateRequest.serializer)
          ..add(OutfitGenerateRequestOccasionEnum.serializer)
          ..add(OutfitGenerateRequestWeather.serializer)
          ..add(OutfitGenerateResponse.serializer)
          ..add(OutfitGenerateResponseOutfitsInner.serializer)
          ..add(OutfitGenerateResponseOutfitsInnerContrastLevelEnum.serializer)
          ..add(OutfitGenerateResponseOutfitsInnerFactors.serializer)
          ..add(OutfitGenerateResponseOutfitsInnerItemsInner.serializer)
          ..add(OutfitGenerateResponseOutfitsInnerItemsInnerLayeringRoleEnum.serializer)
          ..add(OutfitGenerateResponseWeatherUsed.serializer)
          ..add(OutfitGenerateResponseWeatherUsedAnyOf.serializer)
          ..add(OutfitListQuery.serializer)
          ..add(OutfitListQuerySavedEnum.serializer)
          ..add(OutfitListResponse.serializer)
          ..add(OutfitPatchRequest.serializer)
          ..add(OutfitPatchResponse.serializer)
          ..add(OutfitPick.serializer)
          ..add(OutfitPickResponse.serializer)
          ..add(OutfitPickStateEnum.serializer)
          ..add(OutfitRow.serializer)
          ..add(OutfitSaveRequest.serializer)
          ..add(OutfitSaveRequestItemsInner.serializer)
          ..add(OutfitSaveRequestOccasionEnum.serializer)
          ..add(OutfitSaveResponse.serializer)
          ..add(OutfitSaveResponseOutfit.serializer)
          ..add(OutfitSaveResponseOutfitItemsInner.serializer)
          ..add(OutfitSummary.serializer)
          ..add(OutfitSummaryItem.serializer)
          ..add(PasswordChangeRequest.serializer)
          ..add(PasswordForgotRequest.serializer)
          ..add(PasswordResetCodeRequest.serializer)
          ..add(PasswordResetRequest.serializer)
          ..add(PhoneCodeRequest.serializer)
          ..add(PhoneCodeResponse.serializer)
          ..add(PhoneLinkResponse.serializer)
          ..add(PhoneLinkVerifyRequest.serializer)
          ..add(PhoneVerifyRequest.serializer)
          ..add(PreferencesRow.serializer)
          ..add(PremiumFeature.serializer)
          ..add(ProfilePatchRequest.serializer)
          ..add(ProfilePatchRequestPreferences.serializer)
          ..add(ProfilePatchRequestPreferencesDislikedColorsEnum.serializer)
          ..add(ProfilePatchRequestPreferencesDislikedStylesEnum.serializer)
          ..add(ProfilePatchRequestPreferencesFavoriteColorsEnum.serializer)
          ..add(ProfilePatchRequestPreferencesLanguageEnum.serializer)
          ..add(ProfilePatchRequestPreferencesPreferredStylesEnum.serializer)
          ..add(ProfilePatchRequestProfile.serializer)
          ..add(ProfilePatchRequestProfileGenderEnum.serializer)
          ..add(ProfilePatchRequestProfilePreferredFitEnum.serializer)
          ..add(ProfilePatchResponse.serializer)
          ..add(ProfilePatchResponseUser.serializer)
          ..add(ProfilePreferences.serializer)
          ..add(ProfileResponse.serializer)
          ..add(ProfileRow.serializer)
          ..add(ProfileTelegram.serializer)
          ..add(ProfileTelegramLinkVerifyRequest.serializer)
          ..add(ProfileUser.serializer)
          ..add(PurchaseCheck.serializer)
          ..add(PurchaseCheckAdvice.serializer)
          ..add(PurchaseCheckAdviceMissingEnum.serializer)
          ..add(PurchaseCheckAdviceSlotEnum.serializer)
          ..add(PurchaseCheckBalance.serializer)
          ..add(PurchaseCheckColorFit.serializer)
          ..add(PurchaseCheckColorFitFitEnum.serializer)
          ..add(PurchaseCheckGap.serializer)
          ..add(PurchaseCheckGapKindEnum.serializer)
          ..add(PurchaseCheckGapKindsEnum.serializer)
          ..add(PurchaseCheckGarment.serializer)
          ..add(PurchaseCheckListResponse.serializer)
          ..add(PurchaseCheckOccasion.serializer)
          ..add(PurchaseCheckOccasionOccasionEnum.serializer)
          ..add(PurchaseCheckOutfit.serializer)
          ..add(PurchaseCheckOutfitPiece.serializer)
          ..add(PurchaseCheckOutfitPieceSlotEnum.serializer)
          ..add(PurchaseCheckPatchRequest.serializer)
          ..add(PurchaseCheckPatchRequestCategoryEnum.serializer)
          ..add(PurchaseCheckPatchRequestColorsEnum.serializer)
          ..add(PurchaseCheckPatchRequestPatternEnum.serializer)
          ..add(PurchaseCheckPatchRequestSubcategoryEnum.serializer)
          ..add(PurchaseCheckReasonEnum.serializer)
          ..add(PurchaseCheckResponse.serializer)
          ..add(PurchaseCheckSimilar.serializer)
          ..add(PurchaseCheckSimilarLevelEnum.serializer)
          ..add(PurchaseCheckStateEnum.serializer)
          ..add(PurchaseCheckStyle.serializer)
          ..add(PurchaseCheckSummary.serializer)
          ..add(PurchaseCheckSummaryLevelEnum.serializer)
          ..add(PurchaseCheckSummaryStateEnum.serializer)
          ..add(PurchaseCheckText.serializer)
          ..add(PurchaseCheckTextSource_Enum.serializer)
          ..add(PurchaseCheckTextStateEnum.serializer)
          ..add(PurchaseCheckVerdict.serializer)
          ..add(PurchaseCheckVerdictLevelEnum.serializer)
          ..add(PurchaseCheckVerdictReason.serializer)
          ..add(PurchaseCheckVerdictReasonCodeEnum.serializer)
          ..add(RegisterCodeRequest.serializer)
          ..add(RegisterRequest.serializer)
          ..add(RestorePurchase.serializer)
          ..add(RestorePurchasesRequest.serializer)
          ..add(RestorePurchasesRequestPlatformEnum.serializer)
          ..add(RestorePurchasesResponse.serializer)
          ..add(SessionUser.serializer)
          ..add(StorePlanIds.serializer)
          ..add(StoreProducts.serializer)
          ..add(StylistChatRequest.serializer)
          ..add(StylistChatRequestWeather.serializer)
          ..add(StylistConversationMessage.serializer)
          ..add(StylistConversationMessageReplyStateEnum.serializer)
          ..add(StylistItem.serializer)
          ..add(StylistMessageResponse.serializer)
          ..add(StylistOutfit.serializer)
          ..add(StylistReplyState.serializer)
          ..add(StylistUserMessage.serializer)
          ..add(SubscriptionEntitlement.serializer)
          ..add(SubscriptionEntitlementTierEnum.serializer)
          ..add(SubscriptionEntitlementTrialDaysEnum.serializer)
          ..add(SubscriptionLimits.serializer)
          ..add(SubscriptionPlan.serializer)
          ..add(SubscriptionResponse.serializer)
          ..add(SubscriptionState.serializer)
          ..add(TelegramAttemptRequest.serializer)
          ..add(TelegramCity.serializer)
          ..add(TelegramLinkStart.serializer)
          ..add(TelegramNoticeKinds.serializer)
          ..add(TelegramNotifications.serializer)
          ..add(TelegramSignInStart.serializer)
          ..add(TelegramSignInStartRequest.serializer)
          ..add(TelegramVerifyRequest.serializer)
          ..add(WardrobeItem.serializer)
          ..add(WardrobeItemPatchRequest.serializer)
          ..add(WardrobeItemPatchRequestCategoryEnum.serializer)
          ..add(WardrobeItemPatchRequestColorsEnum.serializer)
          ..add(WardrobeItemPatchRequestFitEnum.serializer)
          ..add(WardrobeItemPatchRequestFormalityEnum.serializer)
          ..add(WardrobeItemPatchRequestGenderEnum.serializer)
          ..add(WardrobeItemPatchRequestMaterialEnum.serializer)
          ..add(WardrobeItemPatchRequestPatternEnum.serializer)
          ..add(WardrobeItemPatchRequestSeasonEnum.serializer)
          ..add(WardrobeItemPatchRequestSleeveLengthEnum.serializer)
          ..add(WardrobeItemPatchRequestStyleEnum.serializer)
          ..add(WardrobeItemPatchRequestSubcategoryEnum.serializer)
          ..add(WardrobeItemResponse.serializer)
          ..add(WardrobeListQuery.serializer)
          ..add(WardrobeListQueryCategoryEnum.serializer)
          ..add(WardrobeListResponse.serializer)
          ..add(WardrobePatchResponse.serializer)
          ..add(WardrobeStats.serializer)
          ..add(WardrobeStatsBalance.serializer)
          ..add(WardrobeStatsBalanceLevelEnum.serializer)
          ..add(WardrobeStatsBalanceParts.serializer)
          ..add(WardrobeStatsCategory.serializer)
          ..add(WardrobeStatsCategoryCategoryEnum.serializer)
          ..add(WardrobeStatsColor.serializer)
          ..add(WardrobeStatsKind.serializer)
          ..add(WardrobeStatsResponse.serializer)
          ..add(WardrobeStatsSeason.serializer)
          ..add(WardrobeStatsSeasonCurrentEnum.serializer)
          ..add(WardrobeStatsTip.serializer)
          ..add(WardrobeStatsTipCodeEnum.serializer)
          ..add(WardrobeUpload.serializer)
          ..add(WardrobeUploadListResponse.serializer)
          ..add(WardrobeUploadReasonEnum.serializer)
          ..add(WardrobeUploadResponse.serializer)
          ..add(WardrobeUploadStateEnum.serializer)
          ..add(WeatherQuery.serializer)
          ..add(WeatherResponse.serializer)
          ..add(WeatherResponseWeather.serializer)
          ..add(WebAuthResponse.serializer)
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(CalendarDay)]),
            () => ListBuilder<CalendarDay>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ClientErrorReport)]),
            () => ListBuilder<ClientErrorReport>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(Consent)]), () => ListBuilder<Consent>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ConversationListResponseConversationsInner)]),
            () => ListBuilder<ConversationListResponseConversationsInner>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(CorrectionLogEntry)]),
            () => ListBuilder<CorrectionLogEntry>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ErrorResponseDetailsInner)]),
            () => ListBuilder<ErrorResponseDetailsInner>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(LegalDocument)]),
            () => ListBuilder<LegalDocument>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(LegalSection)]),
            () => ListBuilder<LegalSection>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitDetailItem)]),
            () => ListBuilder<OutfitDetailItem>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitGenerateResponseOutfitsInner)]),
            () => ListBuilder<OutfitGenerateResponseOutfitsInner>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitGenerateResponseOutfitsInnerItemsInner)]),
            () => ListBuilder<OutfitGenerateResponseOutfitsInnerItemsInner>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitSaveRequestItemsInner)]),
            () => ListBuilder<OutfitSaveRequestItemsInner>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitSaveResponseOutfitItemsInner)]),
            () => ListBuilder<OutfitSaveResponseOutfitItemsInner>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitSummary)]),
            () => ListBuilder<OutfitSummary>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(OutfitSummaryItem)]),
            () => ListBuilder<OutfitSummaryItem>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PremiumFeature)]),
            () => ListBuilder<PremiumFeature>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PremiumFeature)]),
            () => ListBuilder<PremiumFeature>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ProfilePatchRequestPreferencesDislikedColorsEnum)]),
            () => ListBuilder<ProfilePatchRequestPreferencesDislikedColorsEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ProfilePatchRequestPreferencesDislikedStylesEnum)]),
            () => ListBuilder<ProfilePatchRequestPreferencesDislikedStylesEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ProfilePatchRequestPreferencesFavoriteColorsEnum)]),
            () => ListBuilder<ProfilePatchRequestPreferencesFavoriteColorsEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ProfilePatchRequestPreferencesPreferredStylesEnum)]),
            () => ListBuilder<ProfilePatchRequestPreferencesPreferredStylesEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckGapKindsEnum)]),
            () => ListBuilder<PurchaseCheckGapKindsEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckOutfit)]),
            () => ListBuilder<PurchaseCheckOutfit>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckOccasion)]),
            () => ListBuilder<PurchaseCheckOccasion>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckAdviceMissingEnum)]),
            () => ListBuilder<PurchaseCheckAdviceMissingEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckSimilar)]),
            () => ListBuilder<PurchaseCheckSimilar>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckGap)]),
            () => ListBuilder<PurchaseCheckGap>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckOutfitPiece)]),
            () => ListBuilder<PurchaseCheckOutfitPiece>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckPatchRequestColorsEnum)]),
            () => ListBuilder<PurchaseCheckPatchRequestColorsEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckSummary)]),
            () => ListBuilder<PurchaseCheckSummary>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(PurchaseCheckVerdictReason)]),
            () => ListBuilder<PurchaseCheckVerdictReason>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(RestorePurchase)]),
            () => ListBuilder<RestorePurchase>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ImageObject)]),
            () => ListBuilder<ImageObject>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltMap, const [const FullType(String), const FullType(num)]),
            () => MapBuilder<String, num>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(CorrectionLogEntry)]),
            () => ListBuilder<CorrectionLogEntry>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltMap, const [const FullType(String), const FullType(num)]),
            () => MapBuilder<String, num>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(CorrectionLogEntry)]),
            () => ListBuilder<CorrectionLogEntry>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(ImageObject)]),
            () => ListBuilder<ImageObject>(),
          )
          ..addBuilderFactory(const FullType(BuiltList, const [const FullType(String)]), () => ListBuilder<String>())
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(StylistConversationMessage)]),
            () => ListBuilder<StylistConversationMessage>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(StylistItem)]),
            () => ListBuilder<StylistItem>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeItem)]),
            () => ListBuilder<WardrobeItem>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeItemPatchRequestColorsEnum)]),
            () => ListBuilder<WardrobeItemPatchRequestColorsEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeItemPatchRequestSeasonEnum)]),
            () => ListBuilder<WardrobeItemPatchRequestSeasonEnum>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeStatsCategory)]),
            () => ListBuilder<WardrobeStatsCategory>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeStatsColor)]),
            () => ListBuilder<WardrobeStatsColor>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeStatsKind)]),
            () => ListBuilder<WardrobeStatsKind>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeStatsKind)]),
            () => ListBuilder<WardrobeStatsKind>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeStatsTip)]),
            () => ListBuilder<WardrobeStatsTip>(),
          )
          ..addBuilderFactory(
            const FullType(BuiltList, const [const FullType(WardrobeUpload)]),
            () => ListBuilder<WardrobeUpload>(),
          ))
        .build();

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
