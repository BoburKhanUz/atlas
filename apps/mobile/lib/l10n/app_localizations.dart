import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_uz.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('ru'), Locale('uz')];

  /// No description provided for @languageScreenTitle.
  ///
  /// In uz, this message translates to:
  /// **'Ilova tilini tanlang'**
  String get languageScreenTitle;

  /// No description provided for @languageScreenSubtitle.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’dan sizga qulay bo‘lgan tilda foydalaning.'**
  String get languageScreenSubtitle;

  /// The language's own name: the same in every language.
  ///
  /// In uz, this message translates to:
  /// **'O‘zbekcha'**
  String get languageNameUz;

  /// The language's own name: the same in every language.
  ///
  /// In uz, this message translates to:
  /// **'English'**
  String get languageNameEn;

  /// The language's own name: the same in every language.
  ///
  /// In uz, this message translates to:
  /// **'Русский'**
  String get languageNameRu;

  /// The line under the language's name on the first screen, in that language (the owner's mockup).
  ///
  /// In uz, this message translates to:
  /// **'Asosiy til'**
  String get languageLineUz;

  /// The line under the language's name on the first screen, in that language (the owner's mockup).
  ///
  /// In uz, this message translates to:
  /// **'English language'**
  String get languageLineEn;

  /// The line under the language's name on the first screen, in that language (the owner's mockup).
  ///
  /// In uz, this message translates to:
  /// **'Русский язык'**
  String get languageLineRu;

  /// No description provided for @languageSettingsTitle.
  ///
  /// In uz, this message translates to:
  /// **'Til'**
  String get languageSettingsTitle;

  /// No description provided for @languagePhoneLanguage.
  ///
  /// In uz, this message translates to:
  /// **'Telefoningiz tili'**
  String get languagePhoneLanguage;

  /// No description provided for @languageChangesAtOnce.
  ///
  /// In uz, this message translates to:
  /// **'Til darhol o‘zgaradi.'**
  String get languageChangesAtOnce;

  /// No description provided for @appTitle.
  ///
  /// In uz, this message translates to:
  /// **'Lookly'**
  String get appTitle;

  /// No description provided for @commonContinue.
  ///
  /// In uz, this message translates to:
  /// **'Davom etish'**
  String get commonContinue;

  /// No description provided for @commonBack.
  ///
  /// In uz, this message translates to:
  /// **'Orqaga'**
  String get commonBack;

  /// No description provided for @wardrobeCategoryAll.
  ///
  /// In uz, this message translates to:
  /// **'Hammasi'**
  String get wardrobeCategoryAll;

  /// No description provided for @wardrobeCategoryOuterwear.
  ///
  /// In uz, this message translates to:
  /// **'Ustki kiyim'**
  String get wardrobeCategoryOuterwear;

  /// No description provided for @wardrobeCategoryShirt.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylaklar'**
  String get wardrobeCategoryShirt;

  /// No description provided for @wardrobeCategoryPants.
  ///
  /// In uz, this message translates to:
  /// **'Shimlar'**
  String get wardrobeCategoryPants;

  /// No description provided for @wardrobeCategoryDress.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylak (ayollar)'**
  String get wardrobeCategoryDress;

  /// No description provided for @wardrobeCategoryShoes.
  ///
  /// In uz, this message translates to:
  /// **'Poyabzal'**
  String get wardrobeCategoryShoes;

  /// No description provided for @wardrobeCategoryBag.
  ///
  /// In uz, this message translates to:
  /// **'Sumkalar'**
  String get wardrobeCategoryBag;

  /// No description provided for @wardrobeCategoryAccessory.
  ///
  /// In uz, this message translates to:
  /// **'Aksessuarlar'**
  String get wardrobeCategoryAccessory;

  /// No description provided for @wardrobeSubcategoryJacket.
  ///
  /// In uz, this message translates to:
  /// **'Kurtka'**
  String get wardrobeSubcategoryJacket;

  /// No description provided for @wardrobeSubcategoryBlazer.
  ///
  /// In uz, this message translates to:
  /// **'Blazer'**
  String get wardrobeSubcategoryBlazer;

  /// No description provided for @wardrobeSubcategoryCoat.
  ///
  /// In uz, this message translates to:
  /// **'Palto'**
  String get wardrobeSubcategoryCoat;

  /// No description provided for @wardrobeSubcategoryWindbreaker.
  ///
  /// In uz, this message translates to:
  /// **'Shamoldan himoya kurtka'**
  String get wardrobeSubcategoryWindbreaker;

  /// No description provided for @wardrobeSubcategoryTshirt.
  ///
  /// In uz, this message translates to:
  /// **'Futbolka'**
  String get wardrobeSubcategoryTshirt;

  /// No description provided for @wardrobeSubcategoryOxfordShirt.
  ///
  /// In uz, this message translates to:
  /// **'Oksford ko‘ylak'**
  String get wardrobeSubcategoryOxfordShirt;

  /// No description provided for @wardrobeSubcategoryPolo.
  ///
  /// In uz, this message translates to:
  /// **'Polo'**
  String get wardrobeSubcategoryPolo;

  /// No description provided for @wardrobeSubcategoryBlouse.
  ///
  /// In uz, this message translates to:
  /// **'Bluzka'**
  String get wardrobeSubcategoryBlouse;

  /// No description provided for @wardrobeSubcategoryKnit.
  ///
  /// In uz, this message translates to:
  /// **'Trikotaj'**
  String get wardrobeSubcategoryKnit;

  /// No description provided for @wardrobeSubcategoryJeans.
  ///
  /// In uz, this message translates to:
  /// **'Jinsi'**
  String get wardrobeSubcategoryJeans;

  /// No description provided for @wardrobeSubcategoryChinos.
  ///
  /// In uz, this message translates to:
  /// **'Chinos'**
  String get wardrobeSubcategoryChinos;

  /// No description provided for @wardrobeSubcategoryTrousers.
  ///
  /// In uz, this message translates to:
  /// **'Klassik shim'**
  String get wardrobeSubcategoryTrousers;

  /// No description provided for @wardrobeSubcategoryShorts.
  ///
  /// In uz, this message translates to:
  /// **'Shorti'**
  String get wardrobeSubcategoryShorts;

  /// No description provided for @wardrobeSubcategoryCasualDress.
  ///
  /// In uz, this message translates to:
  /// **'Kundalik ko‘ylak'**
  String get wardrobeSubcategoryCasualDress;

  /// No description provided for @wardrobeSubcategoryEveningDress.
  ///
  /// In uz, this message translates to:
  /// **'Kechki ko‘ylak'**
  String get wardrobeSubcategoryEveningDress;

  /// No description provided for @wardrobeSubcategoryMidiDress.
  ///
  /// In uz, this message translates to:
  /// **'Midi ko‘ylak'**
  String get wardrobeSubcategoryMidiDress;

  /// No description provided for @wardrobeSubcategorySneakers.
  ///
  /// In uz, this message translates to:
  /// **'Krossovka'**
  String get wardrobeSubcategorySneakers;

  /// No description provided for @wardrobeSubcategoryLoafers.
  ///
  /// In uz, this message translates to:
  /// **'Lofer'**
  String get wardrobeSubcategoryLoafers;

  /// No description provided for @wardrobeSubcategoryOxfordShoes.
  ///
  /// In uz, this message translates to:
  /// **'Oksford tufli'**
  String get wardrobeSubcategoryOxfordShoes;

  /// No description provided for @wardrobeSubcategoryBoots.
  ///
  /// In uz, this message translates to:
  /// **'Botinka'**
  String get wardrobeSubcategoryBoots;

  /// No description provided for @wardrobeSubcategorySandals.
  ///
  /// In uz, this message translates to:
  /// **'Sandal'**
  String get wardrobeSubcategorySandals;

  /// No description provided for @wardrobeSubcategoryTote.
  ///
  /// In uz, this message translates to:
  /// **'Tote sumka'**
  String get wardrobeSubcategoryTote;

  /// No description provided for @wardrobeSubcategoryBackpack.
  ///
  /// In uz, this message translates to:
  /// **'Ryukzak'**
  String get wardrobeSubcategoryBackpack;

  /// No description provided for @wardrobeSubcategoryCrossbody.
  ///
  /// In uz, this message translates to:
  /// **'Yelka sumkasi'**
  String get wardrobeSubcategoryCrossbody;

  /// No description provided for @wardrobeSubcategoryClutch.
  ///
  /// In uz, this message translates to:
  /// **'Klatch'**
  String get wardrobeSubcategoryClutch;

  /// No description provided for @wardrobeSubcategoryBelt.
  ///
  /// In uz, this message translates to:
  /// **'Kamar'**
  String get wardrobeSubcategoryBelt;

  /// No description provided for @wardrobeSubcategoryScarf.
  ///
  /// In uz, this message translates to:
  /// **'Sharf'**
  String get wardrobeSubcategoryScarf;

  /// No description provided for @wardrobeSubcategoryHat.
  ///
  /// In uz, this message translates to:
  /// **'Bosh kiyim'**
  String get wardrobeSubcategoryHat;

  /// No description provided for @wardrobeSubcategoryWatch.
  ///
  /// In uz, this message translates to:
  /// **'Soat'**
  String get wardrobeSubcategoryWatch;

  /// No description provided for @wardrobeSubcategorySunglasses.
  ///
  /// In uz, this message translates to:
  /// **'Quyosh ko‘zoynagi'**
  String get wardrobeSubcategorySunglasses;

  /// No description provided for @wardrobePatternSolid.
  ///
  /// In uz, this message translates to:
  /// **'Bir rangli'**
  String get wardrobePatternSolid;

  /// No description provided for @wardrobePatternStriped.
  ///
  /// In uz, this message translates to:
  /// **'Yo‘l-yo‘l'**
  String get wardrobePatternStriped;

  /// No description provided for @wardrobePatternChecked.
  ///
  /// In uz, this message translates to:
  /// **'Katak'**
  String get wardrobePatternChecked;

  /// No description provided for @wardrobePatternPlaid.
  ///
  /// In uz, this message translates to:
  /// **'Shotland katak'**
  String get wardrobePatternPlaid;

  /// No description provided for @wardrobePatternFloral.
  ///
  /// In uz, this message translates to:
  /// **'Gulli'**
  String get wardrobePatternFloral;

  /// No description provided for @wardrobePatternGraphic.
  ///
  /// In uz, this message translates to:
  /// **'Grafik'**
  String get wardrobePatternGraphic;

  /// No description provided for @wardrobePatternColorBlock.
  ///
  /// In uz, this message translates to:
  /// **'Rang bloklari'**
  String get wardrobePatternColorBlock;

  /// No description provided for @wardrobePatternDenim.
  ///
  /// In uz, this message translates to:
  /// **'Denim'**
  String get wardrobePatternDenim;

  /// No description provided for @wardrobeMaterialCotton.
  ///
  /// In uz, this message translates to:
  /// **'Paxta'**
  String get wardrobeMaterialCotton;

  /// No description provided for @wardrobeMaterialLinen.
  ///
  /// In uz, this message translates to:
  /// **'Zig‘ir'**
  String get wardrobeMaterialLinen;

  /// No description provided for @wardrobeMaterialDenim.
  ///
  /// In uz, this message translates to:
  /// **'Denim'**
  String get wardrobeMaterialDenim;

  /// No description provided for @wardrobeMaterialWool.
  ///
  /// In uz, this message translates to:
  /// **'Jun'**
  String get wardrobeMaterialWool;

  /// No description provided for @wardrobeMaterialCashmere.
  ///
  /// In uz, this message translates to:
  /// **'Kashemir'**
  String get wardrobeMaterialCashmere;

  /// No description provided for @wardrobeMaterialSilk.
  ///
  /// In uz, this message translates to:
  /// **'Ipak'**
  String get wardrobeMaterialSilk;

  /// No description provided for @wardrobeMaterialPolyester.
  ///
  /// In uz, this message translates to:
  /// **'Poliester'**
  String get wardrobeMaterialPolyester;

  /// No description provided for @wardrobeMaterialNylon.
  ///
  /// In uz, this message translates to:
  /// **'Neylon'**
  String get wardrobeMaterialNylon;

  /// No description provided for @wardrobeMaterialLeather.
  ///
  /// In uz, this message translates to:
  /// **'Charm'**
  String get wardrobeMaterialLeather;

  /// No description provided for @wardrobeMaterialSuede.
  ///
  /// In uz, this message translates to:
  /// **'Zamsh'**
  String get wardrobeMaterialSuede;

  /// No description provided for @wardrobeMaterialKnit.
  ///
  /// In uz, this message translates to:
  /// **'Trikotaj'**
  String get wardrobeMaterialKnit;

  /// No description provided for @wardrobeMaterialBlend.
  ///
  /// In uz, this message translates to:
  /// **'Aralash'**
  String get wardrobeMaterialBlend;

  /// No description provided for @wardrobeSleeveShort.
  ///
  /// In uz, this message translates to:
  /// **'Kalta yeng'**
  String get wardrobeSleeveShort;

  /// No description provided for @wardrobeSleeveLong.
  ///
  /// In uz, this message translates to:
  /// **'Uzun yeng'**
  String get wardrobeSleeveLong;

  /// No description provided for @wardrobeSleeveSleeveless.
  ///
  /// In uz, this message translates to:
  /// **'Yengsiz'**
  String get wardrobeSleeveSleeveless;

  /// No description provided for @wardrobeSleeveThreeQuarter.
  ///
  /// In uz, this message translates to:
  /// **'3/4 yeng'**
  String get wardrobeSleeveThreeQuarter;

  /// No description provided for @wardrobeFitSlim.
  ///
  /// In uz, this message translates to:
  /// **'Tor'**
  String get wardrobeFitSlim;

  /// No description provided for @wardrobeFitRegular.
  ///
  /// In uz, this message translates to:
  /// **'O‘rtacha'**
  String get wardrobeFitRegular;

  /// No description provided for @wardrobeFitRelaxed.
  ///
  /// In uz, this message translates to:
  /// **'Erkin'**
  String get wardrobeFitRelaxed;

  /// No description provided for @wardrobeFitOversized.
  ///
  /// In uz, this message translates to:
  /// **'Keng'**
  String get wardrobeFitOversized;

  /// No description provided for @wardrobeFormalityCasual.
  ///
  /// In uz, this message translates to:
  /// **'Kundalik'**
  String get wardrobeFormalityCasual;

  /// No description provided for @wardrobeFormalitySmartCasual.
  ///
  /// In uz, this message translates to:
  /// **'Smart-casual'**
  String get wardrobeFormalitySmartCasual;

  /// No description provided for @wardrobeFormalityFormal.
  ///
  /// In uz, this message translates to:
  /// **'Rasmiy'**
  String get wardrobeFormalityFormal;

  /// No description provided for @wardrobeFormalityBlackTie.
  ///
  /// In uz, this message translates to:
  /// **'Tantanali'**
  String get wardrobeFormalityBlackTie;

  /// No description provided for @wardrobeSeasonSpring.
  ///
  /// In uz, this message translates to:
  /// **'Bahor'**
  String get wardrobeSeasonSpring;

  /// No description provided for @wardrobeSeasonSummer.
  ///
  /// In uz, this message translates to:
  /// **'Yoz'**
  String get wardrobeSeasonSummer;

  /// No description provided for @wardrobeSeasonAutumn.
  ///
  /// In uz, this message translates to:
  /// **'Kuz'**
  String get wardrobeSeasonAutumn;

  /// No description provided for @wardrobeSeasonWinter.
  ///
  /// In uz, this message translates to:
  /// **'Qish'**
  String get wardrobeSeasonWinter;

  /// No description provided for @wardrobeGenderMale.
  ///
  /// In uz, this message translates to:
  /// **'Erkaklar'**
  String get wardrobeGenderMale;

  /// No description provided for @wardrobeGenderFemale.
  ///
  /// In uz, this message translates to:
  /// **'Ayollar'**
  String get wardrobeGenderFemale;

  /// No description provided for @wardrobeGenderUnisex.
  ///
  /// In uz, this message translates to:
  /// **'Uniseks'**
  String get wardrobeGenderUnisex;

  /// No description provided for @wardrobeSingularOuterwear.
  ///
  /// In uz, this message translates to:
  /// **'Ustki kiyim'**
  String get wardrobeSingularOuterwear;

  /// No description provided for @wardrobeSingularShirt.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylak'**
  String get wardrobeSingularShirt;

  /// No description provided for @wardrobeSingularPants.
  ///
  /// In uz, this message translates to:
  /// **'Shim'**
  String get wardrobeSingularPants;

  /// No description provided for @wardrobeSingularDress.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylak'**
  String get wardrobeSingularDress;

  /// No description provided for @wardrobeSingularShoes.
  ///
  /// In uz, this message translates to:
  /// **'Poyabzal'**
  String get wardrobeSingularShoes;

  /// No description provided for @wardrobeSingularBag.
  ///
  /// In uz, this message translates to:
  /// **'Sumka'**
  String get wardrobeSingularBag;

  /// No description provided for @wardrobeSingularAccessory.
  ///
  /// In uz, this message translates to:
  /// **'Aksessuar'**
  String get wardrobeSingularAccessory;

  /// No description provided for @wardrobeFieldCategory.
  ///
  /// In uz, this message translates to:
  /// **'Toifa'**
  String get wardrobeFieldCategory;

  /// No description provided for @wardrobeFieldSubcategory.
  ///
  /// In uz, this message translates to:
  /// **'Tur'**
  String get wardrobeFieldSubcategory;

  /// No description provided for @wardrobeFieldColors.
  ///
  /// In uz, this message translates to:
  /// **'Ranglar'**
  String get wardrobeFieldColors;

  /// No description provided for @wardrobeFieldPattern.
  ///
  /// In uz, this message translates to:
  /// **'Naqsh'**
  String get wardrobeFieldPattern;

  /// No description provided for @wardrobeFieldMaterial.
  ///
  /// In uz, this message translates to:
  /// **'Material'**
  String get wardrobeFieldMaterial;

  /// No description provided for @wardrobeFieldSleeveLength.
  ///
  /// In uz, this message translates to:
  /// **'Yeng'**
  String get wardrobeFieldSleeveLength;

  /// No description provided for @wardrobeFieldFit.
  ///
  /// In uz, this message translates to:
  /// **'Bichim'**
  String get wardrobeFieldFit;

  /// No description provided for @wardrobeFieldStyle.
  ///
  /// In uz, this message translates to:
  /// **'Uslub'**
  String get wardrobeFieldStyle;

  /// No description provided for @wardrobeFieldSeason.
  ///
  /// In uz, this message translates to:
  /// **'Mavsum'**
  String get wardrobeFieldSeason;

  /// No description provided for @wardrobeFieldGender.
  ///
  /// In uz, this message translates to:
  /// **'Kim uchun'**
  String get wardrobeFieldGender;

  /// No description provided for @wardrobeFieldFormality.
  ///
  /// In uz, this message translates to:
  /// **'Rasmiylik'**
  String get wardrobeFieldFormality;

  /// No description provided for @styleCasual.
  ///
  /// In uz, this message translates to:
  /// **'Kundalik'**
  String get styleCasual;

  /// No description provided for @styleSmartCasual.
  ///
  /// In uz, this message translates to:
  /// **'Smart-casual'**
  String get styleSmartCasual;

  /// No description provided for @styleFormal.
  ///
  /// In uz, this message translates to:
  /// **'Rasmiy'**
  String get styleFormal;

  /// No description provided for @styleSporty.
  ///
  /// In uz, this message translates to:
  /// **'Sport'**
  String get styleSporty;

  /// No description provided for @styleBohemian.
  ///
  /// In uz, this message translates to:
  /// **'Bogema'**
  String get styleBohemian;

  /// No description provided for @styleMinimal.
  ///
  /// In uz, this message translates to:
  /// **'Minimalist'**
  String get styleMinimal;

  /// No description provided for @styleStreetwear.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘cha uslubi'**
  String get styleStreetwear;

  /// No description provided for @styleClassic.
  ///
  /// In uz, this message translates to:
  /// **'Klassik'**
  String get styleClassic;

  /// No description provided for @stylePreppy.
  ///
  /// In uz, this message translates to:
  /// **'Preppi'**
  String get stylePreppy;

  /// No description provided for @colorWhite.
  ///
  /// In uz, this message translates to:
  /// **'Oq'**
  String get colorWhite;

  /// No description provided for @colorBlack.
  ///
  /// In uz, this message translates to:
  /// **'Qora'**
  String get colorBlack;

  /// No description provided for @colorBeige.
  ///
  /// In uz, this message translates to:
  /// **'Bej'**
  String get colorBeige;

  /// No description provided for @colorGray.
  ///
  /// In uz, this message translates to:
  /// **'Kulrang'**
  String get colorGray;

  /// No description provided for @colorNavy.
  ///
  /// In uz, this message translates to:
  /// **'To‘q ko‘k'**
  String get colorNavy;

  /// No description provided for @colorBlue.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘k'**
  String get colorBlue;

  /// No description provided for @colorLightBlue.
  ///
  /// In uz, this message translates to:
  /// **'Havorang'**
  String get colorLightBlue;

  /// No description provided for @colorGreen.
  ///
  /// In uz, this message translates to:
  /// **'Yashil'**
  String get colorGreen;

  /// No description provided for @colorOlive.
  ///
  /// In uz, this message translates to:
  /// **'Zaytun'**
  String get colorOlive;

  /// No description provided for @colorKhaki.
  ///
  /// In uz, this message translates to:
  /// **'Xaki'**
  String get colorKhaki;

  /// No description provided for @colorBrown.
  ///
  /// In uz, this message translates to:
  /// **'Jigarrang'**
  String get colorBrown;

  /// No description provided for @colorTan.
  ///
  /// In uz, this message translates to:
  /// **'Och jigarrang'**
  String get colorTan;

  /// No description provided for @colorRed.
  ///
  /// In uz, this message translates to:
  /// **'Qizil'**
  String get colorRed;

  /// No description provided for @colorBurgundy.
  ///
  /// In uz, this message translates to:
  /// **'Bordo'**
  String get colorBurgundy;

  /// No description provided for @colorPink.
  ///
  /// In uz, this message translates to:
  /// **'Pushti'**
  String get colorPink;

  /// No description provided for @colorOrange.
  ///
  /// In uz, this message translates to:
  /// **'To‘q sariq'**
  String get colorOrange;

  /// No description provided for @colorYellow.
  ///
  /// In uz, this message translates to:
  /// **'Sariq'**
  String get colorYellow;

  /// No description provided for @colorPurple.
  ///
  /// In uz, this message translates to:
  /// **'Binafsha'**
  String get colorPurple;

  /// No description provided for @colorTeal.
  ///
  /// In uz, this message translates to:
  /// **'Feruza'**
  String get colorTeal;

  /// No description provided for @colorCream.
  ///
  /// In uz, this message translates to:
  /// **'Krem'**
  String get colorCream;

  /// No description provided for @colorIvory.
  ///
  /// In uz, this message translates to:
  /// **'Fil suyagi'**
  String get colorIvory;

  /// No description provided for @colorRust.
  ///
  /// In uz, this message translates to:
  /// **'Zang rang'**
  String get colorRust;

  /// No description provided for @colorMustard.
  ///
  /// In uz, this message translates to:
  /// **'Xantal'**
  String get colorMustard;

  /// No description provided for @colorItemWhite.
  ///
  /// In uz, this message translates to:
  /// **'oq'**
  String get colorItemWhite;

  /// No description provided for @colorItemBlack.
  ///
  /// In uz, this message translates to:
  /// **'qora'**
  String get colorItemBlack;

  /// No description provided for @colorItemBeige.
  ///
  /// In uz, this message translates to:
  /// **'bej'**
  String get colorItemBeige;

  /// No description provided for @colorItemGray.
  ///
  /// In uz, this message translates to:
  /// **'kulrang'**
  String get colorItemGray;

  /// No description provided for @colorItemNavy.
  ///
  /// In uz, this message translates to:
  /// **'to‘q ko‘k'**
  String get colorItemNavy;

  /// No description provided for @colorItemBlue.
  ///
  /// In uz, this message translates to:
  /// **'ko‘k'**
  String get colorItemBlue;

  /// No description provided for @colorItemLightBlue.
  ///
  /// In uz, this message translates to:
  /// **'havorang'**
  String get colorItemLightBlue;

  /// No description provided for @colorItemGreen.
  ///
  /// In uz, this message translates to:
  /// **'yashil'**
  String get colorItemGreen;

  /// No description provided for @colorItemOlive.
  ///
  /// In uz, this message translates to:
  /// **'zaytun'**
  String get colorItemOlive;

  /// No description provided for @colorItemKhaki.
  ///
  /// In uz, this message translates to:
  /// **'xaki'**
  String get colorItemKhaki;

  /// No description provided for @colorItemBrown.
  ///
  /// In uz, this message translates to:
  /// **'jigarrang'**
  String get colorItemBrown;

  /// No description provided for @colorItemTan.
  ///
  /// In uz, this message translates to:
  /// **'och jigarrang'**
  String get colorItemTan;

  /// No description provided for @colorItemRed.
  ///
  /// In uz, this message translates to:
  /// **'qizil'**
  String get colorItemRed;

  /// No description provided for @colorItemBurgundy.
  ///
  /// In uz, this message translates to:
  /// **'bordo'**
  String get colorItemBurgundy;

  /// No description provided for @colorItemPink.
  ///
  /// In uz, this message translates to:
  /// **'pushti'**
  String get colorItemPink;

  /// No description provided for @colorItemOrange.
  ///
  /// In uz, this message translates to:
  /// **'to‘q sariq'**
  String get colorItemOrange;

  /// No description provided for @colorItemYellow.
  ///
  /// In uz, this message translates to:
  /// **'sariq'**
  String get colorItemYellow;

  /// No description provided for @colorItemPurple.
  ///
  /// In uz, this message translates to:
  /// **'binafsha'**
  String get colorItemPurple;

  /// No description provided for @colorItemTeal.
  ///
  /// In uz, this message translates to:
  /// **'feruza'**
  String get colorItemTeal;

  /// No description provided for @colorItemCream.
  ///
  /// In uz, this message translates to:
  /// **'krem'**
  String get colorItemCream;

  /// No description provided for @colorItemIvory.
  ///
  /// In uz, this message translates to:
  /// **'fil suyagi'**
  String get colorItemIvory;

  /// No description provided for @colorItemRust.
  ///
  /// In uz, this message translates to:
  /// **'zang rang'**
  String get colorItemRust;

  /// No description provided for @colorItemMustard.
  ///
  /// In uz, this message translates to:
  /// **'xantal'**
  String get colorItemMustard;

  /// No description provided for @genderFemale.
  ///
  /// In uz, this message translates to:
  /// **'Ayol'**
  String get genderFemale;

  /// No description provided for @genderMale.
  ///
  /// In uz, this message translates to:
  /// **'Erkak'**
  String get genderMale;

  /// No description provided for @genderUnisex.
  ///
  /// In uz, this message translates to:
  /// **'Farqi yo‘q'**
  String get genderUnisex;

  /// No description provided for @genderOther.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa'**
  String get genderOther;

  /// No description provided for @fitSlim.
  ///
  /// In uz, this message translates to:
  /// **'Tor'**
  String get fitSlim;

  /// No description provided for @fitRegular.
  ///
  /// In uz, this message translates to:
  /// **'O‘rtacha'**
  String get fitRegular;

  /// No description provided for @fitRelaxed.
  ///
  /// In uz, this message translates to:
  /// **'Erkin'**
  String get fitRelaxed;

  /// No description provided for @fitOversized.
  ///
  /// In uz, this message translates to:
  /// **'Keng (oversize)'**
  String get fitOversized;

  /// The name of one item from its main colour and its type, both in lower case ("oq futbolka"); the app capitalises the first letter. color is the colour as it goes with an item (colorItem*).
  ///
  /// In uz, this message translates to:
  /// **'{color} {type}'**
  String wardrobeItemName(String color, String type);

  /// No description provided for @errorNoNetwork.
  ///
  /// In uz, this message translates to:
  /// **'Internet aloqasi yo‘q. Ulanishni tekshirib, qayta urinib ko‘ring.'**
  String get errorNoNetwork;

  /// No description provided for @errorApiUnreachable.
  ///
  /// In uz, this message translates to:
  /// **'Lookly serveriga ulanib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorApiUnreachable;

  /// No description provided for @errorTimeout.
  ///
  /// In uz, this message translates to:
  /// **'Server javobi kechikdi. Qayta urinib ko‘ring.'**
  String get errorTimeout;

  /// No description provided for @errorInsecure.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsiz ulanish o‘rnatilmadi. Boshqa tarmoqdan urinib ko‘ring.'**
  String get errorInsecure;

  /// No description provided for @errorCancelled.
  ///
  /// In uz, this message translates to:
  /// **'So‘rov bekor qilindi.'**
  String get errorCancelled;

  /// No description provided for @errorUnexpected.
  ///
  /// In uz, this message translates to:
  /// **'Kutilmagan javob olindi. Qayta urinib ko‘ring.'**
  String get errorUnexpected;

  /// No description provided for @errorUnexpectedError.
  ///
  /// In uz, this message translates to:
  /// **'Nimadir noto‘g‘ri ketdi. Qayta urinib ko‘ring.'**
  String get errorUnexpectedError;

  /// No description provided for @errorGeneric.
  ///
  /// In uz, this message translates to:
  /// **'Nimadir xato ketdi. Qayta urinib ko‘ring.'**
  String get errorGeneric;

  /// No description provided for @errorSignInRequired.
  ///
  /// In uz, this message translates to:
  /// **'Davom etish uchun tizimga kiring.'**
  String get errorSignInRequired;

  /// No description provided for @errorMaintenance.
  ///
  /// In uz, this message translates to:
  /// **'Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorMaintenance;

  /// No description provided for @errorFeatureDisabled.
  ///
  /// In uz, this message translates to:
  /// **'Bu bo‘lim vaqtincha ishlamayapti.'**
  String get errorFeatureDisabled;

  /// No description provided for @errorAccountBlocked.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing.'**
  String get errorAccountBlocked;

  /// No description provided for @errorSecureStorage.
  ///
  /// In uz, this message translates to:
  /// **'Sessiyani qurilmada xavfsiz saqlab bo‘lmadi. Qayta urinib ko‘ring yoki qurilmani qayta ishga tushiring.'**
  String get errorSecureStorage;

  /// No description provided for @signedOutExpired.
  ///
  /// In uz, this message translates to:
  /// **'Sessiya muddati tugadi. Iltimos, qayta kiring.'**
  String get signedOutExpired;

  /// No description provided for @signedOutRevoked.
  ///
  /// In uz, this message translates to:
  /// **'Sessiya yakunlangan. Iltimos, qayta kiring.'**
  String get signedOutRevoked;

  /// No description provided for @signedOutReused.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun sessiya yakunlandi. Iltimos, qayta kiring.'**
  String get signedOutReused;

  /// No description provided for @signedOutEnded.
  ///
  /// In uz, this message translates to:
  /// **'Sessiya tugadi. Iltimos, qayta kiring.'**
  String get signedOutEnded;

  /// No description provided for @signedOutStorage.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangan sessiyani o‘qib bo‘lmadi. Iltimos, qayta kiring.'**
  String get signedOutStorage;

  /// No description provided for @signedOutAccountDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingiz o‘chirildi.'**
  String get signedOutAccountDeleted;

  /// No description provided for @errorForbidden.
  ///
  /// In uz, this message translates to:
  /// **'Bu amalga ruxsat yo‘q.'**
  String get errorForbidden;

  /// No description provided for @errorNotFound.
  ///
  /// In uz, this message translates to:
  /// **'Ma’lumot topilmadi. U o‘chirilgan bo‘lishi mumkin.'**
  String get errorNotFound;

  /// No description provided for @errorPayloadTooLarge.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda katta. 8 MB dan kichik rasm tanlang.'**
  String get errorPayloadTooLarge;

  /// No description provided for @errorUnsupportedImage.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasm formati qo‘llab-quvvatlanmaydi — JPEG, PNG yoki WebP tanlang.'**
  String get errorUnsupportedImage;

  /// No description provided for @errorInvalidImage.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni o‘qib bo‘lmadi. Boshqa rasm tanlang.'**
  String get errorInvalidImage;

  /// No description provided for @errorImageDimensions.
  ///
  /// In uz, this message translates to:
  /// **'Rasm o‘lchami mos emas: qisqa tomoni kamida 256 px, tomonlari 8000 px dan oshmasin.'**
  String get errorImageDimensions;

  /// No description provided for @errorIdempotencyMismatch.
  ///
  /// In uz, this message translates to:
  /// **'Yuklash qayta boshlanishi kerak. Rasmni yana bir bor tanlang.'**
  String get errorIdempotencyMismatch;

  /// No description provided for @errorIdempotencyInProgress.
  ///
  /// In uz, this message translates to:
  /// **'Rasm hali qayta ishlanmoqda. Bir necha soniyadan so‘ng tekshiring.'**
  String get errorIdempotencyInProgress;

  /// No description provided for @errorRateLimited.
  ///
  /// In uz, this message translates to:
  /// **'Juda ko‘p urinish. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorRateLimited;

  /// No description provided for @errorInternal.
  ///
  /// In uz, this message translates to:
  /// **'Serverda xatolik yuz berdi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorInternal;

  /// No description provided for @errorSessionRace.
  ///
  /// In uz, this message translates to:
  /// **'Sessiya yangilanmoqda. Bir lahzadan so‘ng qayta urinib ko‘ring.'**
  String get errorSessionRace;

  /// No description provided for @errorSessionBusy.
  ///
  /// In uz, this message translates to:
  /// **'Server band. Bir necha soniyadan so‘ng qayta urinib ko‘ring.'**
  String get errorSessionBusy;

  /// No description provided for @errorNotAGarment.
  ///
  /// In uz, this message translates to:
  /// **'Rasmda bitta kiyim aniq ko‘rinmadi. Bitta kiyimni yorug‘ joyda suratga oling.'**
  String get errorNotAGarment;

  /// No description provided for @errorAiQuota.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi AI limiti tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.'**
  String get errorAiQuota;

  /// No description provided for @errorAiUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'AI xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorAiUnavailable;

  /// No description provided for @errorPhotoQuality.
  ///
  /// In uz, this message translates to:
  /// **'Rasm sifati tahlil uchun yetarli emas. Kunduzgi yorug‘likda, aniq selfi oling.'**
  String get errorPhotoQuality;

  /// No description provided for @errorSkinNotVisible.
  ///
  /// In uz, this message translates to:
  /// **'Rasmda yuz terisi yetarlicha ko‘rinmadi. Yuzingiz to‘liq ko‘rinadigan selfi oling.'**
  String get errorSkinNotVisible;

  /// No description provided for @errorAnalysisUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'Rang tahlili hozir bajarilmadi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorAnalysisUnavailable;

  /// No description provided for @errorResetTokenInvalid.
  ///
  /// In uz, this message translates to:
  /// **'Havola yaroqsiz yoki muddati tugagan. Parolni tiklashni qaytadan so‘rang.'**
  String get errorResetTokenInvalid;

  /// No description provided for @errorPasswordResetUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'Parolni tiklash hozircha ishlamayapti. Keyinroq qayta urinib ko‘ring.'**
  String get errorPasswordResetUnavailable;

  /// No description provided for @errorConsentRequired.
  ///
  /// In uz, this message translates to:
  /// **'Maxfiylik siyosati va Foydalanish shartlari yangilandi. Davom etish uchun ularni ko‘rib chiqing va qabul qiling.'**
  String get errorConsentRequired;

  /// No description provided for @errorAppUpdateRequired.
  ///
  /// In uz, this message translates to:
  /// **'Ilovaning yangi versiyasi chiqdi. Davom etish uchun ilovani yangilang.'**
  String get errorAppUpdateRequired;

  /// No description provided for @errorPhoneCodeInvalid.
  ///
  /// In uz, this message translates to:
  /// **'Kod noto‘g‘ri. Qayta urinib ko‘ring.'**
  String get errorPhoneCodeInvalid;

  /// No description provided for @errorPhoneCodeExpired.
  ///
  /// In uz, this message translates to:
  /// **'Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.'**
  String get errorPhoneCodeExpired;

  /// No description provided for @errorPhoneInUse.
  ///
  /// In uz, this message translates to:
  /// **'Bu telefon raqami boshqa hisobga ulangan.'**
  String get errorPhoneInUse;

  /// No description provided for @errorSmsUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'SMS yuborib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorSmsUnavailable;

  /// No description provided for @errorEmailCodeExpired.
  ///
  /// In uz, this message translates to:
  /// **'Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.'**
  String get errorEmailCodeExpired;

  /// No description provided for @errorPremiumRequired.
  ///
  /// In uz, this message translates to:
  /// **'Bu imkoniyat Premium obunada mavjud.'**
  String get errorPremiumRequired;

  /// WARDROBE_LIMIT_REACHED (B11) with the free wardrobe limit the server sends in its `limit` detail (the admin panel sets it).
  ///
  /// In uz, this message translates to:
  /// **'Bepul garderobga {limit} tagacha kiyim qo‘shish mumkin, Premium’da bu cheklov yo‘q. Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.'**
  String errorWardrobeLimitReached(int limit);

  /// WARDROBE_LIMIT_REACHED (B11) when the answer carries no limit.
  ///
  /// In uz, this message translates to:
  /// **'Bepul garderob to‘ldi, Premium’da bu cheklov yo‘q. Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.'**
  String get errorWardrobeLimitReachedPlain;

  /// No description provided for @errorTrialAlreadyUsed.
  ///
  /// In uz, this message translates to:
  /// **'Bepul sinov muddatidan avval foydalangansiz.'**
  String get errorTrialAlreadyUsed;

  /// No description provided for @errorSubscriptionActive.
  ///
  /// In uz, this message translates to:
  /// **'Premium obunangiz allaqachon faol.'**
  String get errorSubscriptionActive;

  /// No description provided for @errorPurchaseInvalid.
  ///
  /// In uz, this message translates to:
  /// **'Xaridni tasdiqlab bo‘lmadi.'**
  String get errorPurchaseInvalid;

  /// No description provided for @errorPurchaseInUse.
  ///
  /// In uz, this message translates to:
  /// **'Bu xarid boshqa Lookly hisobiga bog‘langan.'**
  String get errorPurchaseInUse;

  /// No description provided for @errorPaymentUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'To‘lov xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get errorPaymentUnavailable;

  /// Title of a section refused with PREMIUM_REQUIRED (B11). No paywall or link: the app sells nothing yet.
  ///
  /// In uz, this message translates to:
  /// **'Premium imkoniyati'**
  String get premiumStateTitle;

  /// No description provided for @batchNotSentWardrobeFull.
  ///
  /// In uz, this message translates to:
  /// **'Yuborilmadi: bepul garderob to‘ldi.'**
  String get batchNotSentWardrobeFull;

  /// No description provided for @colorProfileDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Rang profili o‘chirildi. Selfi orqali qayta aniqlashingiz mumkin.'**
  String get colorProfileDeleted;

  /// The colour profile was deleted while it is Premium-only (B11): no new analysis is offered.
  ///
  /// In uz, this message translates to:
  /// **'Rang profili o‘chirildi.'**
  String get colorProfileDeletedLocked;

  /// No description provided for @commonLoadFailed.
  ///
  /// In uz, this message translates to:
  /// **'Yuklab bo‘lmadi.'**
  String get commonLoadFailed;

  /// No description provided for @colorProfileRedo.
  ///
  /// In uz, this message translates to:
  /// **'Qayta aniqlash'**
  String get colorProfileRedo;

  /// No description provided for @colorProfileTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rang profili'**
  String get colorProfileTitle;

  /// No description provided for @colorProfileOffHint.
  ///
  /// In uz, this message translates to:
  /// **'Avval aniqlangan rang profili ishlatilmaydi. Uni yuqoridagi tugma bilan o‘chirishingiz mumkin.'**
  String get colorProfileOffHint;

  /// No description provided for @colorProfileDeleteLabel.
  ///
  /// In uz, this message translates to:
  /// **'Rang profilini o‘chirish'**
  String get colorProfileDeleteLabel;

  /// No description provided for @colorProfileDeleteTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rang profilini o‘chirasizmi?'**
  String get colorProfileDeleteTitle;

  /// No description provided for @colorProfileDeleteMessage.
  ///
  /// In uz, this message translates to:
  /// **'Mavsum, ton, soch va ko‘z rangi o‘chiriladi. Selfi serverda saqlanmagan.'**
  String get colorProfileDeleteMessage;

  /// No description provided for @commonDelete.
  ///
  /// In uz, this message translates to:
  /// **'O‘chirish'**
  String get commonDelete;

  /// No description provided for @colorProfileEmptyTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rang profili aniqlanmagan'**
  String get colorProfileEmptyTitle;

  /// No description provided for @colorProfileEmptyBody.
  ///
  /// In uz, this message translates to:
  /// **'Bitta selfi bilan sizga mos ranglarni aniqlaymiz.'**
  String get colorProfileEmptyBody;

  /// No description provided for @colorProfileAnalyseSelfie.
  ///
  /// In uz, this message translates to:
  /// **'Selfi orqali aniqlash'**
  String get colorProfileAnalyseSelfie;

  /// No description provided for @colorProfileLowConfidence.
  ///
  /// In uz, this message translates to:
  /// **'Natija ishonchsiz: rasmda yuz yaxshi ko‘rinmagan bo‘lishi mumkin. Kunduzgi yorug‘likda, yuz to‘liq ko‘rinadigan selfi bilan qayta urinib ko‘ring.'**
  String get colorProfileLowConfidence;

  /// No description provided for @colorProfileTone.
  ///
  /// In uz, this message translates to:
  /// **'Ton'**
  String get colorProfileTone;

  /// No description provided for @colorProfileContrast.
  ///
  /// In uz, this message translates to:
  /// **'Kontrast'**
  String get colorProfileContrast;

  /// No description provided for @colorProfileSkin.
  ///
  /// In uz, this message translates to:
  /// **'Teri'**
  String get colorProfileSkin;

  /// No description provided for @colorProfileHair.
  ///
  /// In uz, this message translates to:
  /// **'Soch'**
  String get colorProfileHair;

  /// No description provided for @colorProfileEyes.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘z'**
  String get colorProfileEyes;

  /// No description provided for @colorProfileRecommended.
  ///
  /// In uz, this message translates to:
  /// **'Sizga mos ranglar'**
  String get colorProfileRecommended;

  /// No description provided for @colorProfileNeutral.
  ///
  /// In uz, this message translates to:
  /// **'Neytral ranglar'**
  String get colorProfileNeutral;

  /// No description provided for @colorProfileCaution.
  ///
  /// In uz, this message translates to:
  /// **'Ehtiyot bo‘ling'**
  String get colorProfileCaution;

  /// No description provided for @colorProfileSeasonUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Aniqlanmadi'**
  String get colorProfileSeasonUnknown;

  /// No description provided for @colorProfileYourSeason.
  ///
  /// In uz, this message translates to:
  /// **'Sizning mavsumingiz'**
  String get colorProfileYourSeason;

  /// No description provided for @colorProfileSeasonUnsure.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasm bo‘yicha mavsumni ishonchli aniqlab bo‘lmadi. Boshqa selfi bilan qayta urinib ko‘ring.'**
  String get colorProfileSeasonUnsure;

  /// No description provided for @colorProfileCloseSeason.
  ///
  /// In uz, this message translates to:
  /// **'Yaqin variant: {season}'**
  String colorProfileCloseSeason(String season);

  /// No description provided for @colorProfileAnalysed.
  ///
  /// In uz, this message translates to:
  /// **'Aniqlangan: {date}'**
  String colorProfileAnalysed(String date);

  /// No description provided for @colorProfileAnalysedConfidence.
  ///
  /// In uz, this message translates to:
  /// **'Aniqlangan: {date} · Ishonch: {percent}%'**
  String colorProfileAnalysedConfidence(String date, int percent);

  /// No description provided for @selfieConsentOnce.
  ///
  /// In uz, this message translates to:
  /// **'Rasm faqat bir marta tahlil qilinadi va serverda saqlanmaydi; tashqi AI xizmatiga yuborilmaydi.'**
  String get selfieConsentOnce;

  /// No description provided for @selfieConsentResult.
  ///
  /// In uz, this message translates to:
  /// **'Faqat natija saqlanadi: mavsum, ton, kontrast, teri/soch/ko‘z rangi va mos ranglar.'**
  String get selfieConsentResult;

  /// No description provided for @selfieConsentDelete.
  ///
  /// In uz, this message translates to:
  /// **'Natijani istalgan vaqtda «Rang profili» sahifasida o‘chirishingiz mumkin.'**
  String get selfieConsentDelete;

  /// No description provided for @selfieConsentExif.
  ///
  /// In uz, this message translates to:
  /// **'Rasm yuborishdan oldin undagi joylashuv va boshqa ma’lumotlar (EXIF/GPS) olib tashlanadi.'**
  String get selfieConsentExif;

  /// No description provided for @selfieConsentEstimate.
  ///
  /// In uz, this message translates to:
  /// **'Bu taxminiy styling tavsiyasi, tibbiy xulosa emas. Yorug‘lik va kamera natijaga ta’sir qiladi.'**
  String get selfieConsentEstimate;

  /// No description provided for @selfieTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rang profilini selfi orqali aniqlash'**
  String get selfieTitle;

  /// No description provided for @selfieTipLead.
  ///
  /// In uz, this message translates to:
  /// **'Maslahat:'**
  String get selfieTipLead;

  /// No description provided for @selfieTip.
  ///
  /// In uz, this message translates to:
  /// **'kunduzgi yorug‘likda, yuzingiz to‘liq ko‘rinadigan selfi oling.'**
  String get selfieTip;

  /// No description provided for @selfiePickFailed.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni olib bo‘lmadi. Qayta urinib ko‘ring yoki boshqa usulni tanlang.'**
  String get selfiePickFailed;

  /// No description provided for @selfieCameraDenied.
  ///
  /// In uz, this message translates to:
  /// **'Kameraga ruxsat berilmagan. Sozlamalardan ruxsat bering yoki galereyadan tanlang.'**
  String get selfieCameraDenied;

  /// No description provided for @selfiePhotosDenied.
  ///
  /// In uz, this message translates to:
  /// **'Rasmlarga ruxsat berilmagan. Sozlamalardan ruxsat bering yoki kameradan foydalaning.'**
  String get selfiePhotosDenied;

  /// No description provided for @selfieAgreeCamera.
  ///
  /// In uz, this message translates to:
  /// **'Roziman — selfi olish'**
  String get selfieAgreeCamera;

  /// No description provided for @selfieAgreeGallery.
  ///
  /// In uz, this message translates to:
  /// **'Roziman — galereyadan'**
  String get selfieAgreeGallery;

  /// No description provided for @selfiePreparing.
  ///
  /// In uz, this message translates to:
  /// **'Rasm tayyorlanmoqda…'**
  String get selfiePreparing;

  /// No description provided for @selfieAnalysing.
  ///
  /// In uz, this message translates to:
  /// **'Ranglar tahlil qilinmoqda…'**
  String get selfieAnalysing;

  /// No description provided for @commonDone.
  ///
  /// In uz, this message translates to:
  /// **'Tayyor'**
  String get commonDone;

  /// No description provided for @selfieTooSmall.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda kichik. Kattaroq rasm tanlang.'**
  String get selfieTooSmall;

  /// No description provided for @selfieTooLarge.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda katta. Boshqa rasm tanlang.'**
  String get selfieTooLarge;

  /// No description provided for @selfieOtherPhoto.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa rasm'**
  String get selfieOtherPhoto;

  /// No description provided for @selfieNotAnalysed.
  ///
  /// In uz, this message translates to:
  /// **'Tahlil qilinmadi.'**
  String get selfieNotAnalysed;

  /// No description provided for @commonRetry.
  ///
  /// In uz, this message translates to:
  /// **'Qayta urinish'**
  String get commonRetry;

  /// No description provided for @selfieUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Javob kelmadi: bu tahlil bajarilganmi — noma’lum. Quyida serverdagi joriy natija ko‘rsatilgan (sanasiga qarang).'**
  String get selfieUnknown;

  /// No description provided for @selfieUnknownNone.
  ///
  /// In uz, this message translates to:
  /// **'Serverda hali rang profili yo‘q.'**
  String get selfieUnknownNone;

  /// No description provided for @selfieUnknownUnread.
  ///
  /// In uz, this message translates to:
  /// **'Serverdagi natijani tekshirib bo‘lmadi.'**
  String get selfieUnknownUnread;

  /// No description provided for @selfieAnalyseAgain.
  ///
  /// In uz, this message translates to:
  /// **'Qayta tahlil qilish'**
  String get selfieAnalyseAgain;

  /// No description provided for @commonClose.
  ///
  /// In uz, this message translates to:
  /// **'Yopish'**
  String get commonClose;

  /// No description provided for @selfieScreenTitle.
  ///
  /// In uz, this message translates to:
  /// **'Selfi tahlili'**
  String get selfieScreenTitle;

  /// No description provided for @selfieRejectDark.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda qorong‘i. Yorug‘roq joyda, yuzingizga yorug‘lik tushadigan selfi oling.'**
  String get selfieRejectDark;

  /// No description provided for @selfieRejectBright.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda yorug‘. To‘g‘ridan-to‘g‘ri quyosh yoki chiroqqa qaramasdan qayta oling.'**
  String get selfieRejectBright;

  /// No description provided for @selfieRejectBlurry.
  ///
  /// In uz, this message translates to:
  /// **'Rasm xira chiqdi. Telefonni qimirlatmasdan, aniq selfi oling.'**
  String get selfieRejectBlurry;

  /// No description provided for @selfieRejectBackground.
  ///
  /// In uz, this message translates to:
  /// **'Yuz va fonni ajratib bo‘lmadi. Oddiy, teriga o‘xshamagan fon oldida suratga oling.'**
  String get selfieRejectBackground;

  /// No description provided for @selfieRejectQuality.
  ///
  /// In uz, this message translates to:
  /// **'Rasm sifati tahlil uchun yetarli emas. Kunduzgi yorug‘likda, aniq selfi oling.'**
  String get selfieRejectQuality;

  /// No description provided for @selfieRejectSkin.
  ///
  /// In uz, this message translates to:
  /// **'Rasmda yuz terisi yetarlicha ko‘rinmadi. Yuzingiz to‘liq ko‘rinadigan selfi oling.'**
  String get selfieRejectSkin;

  /// No description provided for @selfieRejectOther.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasmni tahlil qilib bo‘lmadi. Boshqa rasm tanlang.'**
  String get selfieRejectOther;

  /// No description provided for @chatResendTitle.
  ///
  /// In uz, this message translates to:
  /// **'Yana yuborasizmi?'**
  String get chatResendTitle;

  /// No description provided for @chatResendMessage.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi xabar serverga yetib borgan bo‘lishi mumkin. Aynan shu matnni qayta yuborsangiz, server uni ikki marta saqlamaydi; matnni o‘zgartirsangiz, u yangi xabar bo‘ladi. Avval suhbatni yangilab tekshirishingiz mumkin.'**
  String get chatResendMessage;

  /// No description provided for @chatResendConfirm.
  ///
  /// In uz, this message translates to:
  /// **'Yana yuborish'**
  String get chatResendConfirm;

  /// No description provided for @chatLoading.
  ///
  /// In uz, this message translates to:
  /// **'Suhbat yuklanmoqda'**
  String get chatLoading;

  /// No description provided for @chatNotFoundTitle.
  ///
  /// In uz, this message translates to:
  /// **'Suhbat topilmadi'**
  String get chatNotFoundTitle;

  /// No description provided for @chatNotFoundMessage.
  ///
  /// In uz, this message translates to:
  /// **'U mavjud emas yoki sizga tegishli emas.'**
  String get chatNotFoundMessage;

  /// No description provided for @chatNewTitle.
  ///
  /// In uz, this message translates to:
  /// **'Yangi suhbat'**
  String get chatNewTitle;

  /// No description provided for @chatTitle.
  ///
  /// In uz, this message translates to:
  /// **'Suhbat'**
  String get chatTitle;

  /// No description provided for @chatRestarted.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi suhbat topilmadi — server yangi suhbat boshladi.'**
  String get chatRestarted;

  /// No description provided for @chatNotSent.
  ///
  /// In uz, this message translates to:
  /// **'Xabar yuborilmadi.'**
  String get chatNotSent;

  /// No description provided for @chatDraftKept.
  ///
  /// In uz, this message translates to:
  /// **'{reason} Matningiz saqlanib qoldi.'**
  String chatDraftKept(String reason);

  /// No description provided for @chatReplyUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Javob holatini bilib bo‘lmadi. Suhbatni yangilang.'**
  String get chatReplyUnknown;

  /// No description provided for @chatRefresh.
  ///
  /// In uz, this message translates to:
  /// **'Suhbatni yangilash'**
  String get chatRefresh;

  /// No description provided for @chatSuggestWork.
  ///
  /// In uz, this message translates to:
  /// **'Bugun ishga nima kiyay?'**
  String get chatSuggestWork;

  /// No description provided for @chatSuggestBlackTrousers.
  ///
  /// In uz, this message translates to:
  /// **'Qora shimga qaysi rang mos keladi?'**
  String get chatSuggestBlackTrousers;

  /// No description provided for @chatSuggestWedding.
  ///
  /// In uz, this message translates to:
  /// **'To‘yga garderobimdan obraz tuzib ber'**
  String get chatSuggestWedding;

  /// No description provided for @chatSuggestMissing.
  ///
  /// In uz, this message translates to:
  /// **'Qaysi kiyimlarim yetishmayapti?'**
  String get chatSuggestMissing;

  /// No description provided for @chatEmptyTitle.
  ///
  /// In uz, this message translates to:
  /// **'Nima haqida gaplashamiz?'**
  String get chatEmptyTitle;

  /// No description provided for @chatEmptyBody.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingiz, ob-havo yoki tadbir haqida so‘rang. Stilist javobni kiyimlaringizga qarab beradi.'**
  String get chatEmptyBody;

  /// No description provided for @chatSending.
  ///
  /// In uz, this message translates to:
  /// **'Yuborilmoqda…'**
  String get chatSending;

  /// No description provided for @chatNoReply.
  ///
  /// In uz, this message translates to:
  /// **'Javob olinmadi'**
  String get chatNoReply;

  /// No description provided for @chatTyping.
  ///
  /// In uz, this message translates to:
  /// **'Stilist yozmoqda…'**
  String get chatTyping;

  /// No description provided for @chatLost.
  ///
  /// In uz, this message translates to:
  /// **'Javob kelmadi. Xabar serverga yetib bordimi — noma’lum. Matningiz saqlanib qoldi.'**
  String get chatLost;

  /// No description provided for @chatList.
  ///
  /// In uz, this message translates to:
  /// **'Suhbatlar ro‘yxati'**
  String get chatList;

  /// No description provided for @chatHint.
  ///
  /// In uz, this message translates to:
  /// **'Stilistga yozing'**
  String get chatHint;

  /// No description provided for @chatWeatherNote.
  ///
  /// In uz, this message translates to:
  /// **'Hozirgi ob-havo hisobga olinadi.'**
  String get chatWeatherNote;

  /// No description provided for @chatMemoryNote.
  ///
  /// In uz, this message translates to:
  /// **'Stilist suhbatda aytgan afzalliklaringizni eslab qolishi mumkin.'**
  String get chatMemoryNote;

  /// No description provided for @chatSend.
  ///
  /// In uz, this message translates to:
  /// **'Yuborish'**
  String get chatSend;

  /// No description provided for @chatSaved.
  ///
  /// In uz, this message translates to:
  /// **'Saqlandi'**
  String get chatSaved;

  /// No description provided for @chatSaveOutfit.
  ///
  /// In uz, this message translates to:
  /// **'Obraz sifatida saqlash'**
  String get chatSaveOutfit;

  /// No description provided for @chatReplyOther.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa variant'**
  String get chatReplyOther;

  /// No description provided for @chatReplyOtherMessage.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa variant taklif qiling'**
  String get chatReplyOtherMessage;

  /// No description provided for @chatReplyFormal.
  ///
  /// In uz, this message translates to:
  /// **'Rasmiyroq'**
  String get chatReplyFormal;

  /// No description provided for @chatReplyFormalMessage.
  ///
  /// In uz, this message translates to:
  /// **'Shuni rasmiyroq qilib bering'**
  String get chatReplyFormalMessage;

  /// No description provided for @chatReplyWarmer.
  ///
  /// In uz, this message translates to:
  /// **'Issiqroq'**
  String get chatReplyWarmer;

  /// No description provided for @chatReplyWarmerMessage.
  ///
  /// In uz, this message translates to:
  /// **'Shuni issiqroq qilib bering'**
  String get chatReplyWarmerMessage;

  /// No description provided for @batchTitle.
  ///
  /// In uz, this message translates to:
  /// **'{total} ta rasm qo‘shilmoqda'**
  String batchTitle(int total);

  /// No description provided for @batchSending.
  ///
  /// In uz, this message translates to:
  /// **'Rasm {position} / {total} yuborilmoqda…'**
  String batchSending(int position, int total);

  /// No description provided for @batchWaiting.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi rasmlar tahlil qilinmoqda. Navbat kutilmoqda…'**
  String get batchWaiting;

  /// No description provided for @batchSummary.
  ///
  /// In uz, this message translates to:
  /// **'{total} tadan {added} tasi qo‘shildi'**
  String batchSummary(int total, int added);

  /// No description provided for @batchStopping.
  ///
  /// In uz, this message translates to:
  /// **'To‘xtatilmoqda…'**
  String get batchStopping;

  /// No description provided for @batchAddedNote.
  ///
  /// In uz, this message translates to:
  /// **'Qo‘shilganlari garderobda tahlil qilinmoqda.'**
  String get batchAddedNote;

  /// No description provided for @batchPhoto.
  ///
  /// In uz, this message translates to:
  /// **'{number}-rasm'**
  String batchPhoto(int number);

  /// No description provided for @batchCancelled.
  ///
  /// In uz, this message translates to:
  /// **'To‘xtatildi. Rasm serverga yetib borgan bo‘lsa, garderobda ko‘rinadi.'**
  String get batchCancelled;

  /// No description provided for @batchNotSentQuota.
  ///
  /// In uz, this message translates to:
  /// **'Yuborilmadi: bugungi limit tugadi.'**
  String get batchNotSentQuota;

  /// No description provided for @batchNotSentCancelled.
  ///
  /// In uz, this message translates to:
  /// **'Yuborilmadi: bekor qildingiz.'**
  String get batchNotSentCancelled;

  /// No description provided for @batchQueued.
  ///
  /// In uz, this message translates to:
  /// **'Yuborilmadi: “Qayta urinish” bosilsa yuboriladi.'**
  String get batchQueued;

  /// No description provided for @batchDropped.
  ///
  /// In uz, this message translates to:
  /// **'Yana {count} ta rasm tanlangan edi: bir martada ko‘pi bilan {max} ta qo‘shiladi.'**
  String batchDropped(int count, int max);

  /// No description provided for @uploadCancelled.
  ///
  /// In uz, this message translates to:
  /// **'Yuklash to‘xtatildi. Rasm serverga yetib borgan bo‘lishi mumkin — “Qayta urinish” kiyimni ikki marta qo‘shmaydi.'**
  String get uploadCancelled;

  /// No description provided for @uploadBusy.
  ///
  /// In uz, this message translates to:
  /// **'Xizmat hozir band. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get uploadBusy;

  /// No description provided for @analysisFailed.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get analysisFailed;

  /// No description provided for @tooManyAnalysing.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.'**
  String get tooManyAnalysing;

  /// No description provided for @rejectTooSmall.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda kichik: qisqa tomoni kamida 256 px bo‘lishi kerak. Boshqa rasm tanlang.'**
  String get rejectTooSmall;

  /// No description provided for @rejectDimensions.
  ///
  /// In uz, this message translates to:
  /// **'Rasm o‘lchami mos emas: qisqa tomoni kamida 256 px, tomonlari 8000 px dan oshmasin. Boshqa rasm tanlang.'**
  String get rejectDimensions;

  /// No description provided for @rejectTooLarge.
  ///
  /// In uz, this message translates to:
  /// **'Rasm juda katta (8 MB dan oshdi). Boshqa rasm tanlang.'**
  String get rejectTooLarge;

  /// No description provided for @rejectUnsupported.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasm formati qo‘llab-quvvatlanmaydi. Boshqa rasm tanlang.'**
  String get rejectUnsupported;

  /// No description provided for @rejectUnreadable.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni o‘qib bo‘lmadi. Boshqa rasm tanlang.'**
  String get rejectUnreadable;

  /// No description provided for @rejectOrientation.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni to‘g‘ri burib bo‘lmadi. Boshqa rasm tanlang.'**
  String get rejectOrientation;

  /// No description provided for @rejectKeyMismatch.
  ///
  /// In uz, this message translates to:
  /// **'Yuklashni qaytadan boshlash kerak. Rasmni yana bir bor tanlang.'**
  String get rejectKeyMismatch;

  /// No description provided for @rejectNotAGarment.
  ///
  /// In uz, this message translates to:
  /// **'Rasmda kiyim topilmadi. Kiyim, poyabzal, sumka yoki aksessuarni suratga oling.'**
  String get rejectNotAGarment;

  /// No description provided for @rejectMultiple.
  ///
  /// In uz, this message translates to:
  /// **'Rasmda bir nechta kiyim bor. Har bir kiyimni alohida suratga oling.'**
  String get rejectMultiple;

  /// No description provided for @rejectUnclear.
  ///
  /// In uz, this message translates to:
  /// **'Rasm aniq emas. Kiyimni yorug‘ joyda, aniq qilib suratga oling.'**
  String get rejectUnclear;

  /// No description provided for @rejectImage.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasmni tahlil qilib bo‘lmadi. Boshqa rasm tanlang.'**
  String get rejectImage;

  /// No description provided for @rejectQuota.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi limit tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.'**
  String get rejectQuota;

  /// No description provided for @rejectRemoved.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasm o‘chirilgan. Uni qo‘shish uchun rasmni yana bir bor tanlang.'**
  String get rejectRemoved;

  /// No description provided for @rejectCameraDenied.
  ///
  /// In uz, this message translates to:
  /// **'Kameraga ruxsat berilmagan. Sozlamalardan Lookly uchun kamerani yoqing.'**
  String get rejectCameraDenied;

  /// No description provided for @rejectPhotosDenied.
  ///
  /// In uz, this message translates to:
  /// **'Rasmlarga ruxsat berilmagan. Sozlamalardan Lookly uchun rasmlarga ruxsat bering.'**
  String get rejectPhotosDenied;

  /// No description provided for @monthName1.
  ///
  /// In uz, this message translates to:
  /// **'yanvar'**
  String get monthName1;

  /// No description provided for @monthName2.
  ///
  /// In uz, this message translates to:
  /// **'fevral'**
  String get monthName2;

  /// No description provided for @monthName3.
  ///
  /// In uz, this message translates to:
  /// **'mart'**
  String get monthName3;

  /// No description provided for @monthName4.
  ///
  /// In uz, this message translates to:
  /// **'aprel'**
  String get monthName4;

  /// No description provided for @monthName5.
  ///
  /// In uz, this message translates to:
  /// **'may'**
  String get monthName5;

  /// No description provided for @monthName6.
  ///
  /// In uz, this message translates to:
  /// **'iyun'**
  String get monthName6;

  /// No description provided for @monthName7.
  ///
  /// In uz, this message translates to:
  /// **'iyul'**
  String get monthName7;

  /// No description provided for @monthName8.
  ///
  /// In uz, this message translates to:
  /// **'avgust'**
  String get monthName8;

  /// No description provided for @monthName9.
  ///
  /// In uz, this message translates to:
  /// **'sentabr'**
  String get monthName9;

  /// No description provided for @monthName10.
  ///
  /// In uz, this message translates to:
  /// **'oktabr'**
  String get monthName10;

  /// No description provided for @monthName11.
  ///
  /// In uz, this message translates to:
  /// **'noyabr'**
  String get monthName11;

  /// No description provided for @monthName12.
  ///
  /// In uz, this message translates to:
  /// **'dekabr'**
  String get monthName12;

  /// The month after a day number ("2 января"); in Uzbek and English the same as monthName1.
  ///
  /// In uz, this message translates to:
  /// **'yanvar'**
  String get monthOf1;

  /// No description provided for @monthOf2.
  ///
  /// In uz, this message translates to:
  /// **'fevral'**
  String get monthOf2;

  /// No description provided for @monthOf3.
  ///
  /// In uz, this message translates to:
  /// **'mart'**
  String get monthOf3;

  /// No description provided for @monthOf4.
  ///
  /// In uz, this message translates to:
  /// **'aprel'**
  String get monthOf4;

  /// No description provided for @monthOf5.
  ///
  /// In uz, this message translates to:
  /// **'may'**
  String get monthOf5;

  /// No description provided for @monthOf6.
  ///
  /// In uz, this message translates to:
  /// **'iyun'**
  String get monthOf6;

  /// No description provided for @monthOf7.
  ///
  /// In uz, this message translates to:
  /// **'iyul'**
  String get monthOf7;

  /// No description provided for @monthOf8.
  ///
  /// In uz, this message translates to:
  /// **'avgust'**
  String get monthOf8;

  /// No description provided for @monthOf9.
  ///
  /// In uz, this message translates to:
  /// **'sentabr'**
  String get monthOf9;

  /// No description provided for @monthOf10.
  ///
  /// In uz, this message translates to:
  /// **'oktabr'**
  String get monthOf10;

  /// No description provided for @monthOf11.
  ///
  /// In uz, this message translates to:
  /// **'noyabr'**
  String get monthOf11;

  /// No description provided for @monthOf12.
  ///
  /// In uz, this message translates to:
  /// **'dekabr'**
  String get monthOf12;

  /// No description provided for @weekday1.
  ///
  /// In uz, this message translates to:
  /// **'Dushanba'**
  String get weekday1;

  /// No description provided for @weekday2.
  ///
  /// In uz, this message translates to:
  /// **'Seshanba'**
  String get weekday2;

  /// No description provided for @weekday3.
  ///
  /// In uz, this message translates to:
  /// **'Chorshanba'**
  String get weekday3;

  /// No description provided for @weekday4.
  ///
  /// In uz, this message translates to:
  /// **'Payshanba'**
  String get weekday4;

  /// No description provided for @weekday5.
  ///
  /// In uz, this message translates to:
  /// **'Juma'**
  String get weekday5;

  /// No description provided for @weekday6.
  ///
  /// In uz, this message translates to:
  /// **'Shanba'**
  String get weekday6;

  /// No description provided for @weekday7.
  ///
  /// In uz, this message translates to:
  /// **'Yakshanba'**
  String get weekday7;

  /// A day of a month ("2-dekabr"); month is monthOf*.
  ///
  /// In uz, this message translates to:
  /// **'{day}-{month}'**
  String dateDayMonth(String day, String month);

  /// A calendar date such as a birthday; month is monthOf*.
  ///
  /// In uz, this message translates to:
  /// **'{year}-yil {day}-{month}'**
  String dateFull(String year, String day, String month);

  /// A weekday with its date ("Dushanba, 19-oktabr"); dayMonth is dateDayMonth.
  ///
  /// In uz, this message translates to:
  /// **'{weekday}, {dayMonth}'**
  String dateWeekday(String weekday, String dayMonth);

  /// Since a month, after "Lookly bilan … beri" (profileWithLookly); month is monthOf*. Every Uzbek month name ends in a consonant, so "-idan" follows it.
  ///
  /// In uz, this message translates to:
  /// **'{year}-yil {month}idan'**
  String dateSinceMonth(String year, String month);

  /// A calendar's month title ("Dekabr 2026"); month is monthName* with a capital letter.
  ///
  /// In uz, this message translates to:
  /// **'{month} {year}'**
  String dateMonthYear(String month, String year);

  /// A date in another year ("2-dekabr, 2025").
  ///
  /// In uz, this message translates to:
  /// **'{dayMonth}, {year}'**
  String dateDayMonthYear(String dayMonth, String year);

  /// No description provided for @dateDayTime.
  ///
  /// In uz, this message translates to:
  /// **'{dayMonth}, {time}'**
  String dateDayTime(String dayMonth, String time);

  /// No description provided for @profileTitle.
  ///
  /// In uz, this message translates to:
  /// **'Profil'**
  String get profileTitle;

  /// No description provided for @profileWardrobeStats.
  ///
  /// In uz, this message translates to:
  /// **'Garderob statistikasi'**
  String get profileWardrobeStats;

  /// No description provided for @profileColors.
  ///
  /// In uz, this message translates to:
  /// **'Ranglar'**
  String get profileColors;

  /// No description provided for @profileEditPreferences.
  ///
  /// In uz, this message translates to:
  /// **'Afzalliklarni tahrirlash'**
  String get profileEditPreferences;

  /// No description provided for @profileLinkPhone.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqamni ulash'**
  String get profileLinkPhone;

  /// No description provided for @profileLinkEmail.
  ///
  /// In uz, this message translates to:
  /// **'Emailni ulash'**
  String get profileLinkEmail;

  /// No description provided for @profileConfirmEmail.
  ///
  /// In uz, this message translates to:
  /// **'Emailni tasdiqlash'**
  String get profileConfirmEmail;

  /// Above the e-mail field in the profile, before the code is asked for: the account has a phone number, and the address typed is its own, never confirmed.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun email tasdiqlanganda telefon raqami hisobdan olib tashlanadi. Keyin uni qayta ulashingiz mumkin.'**
  String get emailConfirmTakesPhone;

  /// No description provided for @signInMethodsTitle.
  ///
  /// In uz, this message translates to:
  /// **'Kirish usullari'**
  String get signInMethodsTitle;

  /// No description provided for @signInMethodsIntro.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’ga ulangan raqam yoki email bilan kirasiz.'**
  String get signInMethodsIntro;

  /// A sign-in method (phone number or e-mail) the account does not have.
  ///
  /// In uz, this message translates to:
  /// **'Ulanmagan'**
  String get signInMethodNone;

  /// Under an e-mail address its owner has not confirmed with a code.
  ///
  /// In uz, this message translates to:
  /// **'Tasdiqlanmagan'**
  String get signInMethodUnconfirmed;

  /// No description provided for @signInMethodLink.
  ///
  /// In uz, this message translates to:
  /// **'Ulash'**
  String get signInMethodLink;

  /// No description provided for @signInMethodChange.
  ///
  /// In uz, this message translates to:
  /// **'O‘zgartirish'**
  String get signInMethodChange;

  /// No description provided for @errorMethodProofRequired.
  ///
  /// In uz, this message translates to:
  /// **'Kirish usullarini o‘zgartirishdan oldin bu siz ekaningizni tasdiqlang.'**
  String get errorMethodProofRequired;

  /// The step before a sign-in method changes: a code to a confirmed number or address (docs/plan/AP-account-protection.md).
  ///
  /// In uz, this message translates to:
  /// **'Bu siz ekaningizni tasdiqlang'**
  String get methodProofTitle;

  /// No description provided for @methodProofIntro.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingizni himoya qilish uchun avval tasdiqlangan raqamingiz yoki emailingizga kod yuboramiz. Keyin o‘zgarish davom etadi.'**
  String get methodProofIntro;

  /// No description provided for @methodProofByPhone.
  ///
  /// In uz, this message translates to:
  /// **'SMS kod olish'**
  String get methodProofByPhone;

  /// No description provided for @methodProofByEmail.
  ///
  /// In uz, this message translates to:
  /// **'Emailga kod olish'**
  String get methodProofByEmail;

  /// Under the choice; the support contacts follow it.
  ///
  /// In uz, this message translates to:
  /// **'Kodni ola olmasangiz, kirish usullarini o‘zingiz o‘zgartira olmaysiz. Bizga yozing, yordam beramiz.'**
  String get methodProofLost;

  /// No description provided for @methodProofLostTelegram.
  ///
  /// In uz, this message translates to:
  /// **'Kodni ola olmasangiz, hisobdan chiqib, Telegram orqali qayta kiring va 10 daqiqa ichida o‘zgartiring.'**
  String get methodProofLostTelegram;

  /// No description provided for @methodProofTelegram.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingizga hozir faqat Telegram orqali kirasiz. Hisobdan chiqib, Telegram orqali qayta kiring va 10 daqiqa ichida o‘zgartiring.'**
  String get methodProofTelegram;

  /// No description provided for @methodProofNone.
  ///
  /// In uz, this message translates to:
  /// **'Hozir tasdiqlash kodini yubora olmaymiz. Keyinroq urinib ko‘ring yoki bizga yozing.'**
  String get methodProofNone;

  /// No description provided for @methodProofOff.
  ///
  /// In uz, this message translates to:
  /// **'Kod yuborish hozircha o‘chirilgan. Boshqa usulni tanlang yoki keyinroq urinib ko‘ring.'**
  String get methodProofOff;

  /// No description provided for @signOutOthers.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa qurilmalardan chiqish'**
  String get signOutOthers;

  /// No description provided for @signOutOthersIntro.
  ///
  /// In uz, this message translates to:
  /// **'Telefoningizni yo‘qotgan yoki hisobingizga kimdir kirgan deb o‘ylasangiz, bu qurilmadan boshqa hamma joyda hisobdan chiqing.'**
  String get signOutOthersIntro;

  /// No description provided for @signOutOthersTitle.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa qurilmalardan chiqilsinmi?'**
  String get signOutOthersTitle;

  /// No description provided for @signOutOthersBody.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa hamma telefon va brauzerlarda hisobingizdan chiqiladi. Ularda qayta kirish uchun yangi kod kerak bo‘ladi. Bu qurilmada hech narsa o‘zgarmaydi.'**
  String get signOutOthersBody;

  /// The action of the question signOutOthersTitle.
  ///
  /// In uz, this message translates to:
  /// **'Chiqish'**
  String get signOutOthersConfirm;

  /// No description provided for @signOutOthersDone.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa hamma qurilmalardan chiqildi. Hisobingiz endi faqat shu yerda ochiq.'**
  String get signOutOthersDone;

  /// No description provided for @profileAbout.
  ///
  /// In uz, this message translates to:
  /// **'Ilova haqida va yordam'**
  String get profileAbout;

  /// No description provided for @profileSignOut.
  ///
  /// In uz, this message translates to:
  /// **'Chiqish'**
  String get profileSignOut;

  /// No description provided for @profileEnterName.
  ///
  /// In uz, this message translates to:
  /// **'Ismingizni kiriting'**
  String get profileEnterName;

  /// No description provided for @profilePhone.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqami'**
  String get profilePhone;

  /// No description provided for @profileStatClothes.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{kiyim}}'**
  String profileStatClothes(int count);

  /// No description provided for @profileStatSaved.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{saqlangan obraz}}'**
  String profileStatSaved(int count);

  /// No description provided for @profileStatChats.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{suhbat}}'**
  String profileStatChats(int count);

  /// No description provided for @themeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Mavzu'**
  String get themeTitle;

  /// No description provided for @themeSystem.
  ///
  /// In uz, this message translates to:
  /// **'Tizim'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In uz, this message translates to:
  /// **'Yorug‘'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In uz, this message translates to:
  /// **'Qorong‘i'**
  String get themeDark;

  /// No description provided for @profileDislikes.
  ///
  /// In uz, this message translates to:
  /// **'Yoqmaydi'**
  String get profileDislikes;

  /// No description provided for @profileLikes.
  ///
  /// In uz, this message translates to:
  /// **'Yoqadi'**
  String get profileLikes;

  /// No description provided for @commonLoading.
  ///
  /// In uz, this message translates to:
  /// **'Yuklanmoqda…'**
  String get commonLoading;

  /// No description provided for @profileDeleteAccount.
  ///
  /// In uz, this message translates to:
  /// **'Hisobni o‘chirish'**
  String get profileDeleteAccount;

  /// No description provided for @candidateLike.
  ///
  /// In uz, this message translates to:
  /// **'Yoqdi'**
  String get candidateLike;

  /// No description provided for @candidateDislike.
  ///
  /// In uz, this message translates to:
  /// **'Yoqmadi'**
  String get candidateDislike;

  /// No description provided for @commonSave.
  ///
  /// In uz, this message translates to:
  /// **'Saqlash'**
  String get commonSave;

  /// No description provided for @candidateVariant.
  ///
  /// In uz, this message translates to:
  /// **'{index}-variant'**
  String candidateVariant(int index);

  /// No description provided for @candidateChosen.
  ///
  /// In uz, this message translates to:
  /// **'Stilist tanlovi'**
  String get candidateChosen;

  /// No description provided for @candidateChecking.
  ///
  /// In uz, this message translates to:
  /// **'Saqlanganligi tekshirilmoqda…'**
  String get candidateChecking;

  /// No description provided for @candidateSaveUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Saqlash holati noma’lum: javob kelmadi, server uni saqlagan bo‘lishi mumkin. “Saqlanganlar”ni tekshiring.'**
  String get candidateSaveUnknown;

  /// No description provided for @candidateSaveUnknownShort.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangani noma’lum. “Saqlanganlar”ni tekshiring.'**
  String get candidateSaveUnknownShort;

  /// No description provided for @candidateCheckAgain.
  ///
  /// In uz, this message translates to:
  /// **'Qayta tekshirish'**
  String get candidateCheckAgain;

  /// No description provided for @candidateSavedList.
  ///
  /// In uz, this message translates to:
  /// **'Saqlanganlar'**
  String get candidateSavedList;

  /// No description provided for @candidateSaveOnceMore.
  ///
  /// In uz, this message translates to:
  /// **'Yana saqlash'**
  String get candidateSaveOnceMore;

  /// No description provided for @candidateSaveFailed.
  ///
  /// In uz, this message translates to:
  /// **'Saqlab bo‘lmadi.'**
  String get candidateSaveFailed;

  /// No description provided for @candidateFeedbackFailed.
  ///
  /// In uz, this message translates to:
  /// **'Fikr yuborilmadi. Qayta bosib ko‘ring.'**
  String get candidateFeedbackFailed;

  /// No description provided for @candidateFeedbackLiked.
  ///
  /// In uz, this message translates to:
  /// **'Fikringiz saqlandi — shunga o‘xshashlarni ko‘proq tavsiya qilamiz.'**
  String get candidateFeedbackLiked;

  /// No description provided for @candidateFeedbackDisliked.
  ///
  /// In uz, this message translates to:
  /// **'Fikringiz saqlandi — bunday kombinatsiyani kamroq tavsiya qilamiz.'**
  String get candidateFeedbackDisliked;

  /// No description provided for @candidateSaveAgainTitle.
  ///
  /// In uz, this message translates to:
  /// **'Yana saqlaysizmi?'**
  String get candidateSaveAgainTitle;

  /// No description provided for @candidateSaveAgainMessage.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi saqlash serverda bajarilgan bo‘lishi mumkin. Yana saqlash ikkinchi nusxani yaratishi mumkin.'**
  String get candidateSaveAgainMessage;

  /// No description provided for @onboardingStepOf.
  ///
  /// In uz, this message translates to:
  /// **'Qadam {n} / {total}'**
  String onboardingStepOf(int n, int total);

  /// No description provided for @onboardingStep.
  ///
  /// In uz, this message translates to:
  /// **'Qadam'**
  String get onboardingStep;

  /// No description provided for @onboardingSkipAll.
  ///
  /// In uz, this message translates to:
  /// **'O‘tkazib yuborish'**
  String get onboardingSkipAll;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Shaxsiy stilistingizga xush kelibsiz'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeBody.
  ///
  /// In uz, this message translates to:
  /// **'Bir necha savol — tavsiyalar sizning didingizga mos bo‘ladi. Har bir qadamni o‘tkazib yuborish mumkin.'**
  String get onboardingWelcomeBody;

  /// No description provided for @onboardingStyleTitle.
  ///
  /// In uz, this message translates to:
  /// **'Uslubingiz'**
  String get onboardingStyleTitle;

  /// No description provided for @onboardingStyleBody.
  ///
  /// In uz, this message translates to:
  /// **'Qaysi uslublar sizga yoqadi va qaysilari yoqmaydi?'**
  String get onboardingStyleBody;

  /// No description provided for @onboardingForYouTitle.
  ///
  /// In uz, this message translates to:
  /// **'Siz uchun'**
  String get onboardingForYouTitle;

  /// No description provided for @onboardingForYouBody.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlar qaysi yo‘nalishda tanlansin va qanday o‘lchamda yoqadi?'**
  String get onboardingForYouBody;

  /// No description provided for @onboardingDirection.
  ///
  /// In uz, this message translates to:
  /// **'Yo‘nalish'**
  String get onboardingDirection;

  /// No description provided for @onboardingFit.
  ///
  /// In uz, this message translates to:
  /// **'Bichim'**
  String get onboardingFit;

  /// The no-break space keeps "20 ta)." together on its line.
  ///
  /// In uz, this message translates to:
  /// **'Sevimli ranglaringizni va kiymaydigan ranglaringizni belgilang (har biridan ko‘pi bilan {max} ta).'**
  String onboardingColorsBody(int max);

  /// No description provided for @onboardingColorsNote.
  ///
  /// In uz, this message translates to:
  /// **'Selfi orqali rang tahlili keyinroq Profil bo‘limida bo‘ladi.'**
  String get onboardingColorsNote;

  /// No description provided for @onboardingDoneTitle.
  ///
  /// In uz, this message translates to:
  /// **'Hammasi tayyor'**
  String get onboardingDoneTitle;

  /// No description provided for @onboardingDoneSkipped.
  ///
  /// In uz, this message translates to:
  /// **'Afzalliklarni keyinroq Profil bo‘limida belgilashingiz mumkin.'**
  String get onboardingDoneSkipped;

  /// No description provided for @onboardingDoneSaved.
  ///
  /// In uz, this message translates to:
  /// **'Tanlovlaringiz saqlanadi va tavsiyalarda hisobga olinadi.'**
  String get onboardingDoneSaved;

  /// No description provided for @onboardingStart.
  ///
  /// In uz, this message translates to:
  /// **'Boshlash'**
  String get onboardingStart;

  /// No description provided for @onboardingFirstItem.
  ///
  /// In uz, this message translates to:
  /// **'Birinchi kiyimni qo‘shish'**
  String get onboardingFirstItem;

  /// No description provided for @onboardingBegin.
  ///
  /// In uz, this message translates to:
  /// **'Boshladik'**
  String get onboardingBegin;

  /// No description provided for @onboardingSkipStep.
  ///
  /// In uz, this message translates to:
  /// **'Bu qadamni o‘tkazish'**
  String get onboardingSkipStep;

  /// No description provided for @outfitDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Obraz o‘chirildi'**
  String get outfitDeleted;

  /// No description provided for @outfitGone.
  ///
  /// In uz, this message translates to:
  /// **'Obraz topilmadi — u o‘chirilgan.'**
  String get outfitGone;

  /// No description provided for @outfitTitle.
  ///
  /// In uz, this message translates to:
  /// **'Obraz'**
  String get outfitTitle;

  /// No description provided for @outfitRename.
  ///
  /// In uz, this message translates to:
  /// **'Nomlash'**
  String get outfitRename;

  /// No description provided for @outfitShare.
  ///
  /// In uz, this message translates to:
  /// **'Ulashish'**
  String get outfitShare;

  /// No description provided for @outfitDeleteTitle.
  ///
  /// In uz, this message translates to:
  /// **'Obrazni o‘chirasizmi?'**
  String get outfitDeleteTitle;

  /// No description provided for @outfitDeleteMessage.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlaringiz garderobda qoladi; faqat shu obraz o‘chadi.'**
  String get outfitDeleteMessage;

  /// No description provided for @outfitWornToday.
  ///
  /// In uz, this message translates to:
  /// **'Bugun kiyildi'**
  String get outfitWornToday;

  /// No description provided for @outfitWearToday.
  ///
  /// In uz, this message translates to:
  /// **'Bugun kiydim'**
  String get outfitWearToday;

  /// No description provided for @outfitWornTodayRemove.
  ///
  /// In uz, this message translates to:
  /// **'Bugun kiyildi. Belgini olib tashlash'**
  String get outfitWornTodayRemove;

  /// No description provided for @outfitMarkRemoved.
  ///
  /// In uz, this message translates to:
  /// **'Belgi olib tashlandi'**
  String get outfitMarkRemoved;

  /// No description provided for @outfitMarkedWorn.
  ///
  /// In uz, this message translates to:
  /// **'Bugun kiyildi deb belgilandi'**
  String get outfitMarkedWorn;

  /// No description provided for @outfitUnsave.
  ///
  /// In uz, this message translates to:
  /// **'Saqlanganlardan olish'**
  String get outfitUnsave;

  /// No description provided for @outfitUnnamed.
  ///
  /// In uz, this message translates to:
  /// **'Nomsiz obraz'**
  String get outfitUnnamed;

  /// No description provided for @outfitClothesGone.
  ///
  /// In uz, this message translates to:
  /// **'Bu obrazdagi kiyimlar garderobdan o‘chirilgan.'**
  String get outfitClothesGone;

  /// No description provided for @outfitNameLabel.
  ///
  /// In uz, this message translates to:
  /// **'Obraz nomi'**
  String get outfitNameLabel;

  /// No description provided for @outfitNameHint.
  ///
  /// In uz, this message translates to:
  /// **'Masalan: Juma kuni ofis'**
  String get outfitNameHint;

  /// No description provided for @commonCancel.
  ///
  /// In uz, this message translates to:
  /// **'Bekor qilish'**
  String get commonCancel;

  /// The calendar's weekday heads, Monday first, separated by spaces.
  ///
  /// In uz, this message translates to:
  /// **'Du Se Ch Pa Ju Sh Ya'**
  String get calendarWeekdays;

  /// No description provided for @calendarHint.
  ///
  /// In uz, this message translates to:
  /// **'Kunni bosing: obraz rejalashtiring yoki kiyganingizni belgilang.'**
  String get calendarHint;

  /// No description provided for @calendarPrevious.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi oy'**
  String get calendarPrevious;

  /// No description provided for @calendarNext.
  ///
  /// In uz, this message translates to:
  /// **'Keyingi oy'**
  String get calendarNext;

  /// No description provided for @calendarWore.
  ///
  /// In uz, this message translates to:
  /// **'Kiydim'**
  String get calendarWore;

  /// No description provided for @calendarReplace.
  ///
  /// In uz, this message translates to:
  /// **'Almashtirish'**
  String get calendarReplace;

  /// No description provided for @calendarRemove.
  ///
  /// In uz, this message translates to:
  /// **'Olib tashlash'**
  String get calendarRemove;

  /// No description provided for @calendarPastHint.
  ///
  /// In uz, this message translates to:
  /// **'Shu kuni nima kiygan edingiz? Tanlagan obrazingiz kiyilgan deb belgilanadi.'**
  String get calendarPastHint;

  /// No description provided for @calendarFutureHint.
  ///
  /// In uz, this message translates to:
  /// **'Shu kunga saqlangan obrazlaringizdan birini qo‘ying.'**
  String get calendarFutureHint;

  /// No description provided for @calendarChoose.
  ///
  /// In uz, this message translates to:
  /// **'Obraz tanlash'**
  String get calendarChoose;

  /// No description provided for @calendarTooOld.
  ///
  /// In uz, this message translates to:
  /// **'O‘tgan 30 kundan oldingi kunlarni faqat ko‘rish mumkin.'**
  String get calendarTooOld;

  /// No description provided for @calendarTooFar.
  ///
  /// In uz, this message translates to:
  /// **'Obrazni 60 kungacha oldindan rejalashtirish mumkin.'**
  String get calendarTooFar;

  /// No description provided for @calendarToday.
  ///
  /// In uz, this message translates to:
  /// **'Bugun, {date}'**
  String calendarToday(String date);

  /// No description provided for @calendarWorn.
  ///
  /// In uz, this message translates to:
  /// **'Kiyildi'**
  String get calendarWorn;

  /// No description provided for @calendarSaved.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangan obrazlar'**
  String get calendarSaved;

  /// No description provided for @calendarNoSaved.
  ///
  /// In uz, this message translates to:
  /// **'Avval obrazni saqlang: Tavsiya bo‘limida yoqqan obrazingizni saqlang, keyin uni kunga qo‘yasiz.'**
  String get calendarNoSaved;

  /// No description provided for @calendarToSuggestions.
  ///
  /// In uz, this message translates to:
  /// **'Tavsiyaga o‘tish'**
  String get calendarToSuggestions;

  /// No description provided for @calendarPastPickNote.
  ///
  /// In uz, this message translates to:
  /// **'Tanlagan obrazingiz kiyilgan deb belgilanadi.'**
  String get calendarPastPickNote;

  /// No description provided for @wardrobeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Garderob'**
  String get wardrobeTitle;

  /// No description provided for @wardrobeMine.
  ///
  /// In uz, this message translates to:
  /// **'Garderobim'**
  String get wardrobeMine;

  /// No description provided for @wardrobeCount.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{{shown} ta kiyim}}'**
  String wardrobeCount(int count, String shown);

  /// No description provided for @wardrobeAdd.
  ///
  /// In uz, this message translates to:
  /// **'Qo‘shish'**
  String get wardrobeAdd;

  /// No description provided for @wardrobeAddItem.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim qo‘shish'**
  String get wardrobeAddItem;

  /// No description provided for @wardrobeCheck.
  ///
  /// In uz, this message translates to:
  /// **'Tekshiring'**
  String get wardrobeCheck;

  /// No description provided for @wardrobeAnalysisFailed.
  ///
  /// In uz, this message translates to:
  /// **'Tahlil qilinmadi'**
  String get wardrobeAnalysisFailed;

  /// No description provided for @wardrobeAnalysing.
  ///
  /// In uz, this message translates to:
  /// **'Tahlil qilinmoqda…'**
  String get wardrobeAnalysing;

  /// No description provided for @wardrobePhotoDeleteTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni o‘chirasizmi?'**
  String get wardrobePhotoDeleteTitle;

  /// No description provided for @wardrobePhotoDeleteMessage.
  ///
  /// In uz, this message translates to:
  /// **'Rasm garderobga qo‘shilmaydi va butunlay o‘chiriladi.'**
  String get wardrobePhotoDeleteMessage;

  /// No description provided for @wardrobePhotoDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Rasm o‘chirildi'**
  String get wardrobePhotoDeleted;

  /// No description provided for @wardrobePhotoDelete.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni o‘chirish'**
  String get wardrobePhotoDelete;

  /// No description provided for @wardrobeNotAdded.
  ///
  /// In uz, this message translates to:
  /// **'Rasm garderobga qo‘shilmadi. {reason}'**
  String wardrobeNotAdded(String reason);

  /// No description provided for @wardrobeRetake.
  ///
  /// In uz, this message translates to:
  /// **'Qaytadan suratga olish'**
  String get wardrobeRetake;

  /// No description provided for @wardrobeEmpty.
  ///
  /// In uz, this message translates to:
  /// **'Garderob bo‘sh'**
  String get wardrobeEmpty;

  /// No description provided for @wardrobeEmptyCategory.
  ///
  /// In uz, this message translates to:
  /// **'Bu toifada kiyim yo‘q'**
  String get wardrobeEmptyCategory;

  /// No description provided for @wardrobeEmptyBody.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimingizni suratga oling — Lookly uni tahlil qilib, garderobingizga qo‘shadi.'**
  String get wardrobeEmptyBody;

  /// No description provided for @wardrobeLoading.
  ///
  /// In uz, this message translates to:
  /// **'Yuklanmoqda'**
  String get wardrobeLoading;

  /// No description provided for @wardrobeInterrupted.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi yuklash yakunlanmay qoldi. Garderob yangilandi: kiyim ro‘yxatda bo‘lmasa, o‘sha rasmni qayta qo‘shing — takror qo‘shilmaydi.'**
  String get wardrobeInterrupted;

  /// No description provided for @wardrobeReAdd.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni qayta qo‘shish'**
  String get wardrobeReAdd;

  /// No description provided for @addPhotoTitle.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimni suratga oling'**
  String get addPhotoTitle;

  /// No description provided for @addPhotoBody.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimni yorug‘ joyda, tekis fonda bitta o‘zini suratga oling. Lookly turini, rangini va materialini aniqlaydi.'**
  String get addPhotoBody;

  /// No description provided for @addCamera.
  ///
  /// In uz, this message translates to:
  /// **'Kamera'**
  String get addCamera;

  /// No description provided for @addGallery.
  ///
  /// In uz, this message translates to:
  /// **'Galereyadan tanlash'**
  String get addGallery;

  /// No description provided for @addPrivacyExif.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuv va boshqa yashirin ma’lumotlar rasmdan olib tashlanadi.'**
  String get addPrivacyExif;

  /// No description provided for @addPrivacyAi.
  ///
  /// In uz, this message translates to:
  /// **'Rasm tahlil uchun tashqi AI xizmatiga yuborilishi mumkin.'**
  String get addPrivacyAi;

  /// No description provided for @addChosenCutout.
  ///
  /// In uz, this message translates to:
  /// **'Tanlangan rasm, foni olib tashlangan'**
  String get addChosenCutout;

  /// No description provided for @addChosen.
  ///
  /// In uz, this message translates to:
  /// **'Tanlangan rasm'**
  String get addChosen;

  /// No description provided for @addRemoveBackground.
  ///
  /// In uz, this message translates to:
  /// **'Fonni olib tashlash'**
  String get addRemoveBackground;

  /// No description provided for @addOnDevice.
  ///
  /// In uz, this message translates to:
  /// **'Telefonning o‘zida bajariladi: rasm faqat yuklaganingizda yuboriladi.'**
  String get addOnDevice;

  /// No description provided for @addUploading.
  ///
  /// In uz, this message translates to:
  /// **'Yuklanmoqda…'**
  String get addUploading;

  /// No description provided for @addSaving.
  ///
  /// In uz, this message translates to:
  /// **'Saqlanmoqda…'**
  String get addSaving;

  /// No description provided for @addOtherPhoto.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa rasm tanlash'**
  String get addOtherPhoto;

  /// No description provided for @addResumed.
  ///
  /// In uz, this message translates to:
  /// **'Bu rasm avval yuklanayotgan edi — takror qo‘shilmasligi ta’minlanadi.'**
  String get addResumed;

  /// No description provided for @addUpload.
  ///
  /// In uz, this message translates to:
  /// **'Yuklash'**
  String get addUpload;

  /// No description provided for @addBackToWardrobe.
  ///
  /// In uz, this message translates to:
  /// **'Garderobga qaytish'**
  String get addBackToWardrobe;

  /// No description provided for @homeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Bugun'**
  String get homeTitle;

  /// No description provided for @homeMorning.
  ///
  /// In uz, this message translates to:
  /// **'Xayrli tong'**
  String get homeMorning;

  /// No description provided for @homeAfternoon.
  ///
  /// In uz, this message translates to:
  /// **'Xayrli kun'**
  String get homeAfternoon;

  /// No description provided for @homeEvening.
  ///
  /// In uz, this message translates to:
  /// **'Xayrli kech'**
  String get homeEvening;

  /// No description provided for @homeNight.
  ///
  /// In uz, this message translates to:
  /// **'Xayrli tun'**
  String get homeNight;

  /// No description provided for @homeAddClothesLine.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlaringizni qo‘shing — obrazlar shulardan tuziladi.'**
  String get homeAddClothesLine;

  /// No description provided for @homeOutfitFailedLine.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi obraz tayyorlanmadi. Obrazlar bo‘limida qayta urinib ko‘ring.'**
  String get homeOutfitFailedLine;

  /// No description provided for @homeOutfitLine.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingizdagi kiyimlardan ob-havo va vaziyatga mos obrazlar.'**
  String get homeOutfitLine;

  /// No description provided for @homeOutfitPreparing.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi obraz tayyorlanmoqda'**
  String get homeOutfitPreparing;

  /// No description provided for @homeSeeOutfit.
  ///
  /// In uz, this message translates to:
  /// **'Obrazni ko‘rish'**
  String get homeSeeOutfit;

  /// No description provided for @homeWhatToWear.
  ///
  /// In uz, this message translates to:
  /// **'Bugun nima kiyamiz?'**
  String get homeWhatToWear;

  /// No description provided for @homeCity.
  ///
  /// In uz, this message translates to:
  /// **'Shahar'**
  String get homeCity;

  /// No description provided for @weatherYourLocation.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuvingiz'**
  String get weatherYourLocation;

  /// No description provided for @homeStale.
  ///
  /// In uz, this message translates to:
  /// **'Eskirgan ma’lumot'**
  String get homeStale;

  /// No description provided for @homeWardrobeFailed.
  ///
  /// In uz, this message translates to:
  /// **'Garderob yuklanmadi.'**
  String get homeWardrobeFailed;

  /// No description provided for @homeAskStylist.
  ///
  /// In uz, this message translates to:
  /// **'Stilistdan so‘rang'**
  String get homeAskStylist;

  /// No description provided for @weatherDetails.
  ///
  /// In uz, this message translates to:
  /// **'Sezilishi {feels} · Yog‘in {rain}%'**
  String weatherDetails(String feels, int rain);

  /// No description provided for @weatherDetailsSpoken.
  ///
  /// In uz, this message translates to:
  /// **'Sezilishi {feels}, yog‘in {rain} foiz'**
  String weatherDetailsSpoken(String feels, int rain);

  /// No description provided for @weatherStale.
  ///
  /// In uz, this message translates to:
  /// **'Eskirgan ma’lumot ({time})'**
  String weatherStale(String time);

  /// No description provided for @weatherLocating.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuv aniqlanmoqda…'**
  String get weatherLocating;

  /// No description provided for @weatherLoading.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo yuklanmoqda…'**
  String get weatherLoading;

  /// No description provided for @weatherChangeCity.
  ///
  /// In uz, this message translates to:
  /// **'Shaharni o‘zgartirish'**
  String get weatherChangeCity;

  /// No description provided for @weatherChooseCity.
  ///
  /// In uz, this message translates to:
  /// **'Shaharni tanlash'**
  String get weatherChooseCity;

  /// No description provided for @weatherSee.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havoni ko‘rish'**
  String get weatherSee;

  /// No description provided for @weatherOpenSettings.
  ///
  /// In uz, this message translates to:
  /// **'Sozlamalarni ochish'**
  String get weatherOpenSettings;

  /// No description provided for @weatherRelocate.
  ///
  /// In uz, this message translates to:
  /// **'Qayta aniqlash'**
  String get weatherRelocate;

  /// No description provided for @weatherMyLocation.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuvim'**
  String get weatherMyLocation;

  /// No description provided for @weatherTitle.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo'**
  String get weatherTitle;

  /// No description provided for @weatherDenied.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuvga ruxsat berilmadi. Shaharni tanlang — ob-havo shunga qarab olinadi.'**
  String get weatherDenied;

  /// No description provided for @weatherDeniedForever.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuv ruxsati o‘chirilgan. Sozlamalardan yoqing yoki shaharni tanlang.'**
  String get weatherDeniedForever;

  /// No description provided for @weatherServiceOff.
  ///
  /// In uz, this message translates to:
  /// **'Qurilmada joylashuv xizmati o‘chiq. Uni yoqing yoki shaharni tanlang.'**
  String get weatherServiceOff;

  /// No description provided for @weatherTimeout.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuv aniqlanmadi (vaqt tugadi). Qayta urinib ko‘ring yoki shaharni tanlang.'**
  String get weatherTimeout;

  /// No description provided for @weatherUnavailable.
  ///
  /// In uz, this message translates to:
  /// **'Joylashuv aniqlanmadi. Shaharni tanlang.'**
  String get weatherUnavailable;

  /// No description provided for @weatherFailed.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo yuklanmadi.'**
  String get weatherFailed;

  /// No description provided for @weatherWhy.
  ///
  /// In uz, this message translates to:
  /// **'Obrazlar ob-havoga mos bo‘lishi uchun joylashuvingiz yoki shahringiz kerak. Joylashuv faqat siz ruxsat berganda bir marta olinadi.'**
  String get weatherWhy;

  /// No description provided for @weatherPickCity.
  ///
  /// In uz, this message translates to:
  /// **'Shaharni tanlang'**
  String get weatherPickCity;

  /// No description provided for @outfitsTitle.
  ///
  /// In uz, this message translates to:
  /// **'Obrazlar'**
  String get outfitsTitle;

  /// No description provided for @outfitsTabSuggest.
  ///
  /// In uz, this message translates to:
  /// **'Tavsiya'**
  String get outfitsTabSuggest;

  /// No description provided for @outfitsTabSaved.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangan'**
  String get outfitsTabSaved;

  /// No description provided for @outfitsTabRecent.
  ///
  /// In uz, this message translates to:
  /// **'So‘nggi'**
  String get outfitsTabRecent;

  /// No description provided for @outfitsTabCalendar.
  ///
  /// In uz, this message translates to:
  /// **'Kalendar'**
  String get outfitsTabCalendar;

  /// No description provided for @outfitsChosenAnnounce.
  ///
  /// In uz, this message translates to:
  /// **'Stilist {index}-variantni tanladi'**
  String outfitsChosenAnnounce(int index);

  /// No description provided for @outfitsWhere.
  ///
  /// In uz, this message translates to:
  /// **'Qayerga?'**
  String get outfitsWhere;

  /// No description provided for @outfitsOffline.
  ///
  /// In uz, this message translates to:
  /// **'Internet aloqasi yo‘q. Ulanib, qayta urinib ko‘ring.'**
  String get outfitsOffline;

  /// No description provided for @outfitsFailed.
  ///
  /// In uz, this message translates to:
  /// **'Obraz tanlab bo‘lmadi. Qayta urinib ko‘ring.'**
  String get outfitsFailed;

  /// No description provided for @outfitsChoosing.
  ///
  /// In uz, this message translates to:
  /// **'Obrazlar tanlanmoqda'**
  String get outfitsChoosing;

  /// No description provided for @outfitsNoWeather.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo hisobga olinmadi'**
  String get outfitsNoWeather;

  /// No description provided for @outfitsNoneFound.
  ///
  /// In uz, this message translates to:
  /// **'Hozircha mos obraz topilmadi.'**
  String get outfitsNoneFound;

  /// No description provided for @outfitsNoneWithItem.
  ///
  /// In uz, this message translates to:
  /// **'Bu kiyim bilan obraz chiqmadi'**
  String get outfitsNoneWithItem;

  /// No description provided for @outfitsNoSaved.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangan obrazlar yo‘q'**
  String get outfitsNoSaved;

  /// No description provided for @outfitsNone.
  ///
  /// In uz, this message translates to:
  /// **'Hali obraz yo‘q'**
  String get outfitsNone;

  /// No description provided for @outfitsEmptyBody.
  ///
  /// In uz, this message translates to:
  /// **'Tavsiya bo‘limida obraz tanlang va yoqqanini saqlang.'**
  String get outfitsEmptyBody;

  /// No description provided for @outfitsSavedBadge.
  ///
  /// In uz, this message translates to:
  /// **'Saqlangan'**
  String get outfitsSavedBadge;

  /// No description provided for @occasionWork.
  ///
  /// In uz, this message translates to:
  /// **'Ish'**
  String get occasionWork;

  /// No description provided for @occasionWedding.
  ///
  /// In uz, this message translates to:
  /// **'To‘y'**
  String get occasionWedding;

  /// No description provided for @occasionDate.
  ///
  /// In uz, this message translates to:
  /// **'Uchrashuv'**
  String get occasionDate;

  /// No description provided for @occasionTravel.
  ///
  /// In uz, this message translates to:
  /// **'Sayohat'**
  String get occasionTravel;

  /// No description provided for @occasionCasual.
  ///
  /// In uz, this message translates to:
  /// **'Kundalik'**
  String get occasionCasual;

  /// No description provided for @occasionOther.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa'**
  String get occasionOther;

  /// No description provided for @roleTop.
  ///
  /// In uz, this message translates to:
  /// **'Ustki qism'**
  String get roleTop;

  /// No description provided for @roleBottom.
  ///
  /// In uz, this message translates to:
  /// **'Pastki qism'**
  String get roleBottom;

  /// No description provided for @roleShoes.
  ///
  /// In uz, this message translates to:
  /// **'Poyabzal'**
  String get roleShoes;

  /// No description provided for @roleAccessory.
  ///
  /// In uz, this message translates to:
  /// **'Aksessuar'**
  String get roleAccessory;

  /// No description provided for @roleDress.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylak'**
  String get roleDress;

  /// No description provided for @roleOuterwear.
  ///
  /// In uz, this message translates to:
  /// **'Ustki kiyim'**
  String get roleOuterwear;

  /// No description provided for @roleFootwear.
  ///
  /// In uz, this message translates to:
  /// **'Poyabzal'**
  String get roleFootwear;

  /// No description provided for @conditionClear.
  ///
  /// In uz, this message translates to:
  /// **'Ochiq osmon'**
  String get conditionClear;

  /// No description provided for @conditionPartlyCloudy.
  ///
  /// In uz, this message translates to:
  /// **'Qisman bulutli'**
  String get conditionPartlyCloudy;

  /// No description provided for @conditionCloudy.
  ///
  /// In uz, this message translates to:
  /// **'Bulutli'**
  String get conditionCloudy;

  /// No description provided for @conditionRain.
  ///
  /// In uz, this message translates to:
  /// **'Yomg‘ir'**
  String get conditionRain;

  /// No description provided for @conditionThunderstorm.
  ///
  /// In uz, this message translates to:
  /// **'Momaqaldiroq'**
  String get conditionThunderstorm;

  /// No description provided for @conditionSnow.
  ///
  /// In uz, this message translates to:
  /// **'Qor'**
  String get conditionSnow;

  /// No description provided for @conditionFog.
  ///
  /// In uz, this message translates to:
  /// **'Tuman'**
  String get conditionFog;

  /// No description provided for @conditionShortClear.
  ///
  /// In uz, this message translates to:
  /// **'Ochiq'**
  String get conditionShortClear;

  /// No description provided for @seasonSpring.
  ///
  /// In uz, this message translates to:
  /// **'Bahor'**
  String get seasonSpring;

  /// No description provided for @seasonSummer.
  ///
  /// In uz, this message translates to:
  /// **'Yoz'**
  String get seasonSummer;

  /// No description provided for @seasonAutumn.
  ///
  /// In uz, this message translates to:
  /// **'Kuz'**
  String get seasonAutumn;

  /// No description provided for @seasonWinter.
  ///
  /// In uz, this message translates to:
  /// **'Qish'**
  String get seasonWinter;

  /// No description provided for @undertoneWarm.
  ///
  /// In uz, this message translates to:
  /// **'Iliq'**
  String get undertoneWarm;

  /// No description provided for @undertoneNeutralWarm.
  ///
  /// In uz, this message translates to:
  /// **'Neytral-iliq'**
  String get undertoneNeutralWarm;

  /// No description provided for @undertoneNeutral.
  ///
  /// In uz, this message translates to:
  /// **'Neytral'**
  String get undertoneNeutral;

  /// No description provided for @undertoneNeutralCool.
  ///
  /// In uz, this message translates to:
  /// **'Neytral-sovuq'**
  String get undertoneNeutralCool;

  /// No description provided for @undertoneCool.
  ///
  /// In uz, this message translates to:
  /// **'Sovuq'**
  String get undertoneCool;

  /// No description provided for @undertoneUnknown.
  ///
  /// In uz, this message translates to:
  /// **'aniqlanmadi'**
  String get undertoneUnknown;

  /// No description provided for @contrastLow.
  ///
  /// In uz, this message translates to:
  /// **'Past'**
  String get contrastLow;

  /// No description provided for @contrastMedium.
  ///
  /// In uz, this message translates to:
  /// **'O‘rta'**
  String get contrastMedium;

  /// No description provided for @contrastHigh.
  ///
  /// In uz, this message translates to:
  /// **'Yuqori'**
  String get contrastHigh;

  /// No description provided for @skinToneLight.
  ///
  /// In uz, this message translates to:
  /// **'Och'**
  String get skinToneLight;

  /// No description provided for @skinToneMedium.
  ///
  /// In uz, this message translates to:
  /// **'O‘rta'**
  String get skinToneMedium;

  /// No description provided for @skinToneTan.
  ///
  /// In uz, this message translates to:
  /// **'Qoramtir'**
  String get skinToneTan;

  /// No description provided for @skinToneDeep.
  ///
  /// In uz, this message translates to:
  /// **'To‘q'**
  String get skinToneDeep;

  /// No description provided for @seasonUnknown.
  ///
  /// In uz, this message translates to:
  /// **'aniqlanmadi'**
  String get seasonUnknown;

  /// No description provided for @tempSpokenMinus.
  ///
  /// In uz, this message translates to:
  /// **'minus {degrees} daraja'**
  String tempSpokenMinus(int degrees);

  /// No description provided for @tempSpoken.
  ///
  /// In uz, this message translates to:
  /// **'{degrees} daraja'**
  String tempSpoken(int degrees);

  /// No description provided for @statsEmptyTitle.
  ///
  /// In uz, this message translates to:
  /// **'Garderob hali bo‘sh'**
  String get statsEmptyTitle;

  /// No description provided for @statsEmptyMessage.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim qo‘shing: statistika va balans bahosi shu yerda chiqadi.'**
  String get statsEmptyMessage;

  /// No description provided for @statsFailed.
  ///
  /// In uz, this message translates to:
  /// **'Statistikani yuklab bo‘lmadi. Qayta urinib ko‘ring.'**
  String get statsFailed;

  /// No description provided for @statsBalance.
  ///
  /// In uz, this message translates to:
  /// **'Garderob balansi'**
  String get statsBalance;

  /// No description provided for @statsBalanceScore.
  ///
  /// In uz, this message translates to:
  /// **'Balans bahosi {score} / 100'**
  String statsBalanceScore(int score);

  /// No description provided for @statsNeedItems.
  ///
  /// In uz, this message translates to:
  /// **'Baho uchun kamida {count} ta kiyim qo‘shing'**
  String statsNeedItems(int count);

  /// No description provided for @statsItems.
  ///
  /// In uz, this message translates to:
  /// **'{count} ta kiyim'**
  String statsItems(int count);

  /// No description provided for @statsSavedOutfits.
  ///
  /// In uz, this message translates to:
  /// **'{count} ta saqlangan obraz'**
  String statsSavedOutfits(int count);

  /// No description provided for @statsKeyKinds.
  ///
  /// In uz, this message translates to:
  /// **'Asosiy turlar'**
  String get statsKeyKinds;

  /// No description provided for @statsSeasons.
  ///
  /// In uz, this message translates to:
  /// **'Mavsumlar'**
  String get statsSeasons;

  /// No description provided for @statsBaseColors.
  ///
  /// In uz, this message translates to:
  /// **'Bazaviy ranglar'**
  String get statsBaseColors;

  /// No description provided for @statsTopsBottoms.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylak va shim nisbati'**
  String get statsTopsBottoms;

  /// No description provided for @statsBreakdown.
  ///
  /// In uz, this message translates to:
  /// **'Baho tarkibi'**
  String get statsBreakdown;

  /// No description provided for @statsTips.
  ///
  /// In uz, this message translates to:
  /// **'Maslahatlar'**
  String get statsTips;

  /// No description provided for @statsNow.
  ///
  /// In uz, this message translates to:
  /// **'Hozir: {season}'**
  String statsNow(String season);

  /// No description provided for @statsKinds.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim turlari'**
  String get statsKinds;

  /// No description provided for @statsColorCount.
  ///
  /// In uz, this message translates to:
  /// **'{color}: {count} ta'**
  String statsColorCount(String color, int count);

  /// No description provided for @statsLevelExcellent.
  ///
  /// In uz, this message translates to:
  /// **'A’lo'**
  String get statsLevelExcellent;

  /// No description provided for @statsLevelGood.
  ///
  /// In uz, this message translates to:
  /// **'Yaxshi'**
  String get statsLevelGood;

  /// No description provided for @statsLevelFair.
  ///
  /// In uz, this message translates to:
  /// **'O‘rtacha'**
  String get statsLevelFair;

  /// No description provided for @statsLevelLow.
  ///
  /// In uz, this message translates to:
  /// **'Kam'**
  String get statsLevelLow;

  /// No description provided for @statsKindTop.
  ///
  /// In uz, this message translates to:
  /// **'ko‘ylak yoki futbolka'**
  String get statsKindTop;

  /// No description provided for @statsKindBottom.
  ///
  /// In uz, this message translates to:
  /// **'shim'**
  String get statsKindBottom;

  /// No description provided for @statsKindShoes.
  ///
  /// In uz, this message translates to:
  /// **'poyabzal'**
  String get statsKindShoes;

  /// No description provided for @statsKindOuterwear.
  ///
  /// In uz, this message translates to:
  /// **'kurtka yoki palto'**
  String get statsKindOuterwear;

  /// No description provided for @statsTipAddKind.
  ///
  /// In uz, this message translates to:
  /// **'{kinds} qo‘shing'**
  String statsTipAddKind(String kinds);

  /// No description provided for @statsTipSeasonGap.
  ///
  /// In uz, this message translates to:
  /// **'{season} uchun yetishmayapti: {kinds}'**
  String statsTipSeasonGap(String season, String kinds);

  /// No description provided for @statsTipFewBase.
  ///
  /// In uz, this message translates to:
  /// **'Oq, qora, kulrang yoki bej kiyim qo‘shing: ular boshqa ranglar bilan oson mos tushadi'**
  String get statsTipFewBase;

  /// No description provided for @statsTipManyBase.
  ///
  /// In uz, this message translates to:
  /// **'Bir-ikkita yorqin rangli kiyim qo‘shing: obrazlar jonliroq chiqadi'**
  String get statsTipManyBase;

  /// No description provided for @statsTipManyTops.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘ylaklar shimlardan ancha ko‘p: yana bir-ikkita shim qo‘shing'**
  String get statsTipManyTops;

  /// No description provided for @statsTipManyBottoms.
  ///
  /// In uz, this message translates to:
  /// **'Shimlar ko‘ylaklardan ko‘p: yana ko‘ylak yoki futbolka qo‘shing'**
  String get statsTipManyBottoms;

  /// No description provided for @statsSeasonReady.
  ///
  /// In uz, this message translates to:
  /// **'{season} uchun asosiy kiyimlar bor'**
  String statsSeasonReady(String season);

  /// No description provided for @statsSeasonMissing.
  ///
  /// In uz, this message translates to:
  /// **'Yetishmayapti: {kinds}'**
  String statsSeasonMissing(String kinds);

  /// No description provided for @statsFitting.
  ///
  /// In uz, this message translates to:
  /// **'{count} ta kiyim {season} mos'**
  String statsFitting(int count, String season);

  /// The season after "{count} ta kiyim … mos" (statsFitting).
  ///
  /// In uz, this message translates to:
  /// **'bahorga'**
  String get seasonForSpring;

  /// No description provided for @seasonForSummer.
  ///
  /// In uz, this message translates to:
  /// **'yozga'**
  String get seasonForSummer;

  /// No description provided for @seasonForAutumn.
  ///
  /// In uz, this message translates to:
  /// **'kuzga'**
  String get seasonForAutumn;

  /// No description provided for @seasonForWinter.
  ///
  /// In uz, this message translates to:
  /// **'qishga'**
  String get seasonForWinter;

  /// No description provided for @deleteLostProfile.
  ///
  /// In uz, this message translates to:
  /// **'Profil ma’lumotlaringiz'**
  String get deleteLostProfile;

  /// No description provided for @deleteLostPreferences.
  ///
  /// In uz, this message translates to:
  /// **'Afzalliklaringiz'**
  String get deleteLostPreferences;

  /// No description provided for @deleteLostWardrobe.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingiz'**
  String get deleteLostWardrobe;

  /// No description provided for @deleteLostPhotos.
  ///
  /// In uz, this message translates to:
  /// **'Garderobdagi barcha rasmlar'**
  String get deleteLostPhotos;

  /// No description provided for @deleteLostOutfits.
  ///
  /// In uz, this message translates to:
  /// **'Barcha obrazlaringiz'**
  String get deleteLostOutfits;

  /// No description provided for @deleteLostChats.
  ///
  /// In uz, this message translates to:
  /// **'Stilist bilan barcha suhbatlar'**
  String get deleteLostChats;

  /// No description provided for @deleteLostColor.
  ///
  /// In uz, this message translates to:
  /// **'Rang profilingiz'**
  String get deleteLostColor;

  /// No description provided for @deleteLostSessions.
  ///
  /// In uz, this message translates to:
  /// **'Barcha qurilmalardagi sessiyalar'**
  String get deleteLostSessions;

  /// No description provided for @deleteIrreversible.
  ///
  /// In uz, this message translates to:
  /// **'Bu amalni qaytarib bo‘lmaydi'**
  String get deleteIrreversible;

  /// No description provided for @deleteUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Javob kelmadi: hisob o‘chirildimi — noma’lum. “Tekshirish” so‘rovni yana yuboradi; hisob allaqachon o‘chgan bo‘lsa, buni tasdiqlaydi.'**
  String get deleteUnknown;

  /// No description provided for @deleteCheck.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirish'**
  String get deleteCheck;

  /// No description provided for @deleteListLead.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingiz darhol va butunlay o‘chiriladi:'**
  String get deleteListLead;

  /// Above the confirmation field; word is the word to type in quotation marks (quoted), shown in bold.
  ///
  /// In uz, this message translates to:
  /// **'Tasdiqlash uchun {word} deb yozing:'**
  String deleteTypePrompt(String word);

  /// A word in the language's quotation marks.
  ///
  /// In uz, this message translates to:
  /// **'“{text}”'**
  String quoted(String text);

  /// No description provided for @deleteTypeLabel.
  ///
  /// In uz, this message translates to:
  /// **'Tasdiqlash uchun “{word}” deb yozing'**
  String deleteTypeLabel(String word);

  /// No description provided for @deleteFailed.
  ///
  /// In uz, this message translates to:
  /// **'Hisob o‘chirilmadi.'**
  String get deleteFailed;

  /// No description provided for @deleteForGood.
  ///
  /// In uz, this message translates to:
  /// **'Hisobni butunlay o‘chirish'**
  String get deleteForGood;

  /// What the user types to confirm the deletion, in capitals.
  ///
  /// In uz, this message translates to:
  /// **'O‘CHIRISH'**
  String get deleteConfirmWord;

  /// No description provided for @profileSaved.
  ///
  /// In uz, this message translates to:
  /// **'Profil saqlandi'**
  String get profileSaved;

  /// No description provided for @profileEditListLimit.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘pi bilan {max} ta'**
  String profileEditListLimit(int max);

  /// No description provided for @profileEditName.
  ///
  /// In uz, this message translates to:
  /// **'Ism'**
  String get profileEditName;

  /// No description provided for @profileEditNameEmpty.
  ///
  /// In uz, this message translates to:
  /// **'Ism bo‘sh bo‘lmasin'**
  String get profileEditNameEmpty;

  /// No description provided for @profileEditNameMax.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘pi bilan {max} ta belgi'**
  String profileEditNameMax(int max);

  /// No description provided for @profileEditLikedStyles.
  ///
  /// In uz, this message translates to:
  /// **'Yoqadigan uslublar'**
  String get profileEditLikedStyles;

  /// No description provided for @profileEditDislikedStyles.
  ///
  /// In uz, this message translates to:
  /// **'Yoqmaydigan uslublar'**
  String get profileEditDislikedStyles;

  /// No description provided for @profileEditFavColors.
  ///
  /// In uz, this message translates to:
  /// **'Sevimli ranglar'**
  String get profileEditFavColors;

  /// No description provided for @profileEditDislikedColors.
  ///
  /// In uz, this message translates to:
  /// **'Yoqmaydigan ranglar'**
  String get profileEditDislikedColors;

  /// No description provided for @profileEditNotHere.
  ///
  /// In uz, this message translates to:
  /// **'Jins, bichim va o‘lchamlarni hozircha bu yerda o‘zgartirib bo‘lmaydi.'**
  String get profileEditNotHere;

  /// No description provided for @profileEditChangesKept.
  ///
  /// In uz, this message translates to:
  /// **'{reason} O‘zgarishlaringiz saqlanib qoldi.'**
  String profileEditChangesKept(String reason);

  /// No description provided for @profileEditTitle.
  ///
  /// In uz, this message translates to:
  /// **'Profilni tahrirlash'**
  String get profileEditTitle;

  /// No description provided for @birthTooYoung.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’dan 18 yoshdan boshlab foydalanish mumkin.'**
  String get birthTooYoung;

  /// No description provided for @birthHidden.
  ///
  /// In uz, this message translates to:
  /// **'Boshqalarga ko‘rinmaydi.'**
  String get birthHidden;

  /// No description provided for @birthLabel.
  ///
  /// In uz, this message translates to:
  /// **'Tug‘ilgan sana'**
  String get birthLabel;

  /// No description provided for @birthPick.
  ///
  /// In uz, this message translates to:
  /// **'Tug‘ilgan sanani tanlang'**
  String get birthPick;

  /// No description provided for @birthHelper.
  ///
  /// In uz, this message translates to:
  /// **'Boshqalarga ko‘rinmaydi.'**
  String get birthHelper;

  /// No description provided for @birthNotChosen.
  ///
  /// In uz, this message translates to:
  /// **'Tanlanmagan'**
  String get birthNotChosen;

  /// No description provided for @birthDay.
  ///
  /// In uz, this message translates to:
  /// **'Kun'**
  String get birthDay;

  /// No description provided for @birthMonth.
  ///
  /// In uz, this message translates to:
  /// **'Oy'**
  String get birthMonth;

  /// No description provided for @birthYear.
  ///
  /// In uz, this message translates to:
  /// **'Yil'**
  String get birthYear;

  /// No description provided for @itemDeleteTitle.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimni o‘chirasizmi?'**
  String get itemDeleteTitle;

  /// No description provided for @itemDeleteMessage.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim va uning rasmlari butunlay o‘chiriladi. Buni qaytarib bo‘lmaydi.'**
  String get itemDeleteMessage;

  /// No description provided for @itemDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim o‘chirildi'**
  String get itemDeleted;

  /// No description provided for @itemNotFound.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim topilmadi'**
  String get itemNotFound;

  /// No description provided for @itemNotFoundMessage.
  ///
  /// In uz, this message translates to:
  /// **'U o‘chirilgan bo‘lishi mumkin.'**
  String get itemNotFoundMessage;

  /// No description provided for @itemCorrect.
  ///
  /// In uz, this message translates to:
  /// **'Tuzatish'**
  String get itemCorrect;

  /// No description provided for @itemPhoto.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim surati'**
  String get itemPhoto;

  /// No description provided for @itemCorrected.
  ///
  /// In uz, this message translates to:
  /// **'Siz tuzatgan maydonlar'**
  String get itemCorrected;

  /// No description provided for @cityTashkent.
  ///
  /// In uz, this message translates to:
  /// **'Toshkent'**
  String get cityTashkent;

  /// No description provided for @citySamarkand.
  ///
  /// In uz, this message translates to:
  /// **'Samarqand'**
  String get citySamarkand;

  /// No description provided for @cityBukhara.
  ///
  /// In uz, this message translates to:
  /// **'Buxoro'**
  String get cityBukhara;

  /// No description provided for @cityAndijan.
  ///
  /// In uz, this message translates to:
  /// **'Andijon'**
  String get cityAndijan;

  /// No description provided for @cityNamangan.
  ///
  /// In uz, this message translates to:
  /// **'Namangan'**
  String get cityNamangan;

  /// No description provided for @cityFergana.
  ///
  /// In uz, this message translates to:
  /// **'Farg‘ona'**
  String get cityFergana;

  /// No description provided for @cityNukus.
  ///
  /// In uz, this message translates to:
  /// **'Nukus'**
  String get cityNukus;

  /// No description provided for @cityKarshi.
  ///
  /// In uz, this message translates to:
  /// **'Qarshi'**
  String get cityKarshi;

  /// No description provided for @cityTermez.
  ///
  /// In uz, this message translates to:
  /// **'Termiz'**
  String get cityTermez;

  /// No description provided for @cityJizzakh.
  ///
  /// In uz, this message translates to:
  /// **'Jizzax'**
  String get cityJizzakh;

  /// No description provided for @cityGulistan.
  ///
  /// In uz, this message translates to:
  /// **'Guliston'**
  String get cityGulistan;

  /// No description provided for @cityNavoi.
  ///
  /// In uz, this message translates to:
  /// **'Navoiy'**
  String get cityNavoi;

  /// No description provided for @cityUrgench.
  ///
  /// In uz, this message translates to:
  /// **'Urganch'**
  String get cityUrgench;

  /// No description provided for @stylistTitle.
  ///
  /// In uz, this message translates to:
  /// **'Stilist'**
  String get stylistTitle;

  /// No description provided for @stylistChats.
  ///
  /// In uz, this message translates to:
  /// **'Suhbatlar'**
  String get stylistChats;

  /// No description provided for @stylistTalk.
  ///
  /// In uz, this message translates to:
  /// **'Stilistingiz bilan gaplashing'**
  String get stylistTalk;

  /// No description provided for @stylistExample.
  ///
  /// In uz, this message translates to:
  /// **'Masalan: “Bugun ishga nima kiyay?” yoki “Qora shimga qaysi rang mos?”'**
  String get stylistExample;

  /// No description provided for @stylistStart.
  ///
  /// In uz, this message translates to:
  /// **'Suhbat boshlash'**
  String get stylistStart;

  /// No description provided for @stylistYesterday.
  ///
  /// In uz, this message translates to:
  /// **'Kecha'**
  String get stylistYesterday;

  /// No description provided for @editItemGone.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim topilmadi — u o‘chirilgan.'**
  String get editItemGone;

  /// No description provided for @editSomethingWrong.
  ///
  /// In uz, this message translates to:
  /// **'Nimadir xato ketdi.'**
  String get editSomethingWrong;

  /// No description provided for @editTitle.
  ///
  /// In uz, this message translates to:
  /// **'Xususiyatlarni tuzatish'**
  String get editTitle;

  /// No description provided for @editSubcategoryHint.
  ///
  /// In uz, this message translates to:
  /// **'Toifaga mos turni tanlang'**
  String get editSubcategoryHint;

  /// No description provided for @editColorsHint.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘pi bilan {max} ta, kamida bitta'**
  String editColorsHint(int max);

  /// No description provided for @editAtLeastOne.
  ///
  /// In uz, this message translates to:
  /// **'Kamida bitta'**
  String get editAtLeastOne;

  /// No description provided for @editCheckCount.
  ///
  /// In uz, this message translates to:
  /// **'{count} ta xususiyatni tekshiring'**
  String editCheckCount(int count);

  /// No description provided for @editChanged.
  ///
  /// In uz, this message translates to:
  /// **'o‘zgartirildi'**
  String get editChanged;

  /// No description provided for @reminderEnabled.
  ///
  /// In uz, this message translates to:
  /// **'Ertalabki eslatma yoqildi: har kuni {time} da.'**
  String reminderEnabled(String time);

  /// No description provided for @reminderRefused.
  ///
  /// In uz, this message translates to:
  /// **'Bildirishnomalarga ruxsat berilmadi. Ruxsatni Profil bo‘limidagi \"Sozlamalarni ochish\" orqali berishingiz mumkin.'**
  String get reminderRefused;

  /// No description provided for @reminderAsk.
  ///
  /// In uz, this message translates to:
  /// **'Har kuni ertalab {time} da eslatamizmi?'**
  String reminderAsk(String time);

  /// No description provided for @reminderAskBody.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi obrazingizni yoki obraz tanlashni eslatamiz.'**
  String get reminderAskBody;

  /// No description provided for @reminderLater.
  ///
  /// In uz, this message translates to:
  /// **'Keyinroq'**
  String get reminderLater;

  /// No description provided for @reminderEnable.
  ///
  /// In uz, this message translates to:
  /// **'Yoqish'**
  String get reminderEnable;

  /// No description provided for @reminderMorning.
  ///
  /// In uz, this message translates to:
  /// **'Ertalabki eslatma'**
  String get reminderMorning;

  /// No description provided for @reminderBlocked.
  ///
  /// In uz, this message translates to:
  /// **'Telefon sozlamalarida Lookly bildirishnomalari o‘chirilgan, shuning uchun eslatma kelmaydi. Ularni sozlamalarda yoqing.'**
  String get reminderBlocked;

  /// No description provided for @updateVersion.
  ///
  /// In uz, this message translates to:
  /// **'Versiya {version}'**
  String updateVersion(String version);

  /// No description provided for @updateVersionTo.
  ///
  /// In uz, this message translates to:
  /// **'Versiya {current} → {needed}'**
  String updateVersionTo(String current, String needed);

  /// No description provided for @updateStoreFailed.
  ///
  /// In uz, this message translates to:
  /// **'{store} ochilmadi. Uni o‘zingiz oching va Lookly’ni yangilang.'**
  String updateStoreFailed(String store);

  /// No description provided for @updateTitle.
  ///
  /// In uz, this message translates to:
  /// **'Yangi versiya chiqdi'**
  String get updateTitle;

  /// No description provided for @updateBody.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’dan foydalanishda davom etish uchun ilovani yangilang. Bu bir daqiqa vaqt oladi.'**
  String get updateBody;

  /// No description provided for @updateBodyIos.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’dan foydalanishda davom etish uchun ilovani App Store’da yangilang.'**
  String get updateBodyIos;

  /// No description provided for @updateButton.
  ///
  /// In uz, this message translates to:
  /// **'Yangilash'**
  String get updateButton;

  /// No description provided for @updateReady.
  ///
  /// In uz, this message translates to:
  /// **'Yangi versiya tayyor'**
  String get updateReady;

  /// No description provided for @updateNotes.
  ///
  /// In uz, this message translates to:
  /// **'Lookly’ning yangi versiyasi chiqdi. Yangilash bir daqiqa vaqt oladi.'**
  String get updateNotes;

  /// No description provided for @introPhotoTitle.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlaringizni suratga oling'**
  String get introPhotoTitle;

  /// No description provided for @introPhotoBody.
  ///
  /// In uz, this message translates to:
  /// **'Lookly ularni o‘zi taniydi va garderobingizga qo‘shadi.'**
  String get introPhotoBody;

  /// No description provided for @introOutfitTitle.
  ///
  /// In uz, this message translates to:
  /// **'Har kuni tayyor obraz'**
  String get introOutfitTitle;

  /// No description provided for @introOutfitBody.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo va vaziyatga qarab garderobingizdan obraz tanlaymiz.'**
  String get introOutfitBody;

  /// No description provided for @introStylistBody.
  ///
  /// In uz, this message translates to:
  /// **'Shaxsiy AI stilist savollaringizga garderobingiz asosida javob beradi.'**
  String get introStylistBody;

  /// No description provided for @introNext.
  ///
  /// In uz, this message translates to:
  /// **'Keyingisi'**
  String get introNext;

  /// No description provided for @authEmail.
  ///
  /// In uz, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authSignIn.
  ///
  /// In uz, this message translates to:
  /// **'Kirish'**
  String get authSignIn;

  /// No description provided for @aboutTitle.
  ///
  /// In uz, this message translates to:
  /// **'Ilova haqida'**
  String get aboutTitle;

  /// No description provided for @aboutTagline.
  ///
  /// In uz, this message translates to:
  /// **'Shaxsiy AI stilist'**
  String get aboutTagline;

  /// No description provided for @aboutLegal.
  ///
  /// In uz, this message translates to:
  /// **'Huquqiy'**
  String get aboutLegal;

  /// No description provided for @aboutHelp.
  ///
  /// In uz, this message translates to:
  /// **'Yordam'**
  String get aboutHelp;

  /// No description provided for @aboutHelpFailed.
  ///
  /// In uz, this message translates to:
  /// **'Aloqa ma’lumotlarini yuklab bo‘lmadi. Qayta urinish'**
  String get aboutHelpFailed;

  /// No description provided for @aiReportSent.
  ///
  /// In uz, this message translates to:
  /// **'Shikoyatingiz yuborildi. Rahmat!'**
  String get aiReportSent;

  /// No description provided for @aiReportGone.
  ///
  /// In uz, this message translates to:
  /// **'Bu natija endi mavjud emas yoki yangilangan.'**
  String get aiReportGone;

  /// No description provided for @aiReportTitle.
  ///
  /// In uz, this message translates to:
  /// **'Shikoyat qilish'**
  String get aiReportTitle;

  /// No description provided for @aiReportBody.
  ///
  /// In uz, this message translates to:
  /// **'Nima noto‘g‘ri? Shikoyatingizni jamoamiz ko‘rib chiqadi.'**
  String get aiReportBody;

  /// No description provided for @aiReportNote.
  ///
  /// In uz, this message translates to:
  /// **'Izoh (ixtiyoriy)'**
  String get aiReportNote;

  /// No description provided for @aiReportNoteHint.
  ///
  /// In uz, this message translates to:
  /// **'Qisqacha yozing'**
  String get aiReportNoteHint;

  /// No description provided for @reviewHigh.
  ///
  /// In uz, this message translates to:
  /// **'Yuqori ishonch'**
  String get reviewHigh;

  /// No description provided for @reviewMedium.
  ///
  /// In uz, this message translates to:
  /// **'O‘rta ishonch'**
  String get reviewMedium;

  /// No description provided for @reviewLow.
  ///
  /// In uz, this message translates to:
  /// **'Past ishonch'**
  String get reviewLow;

  /// No description provided for @reviewUnsure.
  ///
  /// In uz, this message translates to:
  /// **'AI {count} ta xususiyatda ishonchsiz. Tekshirib, kerak bo‘lsa tuzating.'**
  String reviewUnsure(int count);

  /// No description provided for @reviewCorrected.
  ///
  /// In uz, this message translates to:
  /// **'Siz tuzatgansiz'**
  String get reviewCorrected;

  /// No description provided for @reviewCorrect.
  ///
  /// In uz, this message translates to:
  /// **'To‘g‘ri'**
  String get reviewCorrect;

  /// No description provided for @loginWithPhone.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqam bilan kirish'**
  String get loginWithPhone;

  /// No description provided for @signInTitle.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingizdan tayyor obraz'**
  String get signInTitle;

  /// No description provided for @errorTitle.
  ///
  /// In uz, this message translates to:
  /// **'Nimadir xato ketdi'**
  String get errorTitle;

  /// No description provided for @errorMessage.
  ///
  /// In uz, this message translates to:
  /// **'Qayta urinib ko‘ring. Muammo takrorlansa, birozdan so‘ng yana kiring.'**
  String get errorMessage;

  /// No description provided for @offlineTitle.
  ///
  /// In uz, this message translates to:
  /// **'Internet aloqasi yo‘q'**
  String get offlineTitle;

  /// No description provided for @offlineMessage.
  ///
  /// In uz, this message translates to:
  /// **'Ulanish tiklanganda ma’lumotlar yangilanadi.'**
  String get offlineMessage;

  /// No description provided for @staleRefreshFailed.
  ///
  /// In uz, this message translates to:
  /// **'Yangilab bo‘lmadi. {message}'**
  String staleRefreshFailed(String message);

  /// No description provided for @maintenanceTitle.
  ///
  /// In uz, this message translates to:
  /// **'Texnik tanaffus'**
  String get maintenanceTitle;

  /// No description provided for @maintenanceEnd.
  ///
  /// In uz, this message translates to:
  /// **'Taxminiy tugash vaqti: {time} (Toshkent vaqti)'**
  String maintenanceEnd(String time);

  /// No description provided for @maintenanceCheckFailed.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirib bo‘lmadi. Internet aloqasini tekshirib, qayta urinib ko‘ring.'**
  String get maintenanceCheckFailed;

  /// No description provided for @maintenanceOngoing.
  ///
  /// In uz, this message translates to:
  /// **'Texnik ishlar hali davom etmoqda. Ilova ular tugashi bilan o‘zi ochiladi.'**
  String get maintenanceOngoing;

  /// No description provided for @maintenanceContact.
  ///
  /// In uz, this message translates to:
  /// **'Savollaringiz bo‘lsa, biz bilan bog‘laning:'**
  String get maintenanceContact;

  /// No description provided for @consentTitle.
  ///
  /// In uz, this message translates to:
  /// **'Hujjatlar yangilandi'**
  String get consentTitle;

  /// No description provided for @consentSubtitle.
  ///
  /// In uz, this message translates to:
  /// **'Maxfiylik siyosati va Foydalanish shartlari o‘zgardi. Ilovadan foydalanishni davom ettirish uchun ularni o‘qib chiqing va qabul qiling.'**
  String get consentSubtitle;

  /// No description provided for @consentRequired.
  ///
  /// In uz, this message translates to:
  /// **'Davom etish uchun 18 yoshga to‘lganingizni tasdiqlang, Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.'**
  String get consentRequired;

  /// No description provided for @consentAccept.
  ///
  /// In uz, this message translates to:
  /// **'Qabul qilaman'**
  String get consentAccept;

  /// No description provided for @consentDecline.
  ///
  /// In uz, this message translates to:
  /// **'Rozi emasman — hisobni o‘chirish'**
  String get consentDecline;

  /// No description provided for @legalPrivacy.
  ///
  /// In uz, this message translates to:
  /// **'Maxfiylik siyosati'**
  String get legalPrivacy;

  /// No description provided for @legalTerms.
  ///
  /// In uz, this message translates to:
  /// **'Foydalanish shartlari'**
  String get legalTerms;

  /// The terms as a link inside legalAgreeLine and legalConsent.
  ///
  /// In uz, this message translates to:
  /// **'Foydalanish shartlari'**
  String get legalTermsLink;

  /// The privacy policy as a link inside legalAgreeLine and legalConsent, with its ending (Uzbek "-ga", Russian accusative): the whole word is the link.
  ///
  /// In uz, this message translates to:
  /// **'Maxfiylik siyosatiga'**
  String get legalPrivacyLink;

  /// terms and privacy are the links legalTermsLink and legalPrivacyLink.
  ///
  /// In uz, this message translates to:
  /// **'Davom etib, {terms} va {privacy} rozilik bildirasiz.'**
  String legalAgreeLine(String terms, String privacy);

  /// The consent checkbox; terms and privacy are the links legalTermsLink and legalPrivacyLink.
  ///
  /// In uz, this message translates to:
  /// **'{terms} va {privacy} roziman. 18 yoshga to‘lganman.'**
  String legalConsent(String terms, String privacy);

  /// No description provided for @phoneGetCode.
  ///
  /// In uz, this message translates to:
  /// **'Kod olish'**
  String get phoneGetCode;

  /// No description provided for @tipUmbrella.
  ///
  /// In uz, this message translates to:
  /// **'Soyabon oling'**
  String get tipUmbrella;

  /// No description provided for @tipWarm.
  ///
  /// In uz, this message translates to:
  /// **'Issiq kiyining'**
  String get tipWarm;

  /// No description provided for @tipCoat.
  ///
  /// In uz, this message translates to:
  /// **'Palto mos keladi'**
  String get tipCoat;

  /// No description provided for @tipJacket.
  ///
  /// In uz, this message translates to:
  /// **'Kurtka mos keladi'**
  String get tipJacket;

  /// No description provided for @tipLayers.
  ///
  /// In uz, this message translates to:
  /// **'Yengil qatlamlar'**
  String get tipLayers;

  /// No description provided for @tipLight.
  ///
  /// In uz, this message translates to:
  /// **'Yengil kiyim'**
  String get tipLight;

  /// No description provided for @legalNotFound.
  ///
  /// In uz, this message translates to:
  /// **'Hujjat topilmadi'**
  String get legalNotFound;

  /// No description provided for @legalLoadFailed.
  ///
  /// In uz, this message translates to:
  /// **'Hujjatni yuklab bo‘lmadi. Qayta urinib ko‘ring.'**
  String get legalLoadFailed;

  /// No description provided for @legalEffective.
  ///
  /// In uz, this message translates to:
  /// **'Kuchga kirish sanasi: {date} · Versiya: {version}'**
  String legalEffective(String date, String version);

  /// No description provided for @legalDraft.
  ///
  /// In uz, this message translates to:
  /// **'Loyiha: bu matnni hali yurist ko‘rib chiqmagan, u o‘zgarishi mumkin. Kvadrat qavs ichidagi joylar keyinroq to‘ldiriladi.'**
  String get legalDraft;

  /// No description provided for @legalVersion.
  ///
  /// In uz, this message translates to:
  /// **'Versiya: {version}'**
  String legalVersion(String version);

  /// No description provided for @phoneLinkConfirm.
  ///
  /// In uz, this message translates to:
  /// **'Tasdiqlash'**
  String get phoneLinkConfirm;

  /// No description provided for @codeChangeEmail.
  ///
  /// In uz, this message translates to:
  /// **'Emailni o‘zgartirish'**
  String get codeChangeEmail;

  /// No description provided for @tabHome.
  ///
  /// In uz, this message translates to:
  /// **'Asosiy'**
  String get tabHome;

  /// No description provided for @phoneLinked.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqami ulandi.'**
  String get phoneLinked;

  /// No description provided for @emailConfirmed.
  ///
  /// In uz, this message translates to:
  /// **'Email tasdiqlandi.'**
  String get emailConfirmed;

  /// No description provided for @phoneSmsCode.
  ///
  /// In uz, this message translates to:
  /// **'Raqamingizga SMS kod yuboramiz.'**
  String get phoneSmsCode;

  /// No description provided for @emailCodeLine.
  ///
  /// In uz, this message translates to:
  /// **'Emailingizga 6 xonali kod yuboramiz.'**
  String get emailCodeLine;

  /// The example address in the empty e-mail field.
  ///
  /// In uz, this message translates to:
  /// **'siz@example.com'**
  String get emailExample;

  /// No description provided for @phoneWithEmail.
  ///
  /// In uz, this message translates to:
  /// **'Email bilan kirish'**
  String get phoneWithEmail;

  /// No description provided for @authEmailRequired.
  ///
  /// In uz, this message translates to:
  /// **'Emailni kiriting'**
  String get authEmailRequired;

  /// No description provided for @authEmailInvalid.
  ///
  /// In uz, this message translates to:
  /// **'Email noto‘g‘ri ko‘rinishda'**
  String get authEmailInvalid;

  /// No description provided for @notFoundTitle.
  ///
  /// In uz, this message translates to:
  /// **'Sahifa topilmadi'**
  String get notFoundTitle;

  /// No description provided for @notFoundMessage.
  ///
  /// In uz, this message translates to:
  /// **'Havola eskirgan yoki noto‘g‘ri bo‘lishi mumkin.'**
  String get notFoundMessage;

  /// No description provided for @notFoundHome.
  ///
  /// In uz, this message translates to:
  /// **'Bosh sahifaga'**
  String get notFoundHome;

  /// No description provided for @reminderChannelDescription.
  ///
  /// In uz, this message translates to:
  /// **'Har kuni ertalab bugungi obraz haqida eslatma'**
  String get reminderChannelDescription;

  /// No description provided for @reminderInvite.
  ///
  /// In uz, this message translates to:
  /// **'Xayrli tong! Bugun nima kiyamiz? Lookly obraz tanlab beradi.'**
  String get reminderInvite;

  /// No description provided for @reminderPlanned.
  ///
  /// In uz, this message translates to:
  /// **'Bugun uchun obraz tanlab qo‘ygansiz'**
  String get reminderPlanned;

  /// No description provided for @reminderPlannedNamed.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi obrazingiz: {name}'**
  String reminderPlannedNamed(String name);

  /// No description provided for @aiReasonOffensive.
  ///
  /// In uz, this message translates to:
  /// **'Haqoratli yoki noo‘rin'**
  String get aiReasonOffensive;

  /// No description provided for @aiReasonDangerous.
  ///
  /// In uz, this message translates to:
  /// **'Xavfli maslahat'**
  String get aiReasonDangerous;

  /// No description provided for @aiReasonWrong.
  ///
  /// In uz, this message translates to:
  /// **'Noto‘g‘ri yoki ma’nosiz'**
  String get aiReasonWrong;

  /// No description provided for @aiReasonOther.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa'**
  String get aiReasonOther;

  /// No description provided for @aiReportThis.
  ///
  /// In uz, this message translates to:
  /// **'Bu javob haqida shikoyat qilish'**
  String get aiReportThis;

  /// No description provided for @aiReportDone.
  ///
  /// In uz, this message translates to:
  /// **'Shikoyat yuborildi'**
  String get aiReportDone;

  /// No description provided for @aiReportTooMany.
  ///
  /// In uz, this message translates to:
  /// **'Shikoyatlar juda ko‘p yuborildi. {wait}dan so‘ng qayta urinib ko‘ring.'**
  String aiReportTooMany(String wait);

  /// No description provided for @aiReportTooManySoon.
  ///
  /// In uz, this message translates to:
  /// **'Shikoyatlar juda ko‘p yuborildi. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get aiReportTooManySoon;

  /// A wait, after "in"/"через" in tooManyTries.
  ///
  /// In uz, this message translates to:
  /// **'{n} soniya'**
  String waitSeconds(int n);

  /// No description provided for @waitMinutes.
  ///
  /// In uz, this message translates to:
  /// **'{n} daqiqa'**
  String waitMinutes(int n);

  /// No description provided for @waitHours.
  ///
  /// In uz, this message translates to:
  /// **'{n} soat'**
  String waitHours(int n);

  /// No description provided for @tooManyTries.
  ///
  /// In uz, this message translates to:
  /// **'Juda ko‘p urinish. {wait}dan so‘ng qayta urinib ko‘ring.'**
  String tooManyTries(String wait);

  /// No description provided for @codeTitle.
  ///
  /// In uz, this message translates to:
  /// **'SMS kodni kiriting'**
  String get codeTitle;

  /// The number is shown in bold.
  ///
  /// In uz, this message translates to:
  /// **'{phone} raqamiga kod so‘raldi.'**
  String codeRequested(String phone);

  /// The number is shown in bold.
  ///
  /// In uz, this message translates to:
  /// **'{phone} raqamiga 6 xonali kod yubordik.'**
  String codeSent(String phone);

  /// No description provided for @emailCodeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Emaildagi kodni kiriting'**
  String get emailCodeTitle;

  /// The address is shown in bold.
  ///
  /// In uz, this message translates to:
  /// **'{email} manziliga kod so‘raldi.'**
  String emailCodeRequested(String email);

  /// The address is shown in bold.
  ///
  /// In uz, this message translates to:
  /// **'{email} manziliga 6 xonali kod yubordik.'**
  String emailCodeSent(String email);

  /// No description provided for @codeChangeNumber.
  ///
  /// In uz, this message translates to:
  /// **'Raqamni o‘zgartirish'**
  String get codeChangeNumber;

  /// No description provided for @phoneIncomplete.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqamini to‘liq kiriting: 9 ta raqam.'**
  String get phoneIncomplete;

  /// No description provided for @codeIncomplete.
  ///
  /// In uz, this message translates to:
  /// **'Kod 6 ta raqamdan iborat bo‘lishi kerak.'**
  String get codeIncomplete;

  /// No description provided for @smsMayArrive.
  ///
  /// In uz, this message translates to:
  /// **'SMS yuborishda muammo bo‘ldi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.'**
  String get smsMayArrive;

  /// A code was asked for by SMS or e-mail and the server's answer did not come in time.
  ///
  /// In uz, this message translates to:
  /// **'Javob kelmadi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.'**
  String get codeMayArrive;

  /// No description provided for @phoneSwitchedOff.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqam bilan kirish hozir ishlamayapti.'**
  String get phoneSwitchedOff;

  /// No description provided for @emailSwitchedOff.
  ///
  /// In uz, this message translates to:
  /// **'Email bilan kirish hozir ishlamayapti.'**
  String get emailSwitchedOff;

  /// No description provided for @loginWithTelegram.
  ///
  /// In uz, this message translates to:
  /// **'Telegram orqali kirish'**
  String get loginWithTelegram;

  /// Under the title of the sign-in's first screen while Telegram is the only way in.
  ///
  /// In uz, this message translates to:
  /// **'Telegram botimiz sizga kod yuboradi.'**
  String get telegramSignInLine;

  /// No description provided for @telegramSwitchedOff.
  ///
  /// In uz, this message translates to:
  /// **'Telegram orqali kirish hozir ishlamayapti.'**
  String get telegramSwitchedOff;

  /// No description provided for @telegramCodeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Telegramdagi kodni yozing'**
  String get telegramCodeTitle;

  /// No description provided for @telegramCodeLine.
  ///
  /// In uz, this message translates to:
  /// **'Lookly boti yuborgan 6 ta raqam.'**
  String get telegramCodeLine;

  /// No description provided for @telegramCodeLife.
  ///
  /// In uz, this message translates to:
  /// **'5 daqiqa amal qiladi'**
  String get telegramCodeLife;

  /// No description provided for @telegramNoCode.
  ///
  /// In uz, this message translates to:
  /// **'Kod kelmadimi?'**
  String get telegramNoCode;

  /// No description provided for @telegramNoCodeSteps.
  ///
  /// In uz, this message translates to:
  /// **'Botda «Start»ni, so‘rasa «Raqamni ulashish»ni bosing.'**
  String get telegramNoCodeSteps;

  /// No description provided for @telegramNoCodeLinkStep.
  ///
  /// In uz, this message translates to:
  /// **'Botda «Start»ni bosing.'**
  String get telegramNoCodeLinkStep;

  /// No description provided for @codePaste.
  ///
  /// In uz, this message translates to:
  /// **'Kodni qo‘yish'**
  String get codePaste;

  /// No description provided for @codePasteNone.
  ///
  /// In uz, this message translates to:
  /// **'Nusxa olingan 6 xonali kod topilmadi.'**
  String get codePasteNone;

  /// No description provided for @codeChecking.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirilmoqda…'**
  String get codeChecking;

  /// No description provided for @telegramOpen.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni ochish'**
  String get telegramOpen;

  /// What a screen reader calls the code field.
  ///
  /// In uz, this message translates to:
  /// **'Telegram kodi'**
  String get telegramCodeLabel;

  /// No description provided for @telegramNotOpened.
  ///
  /// In uz, this message translates to:
  /// **'Telegram ochilmadi. U telefoningizda borligini tekshirib, «Telegramni ochish» tugmasini qayta bosing.'**
  String get telegramNotOpened;

  /// No description provided for @telegramEndedTitle.
  ///
  /// In uz, this message translates to:
  /// **'Bu kod endi yaroqsiz'**
  String get telegramEndedTitle;

  /// The sign-in through Telegram expired, was used, or took five wrong codes; the server does not say which.
  ///
  /// In uz, this message translates to:
  /// **'Vaqti o‘tgan yoki xato ko‘p yozilgan. Yangi kod olsangiz, davom etasiz.'**
  String get telegramEndedBody;

  /// No description provided for @telegramStartAgain.
  ///
  /// In uz, this message translates to:
  /// **'Telegramdan yangi kod olish'**
  String get telegramStartAgain;

  /// No description provided for @telegramProofTitle.
  ///
  /// In uz, this message translates to:
  /// **'Raqamni tasdiqlang'**
  String get telegramProofTitle;

  /// Why an SMS is needed after the right Telegram code; later sign-ins need Telegram alone.
  ///
  /// In uz, this message translates to:
  /// **'Bu raqamda hisob bor: u sizniki ekanini faqat bir marta SMS kod bilan tekshiramiz.'**
  String get telegramProofBody;

  /// No description provided for @telegramProofGet.
  ///
  /// In uz, this message translates to:
  /// **'SMS kod olish'**
  String get telegramProofGet;

  /// The number was shared in Telegram and the server has not said which it is.
  ///
  /// In uz, this message translates to:
  /// **'Raqamingizga SMS kod so‘raldi.'**
  String get codeRequestedShared;

  /// No description provided for @telegramNotLinkedTitle.
  ///
  /// In uz, this message translates to:
  /// **'SMS hozir ishlamayapti'**
  String get telegramNotLinkedTitle;

  /// No description provided for @telegramNotLinkedEmail.
  ///
  /// In uz, this message translates to:
  /// **'Bu raqamda hisob bor, lekin Telegramni unga ulash uchun SMS kod kerak. Hisobingizga email ulangan bo‘lsa, email bilan kiring.'**
  String get telegramNotLinkedEmail;

  /// No description provided for @telegramNotLinkedWait.
  ///
  /// In uz, this message translates to:
  /// **'Bu raqamda hisob bor, lekin Telegramni unga ulash uchun SMS kod kerak. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get telegramNotLinkedWait;

  /// No description provided for @errorTelegramSignInExpired.
  ///
  /// In uz, this message translates to:
  /// **'Telegram orqali kirish vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.'**
  String get errorTelegramSignInExpired;

  /// No description provided for @errorTelegramProofRequired.
  ///
  /// In uz, this message translates to:
  /// **'Bu raqam bilan hisob bor. Telegramni unga ulash uchun raqamni bir marta SMS kod bilan tasdiqlang.'**
  String get errorTelegramProofRequired;

  /// No description provided for @errorTelegramNotLinked.
  ///
  /// In uz, this message translates to:
  /// **'Bu raqam bilan hisob bor, lekin bu Telegram unga ulanmagan. Boshqa usul bilan kiring.'**
  String get errorTelegramNotLinked;

  /// No description provided for @telegramTitle.
  ///
  /// In uz, this message translates to:
  /// **'Telegram'**
  String get telegramTitle;

  /// Profile → Telegram, nothing linked yet.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni ulasangiz, Lookly boti sizga muhim xabarlarni yuboradi.'**
  String get telegramLinkIntro;

  /// After telegramLinkIntro, while signing in through Telegram is on.
  ///
  /// In uz, this message translates to:
  /// **'Keyin hisobingizga shu Telegram orqali ham kira olasiz.'**
  String get telegramLinkSignsIn;

  /// Above the list of messages the bot can send, before linking.
  ///
  /// In uz, this message translates to:
  /// **'Nimalar keladi'**
  String get telegramLinkGets;

  /// No description provided for @telegramLinkStart.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni ulash'**
  String get telegramLinkStart;

  /// Under the button telegramLinkStart.
  ///
  /// In uz, this message translates to:
  /// **'Bot 6 xonali kod yuboradi, uni ilovaga yozasiz.'**
  String get telegramLinkCodeLine;

  /// No description provided for @telegramLinkOff.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni ulash hozir ishlamayapti.'**
  String get telegramLinkOff;

  /// The third of three steps' warning, above the code boxes.
  ///
  /// In uz, this message translates to:
  /// **'Kodni hech kimga aytmang.'**
  String get telegramLinkWarning;

  /// The linking expired, was used, or took five wrong codes; the server does not say which.
  ///
  /// In uz, this message translates to:
  /// **'Ulash vaqti o‘tgan yoki kod endi yaroqsiz. Telegramdan yangi kod oling.'**
  String get telegramLinkEndedBody;

  /// The title over errorTelegramInUse.
  ///
  /// In uz, this message translates to:
  /// **'Bu Telegram band'**
  String get telegramLinkInUseTitle;

  /// No description provided for @telegramLinked.
  ///
  /// In uz, this message translates to:
  /// **'Telegram ulandi.'**
  String get telegramLinked;

  /// A Telegram account is linked to the user's account.
  ///
  /// In uz, this message translates to:
  /// **'Ulangan'**
  String get telegramLinkedValue;

  /// date is dateFull.
  ///
  /// In uz, this message translates to:
  /// **'{date} kuni ulangan'**
  String telegramLinkedSince(String date);

  /// No description provided for @telegramUnlink.
  ///
  /// In uz, this message translates to:
  /// **'Uzish'**
  String get telegramUnlink;

  /// No description provided for @telegramUnlinkTitle.
  ///
  /// In uz, this message translates to:
  /// **'Telegram uzilsinmi?'**
  String get telegramUnlinkTitle;

  /// No description provided for @telegramUnlinkBody.
  ///
  /// In uz, this message translates to:
  /// **'Bot sizga bildirishnoma yubormay qo‘yadi. Bu Telegram orqali hisobingizga kirib bo‘lmaydi. Keyin qayta ulashingiz mumkin.'**
  String get telegramUnlinkBody;

  /// No description provided for @telegramUnlinked.
  ///
  /// In uz, this message translates to:
  /// **'Telegram uzildi.'**
  String get telegramUnlinked;

  /// In place of telegramUnlink; the button under it opens signInMethodsTitle.
  ///
  /// In uz, this message translates to:
  /// **'Hozir uzib bo‘lmaydi: hisobingizga kirishning boshqa yo‘li yo‘q. Avval email ulang yoki raqamingizni SMS kod bilan tasdiqlang.'**
  String get telegramOnlySignIn;

  /// The user blocked the bot, or never started one connected since; the server does not say which.
  ///
  /// In uz, this message translates to:
  /// **'Lookly boti sizga yoza olmayapti, shuning uchun xabarlar kelmaydi. Botni oching va «Start» («Boshlash») tugmasini bosing.'**
  String get telegramBlocked;

  /// No description provided for @telegramOpenBot.
  ///
  /// In uz, this message translates to:
  /// **'Botni ochish'**
  String get telegramOpenBot;

  /// No description provided for @telegramBotNotOpened.
  ///
  /// In uz, this message translates to:
  /// **'Telegram ochilmadi. U telefoningizda borligini tekshiring.'**
  String get telegramBotNotOpened;

  /// The heading over the switches of what the bot sends.
  ///
  /// In uz, this message translates to:
  /// **'Bildirishnomalar'**
  String get telegramNotices;

  /// The owner switched every kind off.
  ///
  /// In uz, this message translates to:
  /// **'Hozir bot bildirishnoma yubormayapti. Tanlovlaringiz saqlanib turadi.'**
  String get telegramNoticesOff;

  /// No description provided for @telegramNoticeNewSignIn.
  ///
  /// In uz, this message translates to:
  /// **'Hisobga yangi kirish'**
  String get telegramNoticeNewSignIn;

  /// No description provided for @telegramNoticeNewSignInLine.
  ///
  /// In uz, this message translates to:
  /// **'Kimdir hisobingizga kirsa, darhol xabar beramiz.'**
  String get telegramNoticeNewSignInLine;

  /// No description provided for @telegramNoticePremium.
  ///
  /// In uz, this message translates to:
  /// **'Premium'**
  String get telegramNoticePremium;

  /// No description provided for @telegramNoticePremiumLine.
  ///
  /// In uz, this message translates to:
  /// **'To‘lov qabul qilingani va muddat tugashi haqida.'**
  String get telegramNoticePremiumLine;

  /// No description provided for @telegramNoticeGarments.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim tahlili'**
  String get telegramNoticeGarments;

  /// No description provided for @telegramNoticeGarmentsLine.
  ///
  /// In uz, this message translates to:
  /// **'Yuborgan rasmlaringiz tahlil qilib bo‘linganda.'**
  String get telegramNoticeGarmentsLine;

  /// No description provided for @telegramNoticeMorning.
  ///
  /// In uz, this message translates to:
  /// **'Ertalabki obraz'**
  String get telegramNoticeMorning;

  /// No description provided for @telegramNoticeMorningLine.
  ///
  /// In uz, this message translates to:
  /// **'Har kuni ertalab ob-havoga mos bitta obraz.'**
  String get telegramNoticeMorningLine;

  /// No description provided for @telegramMorningTime.
  ///
  /// In uz, this message translates to:
  /// **'Vaqti'**
  String get telegramMorningTime;

  /// No description provided for @telegramMorningTimeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Obraz qachon kelsin?'**
  String get telegramMorningTimeTitle;

  /// No description provided for @telegramMorningTimeZone.
  ///
  /// In uz, this message translates to:
  /// **'Toshkent vaqti bilan.'**
  String get telegramMorningTimeZone;

  /// No description provided for @telegramMorningCity.
  ///
  /// In uz, this message translates to:
  /// **'Shahar'**
  String get telegramMorningCity;

  /// Told before and while the morning outfit is on: the city is otherwise kept only on the phone.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo uchun tanlangan shahar serverimizda saqlanadi.'**
  String get telegramMorningCityKept;

  /// No description provided for @telegramMorningNeeds.
  ///
  /// In uz, this message translates to:
  /// **'Garderobda ustki va pastki kiyim (yoki ayollar ko‘ylagi) hamda poyabzal bo‘lishi kerak. Bo‘lmasa, xabar kelmaydi.'**
  String get telegramMorningNeeds;

  /// On the step where a new phone number is typed, while a Telegram account is linked.
  ///
  /// In uz, this message translates to:
  /// **'Yangi raqam ulansa, hozir ulangan Telegram uziladi. Keyin uni qayta ulashingiz mumkin.'**
  String get phoneChangeUnlinksTelegram;

  /// emailConfirmTakesPhone for an account with a Telegram account and no number.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun email tasdiqlanganda ulangan Telegram uziladi. Keyin uni qayta ulashingiz mumkin.'**
  String get emailConfirmTakesTelegram;

  /// emailConfirmTakesPhone while a Telegram account is linked too.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun email tasdiqlanganda telefon raqami va Telegram hisobdan olib tashlanadi. Keyin ularni qayta ulashingiz mumkin.'**
  String get emailConfirmTakesPhoneTelegram;

  /// phoneChangeUnlinksTelegram while the app does not know whether a Telegram account is linked.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingizga Telegram ulangan bo‘lsa, yangi raqam ulanganda u uzilishi mumkin. Keyin uni qayta ulashingiz mumkin.'**
  String get phoneChangeMayUnlinkTelegram;

  /// Above the e-mail field in the profile: another address is typed in place of the account's own, never confirmed one, which unlinks some Telegram accounts and not others; or the app does not know whether one is linked.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun email tasdiqlanganda ulangan Telegram uzilishi mumkin. Keyin uni qayta ulashingiz mumkin.'**
  String get emailMayUnlinkTelegram;

  /// emailConfirmTakesPhone while the app does not know whether a Telegram account is linked.
  ///
  /// In uz, this message translates to:
  /// **'Xavfsizlik uchun email tasdiqlanganda telefon raqami hisobdan olib tashlanadi, ulangan Telegram ham uzilishi mumkin. Keyin ularni qayta ulashingiz mumkin.'**
  String get emailConfirmTakesPhoneMaybeTelegram;

  /// No description provided for @errorTelegramLinkExpired.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni ulash vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.'**
  String get errorTelegramLinkExpired;

  /// No description provided for @errorTelegramAlreadyLinked.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingizga boshqa Telegram ulangan. Avval uni uzing.'**
  String get errorTelegramAlreadyLinked;

  /// No description provided for @errorTelegramInUse.
  ///
  /// In uz, this message translates to:
  /// **'Bu Telegram boshqa Lookly hisobiga ulangan. Uni o‘sha hisobda uzing yoki boshqa Telegramni ulang.'**
  String get errorTelegramInUse;

  /// No description provided for @errorTelegramLastSignIn.
  ///
  /// In uz, this message translates to:
  /// **'Telegramni uzsangiz, hisobingizga kira olmay qolasiz. Avval email ulang yoki raqamingizni SMS kod bilan tasdiqlang.'**
  String get errorTelegramLastSignIn;

  /// The first screen while the app asks the server which ways to sign in it has.
  ///
  /// In uz, this message translates to:
  /// **'Ulanmoqda…'**
  String get signInConnecting;

  /// No description provided for @signInNotConnected.
  ///
  /// In uz, this message translates to:
  /// **'Ulanib bo‘lmadi'**
  String get signInNotConnected;

  /// The server has no way to sign in: no codes by SMS, by e-mail or through Telegram.
  ///
  /// In uz, this message translates to:
  /// **'Kirish hozircha yopiq'**
  String get signInClosedTitle;

  /// No description provided for @demoSignInLink.
  ///
  /// In uz, this message translates to:
  /// **'Demo hisob bilan kirish'**
  String get demoSignInLink;

  /// No description provided for @demoSignInTitle.
  ///
  /// In uz, this message translates to:
  /// **'Demo hisob'**
  String get demoSignInTitle;

  /// No description provided for @demoSignInLine.
  ///
  /// In uz, this message translates to:
  /// **'Google Play va App Store tekshiruvchilari uchun. Sizga berilgan email va parolni yozing.'**
  String get demoSignInLine;

  /// No description provided for @demoSignInPassword.
  ///
  /// In uz, this message translates to:
  /// **'Parol'**
  String get demoSignInPassword;

  /// No description provided for @demoSignInShowPassword.
  ///
  /// In uz, this message translates to:
  /// **'Parolni ko‘rsatish'**
  String get demoSignInShowPassword;

  /// No description provided for @demoSignInHidePassword.
  ///
  /// In uz, this message translates to:
  /// **'Parolni yashirish'**
  String get demoSignInHidePassword;

  /// No description provided for @demoSignInSubmit.
  ///
  /// In uz, this message translates to:
  /// **'Kirish'**
  String get demoSignInSubmit;

  /// No description provided for @demoSignInPasswordMissing.
  ///
  /// In uz, this message translates to:
  /// **'Parolni yozing'**
  String get demoSignInPasswordMissing;

  /// No description provided for @demoSignInWrong.
  ///
  /// In uz, this message translates to:
  /// **'Email yoki parol noto‘g‘ri.'**
  String get demoSignInWrong;

  /// No description provided for @demoSignInSwitchedOff.
  ///
  /// In uz, this message translates to:
  /// **'Demo hisob bilan kirish hozir yopiq.'**
  String get demoSignInSwitchedOff;

  /// No description provided for @signInClosedBody.
  ///
  /// In uz, this message translates to:
  /// **'Kod yuborish vaqtincha ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.'**
  String get signInClosedBody;

  /// No description provided for @supportTelegram.
  ///
  /// In uz, this message translates to:
  /// **'Telegram orqali yozish'**
  String get supportTelegram;

  /// No description provided for @supportEmail.
  ///
  /// In uz, this message translates to:
  /// **'Email orqali yozish'**
  String get supportEmail;

  /// No description provided for @supportFaq.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘p so‘raladigan savollar'**
  String get supportFaq;

  /// No description provided for @supportLinkFailed.
  ///
  /// In uz, this message translates to:
  /// **'Havolani ochib bo‘lmadi. Keyinroq urinib ko‘ring.'**
  String get supportLinkFailed;

  /// No description provided for @codeSmsLabel.
  ///
  /// In uz, this message translates to:
  /// **'SMS kod'**
  String get codeSmsLabel;

  /// No description provided for @codeWrong.
  ///
  /// In uz, this message translates to:
  /// **'Kod noto‘g‘ri'**
  String get codeWrong;

  /// No description provided for @bannerUnreachable.
  ///
  /// In uz, this message translates to:
  /// **'Serverga ulanib bo‘lmayapti'**
  String get bannerUnreachable;

  /// No description provided for @codeResend.
  ///
  /// In uz, this message translates to:
  /// **'Kodni qayta yuborish'**
  String get codeResend;

  /// No description provided for @codeResendIn.
  ///
  /// In uz, this message translates to:
  /// **'Yangi kod:'**
  String get codeResendIn;

  /// No description provided for @codeEmailLabel.
  ///
  /// In uz, this message translates to:
  /// **'Email kod'**
  String get codeEmailLabel;

  /// No description provided for @signedOutMaybeDeleted.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingiz o‘chirilgan bo‘lishi mumkin. Kira olmasangiz, u o‘chirilgan.'**
  String get signedOutMaybeDeleted;

  /// No description provided for @splashLoading.
  ///
  /// In uz, this message translates to:
  /// **'Lookly yuklanmoqda'**
  String get splashLoading;

  /// No description provided for @shareCardTagline.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlaringizdan obraz yig‘adi'**
  String get shareCardTagline;

  /// No description provided for @shareCaption.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi obrazim: {items}.'**
  String shareCaption(String items);

  /// No description provided for @shareFooter.
  ///
  /// In uz, this message translates to:
  /// **'Lookly — kiyimlaringizdan obraz yig‘ib beradigan ilova: lookly.uz'**
  String get shareFooter;

  /// No description provided for @occasionTitleCasual.
  ///
  /// In uz, this message translates to:
  /// **'Kundalik obraz'**
  String get occasionTitleCasual;

  /// No description provided for @occasionTitle.
  ///
  /// In uz, this message translates to:
  /// **'{occasion} uchun obraz'**
  String occasionTitle(String occasion);

  /// No description provided for @shareFailed.
  ///
  /// In uz, this message translates to:
  /// **'Rasmni tayyorlab bo‘lmadi. Qayta urinib ko‘ring.'**
  String get shareFailed;

  /// No description provided for @phoneLinkOff.
  ///
  /// In uz, this message translates to:
  /// **'Telefon raqamni ulash hozir ishlamayapti.'**
  String get phoneLinkOff;

  /// No description provided for @emailLinkOff.
  ///
  /// In uz, this message translates to:
  /// **'Emailni ulash hozir ishlamayapti.'**
  String get emailLinkOff;

  /// The question bubble in the intro's stylist picture.
  ///
  /// In uz, this message translates to:
  /// **'To‘yga nima kiyay?'**
  String get illustrationWeddingQuestion;

  /// Read by a screen reader after the field's name.
  ///
  /// In uz, this message translates to:
  /// **'tanlanmagan'**
  String get birthNotChosenValue;

  /// Read by a screen reader on a button that is working.
  ///
  /// In uz, this message translates to:
  /// **'bajarilmoqda'**
  String get commonBusy;

  /// A screen reader's name of a wardrobe card with the "check" badge.
  ///
  /// In uz, this message translates to:
  /// **'{item}, tekshiring'**
  String wardrobeCardNeedsReview(String item);

  /// Read by a screen reader in a calendar day's name.
  ///
  /// In uz, this message translates to:
  /// **'bugun'**
  String get calendarSpokenToday;

  /// No description provided for @calendarSpokenWorn.
  ///
  /// In uz, this message translates to:
  /// **'kiyildi'**
  String get calendarSpokenWorn;

  /// No description provided for @calendarSpokenPlanned.
  ///
  /// In uz, this message translates to:
  /// **'rejalashtirilgan'**
  String get calendarSpokenPlanned;

  /// Read by a screen reader for a meter: value out of most.
  ///
  /// In uz, this message translates to:
  /// **'{label}: {most} dan {value}'**
  String statsPartSpoken(String label, int most, int value);

  /// Read by a screen reader for a category: its item count and its share of the wardrobe.
  ///
  /// In uz, this message translates to:
  /// **'{category}: {count} ta, {percent} foiz'**
  String statsCategorySpoken(String category, int count, int percent);

  /// Opens the paywall from a feature refused to a free user (B11).
  ///
  /// In uz, this message translates to:
  /// **'Premium’ni ko‘rish'**
  String get premiumSeeOffer;

  /// The paywall's title and the profile's Premium row (a product name).
  ///
  /// In uz, this message translates to:
  /// **'Lookly Premium'**
  String get paywallTitle;

  /// The line under the paywall's title.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘proq AI yordami va faqat Premium’dagi imkoniyatlar.'**
  String get paywallLead;

  /// The user's Premium on the paywall; date is a day and month ("5-noyabr").
  ///
  /// In uz, this message translates to:
  /// **'Premium {date}gacha faol'**
  String paywallStateActive(String date);

  /// The user's running trial on the paywall.
  ///
  /// In uz, this message translates to:
  /// **'Bepul sinov {date}gacha'**
  String paywallStateTrial(String date);

  /// Under the state of a store subscription that will renew.
  ///
  /// In uz, this message translates to:
  /// **'Obuna har davr oxirida avtomatik yangilanadi.'**
  String get paywallStateRenews;

  /// A Premium-only feature: the colour profile.
  ///
  /// In uz, this message translates to:
  /// **'Rang profili'**
  String get premiumFeatureColorProfile;

  /// The line under the colour profile on the paywall.
  ///
  /// In uz, this message translates to:
  /// **'Sizga mos ranglar selfi asosida'**
  String get premiumFeatureColorProfileHint;

  /// A Premium-only feature: the wardrobe balance with its tips.
  ///
  /// In uz, this message translates to:
  /// **'Garderob balansi'**
  String get premiumFeatureInsights;

  /// The line under the wardrobe balance on the paywall.
  ///
  /// In uz, this message translates to:
  /// **'Nima yetishmasligini ko‘rsatadi'**
  String get premiumFeatureInsightsHint;

  /// A Premium-only feature: no free wardrobe limit.
  ///
  /// In uz, this message translates to:
  /// **'Cheksiz garderob'**
  String get premiumFeatureUnlimited;

  /// The free wardrobe limit under the unlimited wardrobe.
  ///
  /// In uz, this message translates to:
  /// **'{limit, plural, other{Bepulda {limit} tagacha kiyim}}'**
  String premiumFeatureUnlimitedHint(int limit);

  /// A Premium-only feature: the outfit calendar.
  ///
  /// In uz, this message translates to:
  /// **'Kalendar'**
  String get premiumFeatureCalendar;

  /// The line under the calendar on the paywall.
  ///
  /// In uz, this message translates to:
  /// **'Kunlar bo‘yicha obrazlarni rejalashtirish'**
  String get premiumFeatureCalendarHint;

  /// The check of a garment before buying it: its name everywhere (Home's tile, its page, the paywall).
  ///
  /// In uz, this message translates to:
  /// **'Olishga arziydimi?'**
  String get buyingTitle;

  /// The line under the buying check on the paywall.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kondagi kiyim garderobingizga mosmi'**
  String get premiumFeatureBuyingHint;

  /// The monthly plan.
  ///
  /// In uz, this message translates to:
  /// **'Oylik'**
  String get paywallPlanMonthly;

  /// The yearly plan.
  ///
  /// In uz, this message translates to:
  /// **'Yillik'**
  String get paywallPlanYearly;

  /// The paywall's main button: buy the chosen plan in the store.
  ///
  /// In uz, this message translates to:
  /// **'Obuna bo‘lish'**
  String get paywallBuy;

  /// Starts the server's free trial (B11).
  ///
  /// In uz, this message translates to:
  /// **'{days} kun bepul sinab ko‘rish'**
  String paywallTrial(int days);

  /// Under the trial button.
  ///
  /// In uz, this message translates to:
  /// **'Sinov uchun to‘lov ma’lumotlari kerak emas.'**
  String get paywallTrialNote;

  /// Restores the store's purchases on this phone.
  ///
  /// In uz, this message translates to:
  /// **'Xaridlarni tiklash'**
  String get paywallRestore;

  /// The store did not answer for the prices.
  ///
  /// In uz, this message translates to:
  /// **'Narxlarni do‘kondan olib bo‘lmadi.'**
  String get paywallPricesFailed;

  /// The store cannot sell here, or has no Premium products.
  ///
  /// In uz, this message translates to:
  /// **'Bu telefonda do‘kon orqali obuna bo‘lib bo‘lmaydi.'**
  String get paywallStoreUnavailable;

  /// The store's subscription terms on Android.
  ///
  /// In uz, this message translates to:
  /// **'Obuna Google Play hisobingizdan to‘lanadi va bekor qilinmaguncha har davr oxirida avtomatik yangilanadi. Uni Google Play’dagi «To‘lovlar va obunalar» bo‘limida bekor qilishingiz mumkin.'**
  String get paywallFinePrintGoogle;

  /// The store's subscription terms on the iPhone.
  ///
  /// In uz, this message translates to:
  /// **'Obuna Apple ID hisobingizdan to‘lanadi va joriy davr tugashidan kamida 24 soat oldin bekor qilinmasa, avtomatik yangilanadi. Uni iPhone sozlamalarida, Apple ID bo‘limidagi «Obunalar»da bekor qilishingiz mumkin.'**
  String get paywallFinePrintApple;

  /// The paywall while the owner's payments switch is off.
  ///
  /// In uz, this message translates to:
  /// **'Premium hozir sotilmaydi'**
  String get paywallNotOnSaleTitle;

  /// Under the title while payments are off.
  ///
  /// In uz, this message translates to:
  /// **'Hozircha barcha imkoniyatlar hamma uchun ochiq.'**
  String get paywallNotOnSaleMessage;

  /// The server verified the store purchase.
  ///
  /// In uz, this message translates to:
  /// **'Premium yoqildi. Rahmat!'**
  String get purchasePremiumOn;

  /// The trial started.
  ///
  /// In uz, this message translates to:
  /// **'Bepul sinov boshlandi.'**
  String get purchaseTrialStarted;

  /// A restore gave or extended Premium.
  ///
  /// In uz, this message translates to:
  /// **'Xaridlar tiklandi: Premium yoqildi.'**
  String get purchaseRestored;

  /// The store has no purchase on this phone.
  ///
  /// In uz, this message translates to:
  /// **'Tiklanadigan obuna topilmadi.'**
  String get purchaseNothingToRestore;

  /// The server skipped every restored purchase.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kondagi xaridlar Premium bermadi: ularning muddati tugagan yoki ular boshqa hisobga tegishli.'**
  String get purchaseNothingRestored;

  /// The store waits for the payment.
  ///
  /// In uz, this message translates to:
  /// **'To‘lov kutilmoqda. U tasdiqlangach Premium yoqiladi.'**
  String get purchasePending;

  /// The user closed the store's sheet.
  ///
  /// In uz, this message translates to:
  /// **'Xarid bekor qilindi.'**
  String get purchaseCancelled;

  /// The store refused the purchase.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kon xaridni amalga oshirmadi. Qayta urinib ko‘ring.'**
  String get purchaseStoreFailed;

  /// The store did not answer in time.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kon javob bermadi. Xarid qilgan bo‘lsangiz, «Xaridlarni tiklash»ni bosing.'**
  String get purchaseNoAnswer;

  /// The store took the purchase; the server did not get it. reason is the network or server message.
  ///
  /// In uz, this message translates to:
  /// **'Xarid qilindi, lekin uni hali tasdiqlab bo‘lmadi: {reason}'**
  String purchaseNotSent(String reason);

  /// Sends the purchase to the server again.
  ///
  /// In uz, this message translates to:
  /// **'Qayta yuborish'**
  String get purchaseResend;

  /// The profile's Premium row while the user has the free tier.
  ///
  /// In uz, this message translates to:
  /// **'Bepul'**
  String get premiumValueFree;

  /// The profile's Premium row while Premium runs.
  ///
  /// In uz, this message translates to:
  /// **'{date}gacha'**
  String premiumValueUntil(String date);

  /// The line under the unlimited wardrobe when the free limit is not known (the user is Premium).
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlar soniga cheklov yo‘q'**
  String get premiumFeatureUnlimitedPlain;

  /// Starts the server's free trial when the app does not know its length in days.
  ///
  /// In uz, this message translates to:
  /// **'Bepul sinab ko‘rish'**
  String get paywallTrialPlain;

  /// The store charged, but the server refused the purchase because payments were switched off meanwhile (FEATURE_DISABLED); the store's notification applies it.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kon xaridni qabul qildi. Do‘kon bizga xabar bergach, Premium o‘zi yoqiladi: hech narsa qilishingiz shart emas.'**
  String get purchasePaymentsPaused;

  /// No description provided for @birthRequired.
  ///
  /// In uz, this message translates to:
  /// **'Tug‘ilgan sanangizni kiriting.'**
  String get birthRequired;

  /// No description provided for @birthConfirmTitle.
  ///
  /// In uz, this message translates to:
  /// **'Sana to‘g‘rimi?'**
  String get birthConfirmTitle;

  /// No description provided for @birthConfirmMessage.
  ///
  /// In uz, this message translates to:
  /// **'Tug‘ilgan sanangiz: {date}.'**
  String birthConfirmMessage(String date);

  /// No description provided for @birthConfirmYes.
  ///
  /// In uz, this message translates to:
  /// **'Ha, to‘g‘ri'**
  String get birthConfirmYes;

  /// No description provided for @consentAgeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Yana bir qadam'**
  String get consentAgeTitle;

  /// No description provided for @consentAgeSubtitle.
  ///
  /// In uz, this message translates to:
  /// **'Davom etish uchun tug‘ilgan sanangizni kiriting va hujjatlarni qabul qiling.'**
  String get consentAgeSubtitle;

  /// No description provided for @consentUnderAgeTitle.
  ///
  /// In uz, this message translates to:
  /// **'Lookly 18 yoshga to‘lganlar uchun'**
  String get consentUnderAgeTitle;

  /// No description provided for @consentUnderAgeSubtitle.
  ///
  /// In uz, this message translates to:
  /// **'Hisobingizdagi tug‘ilgan sanaga ko‘ra, hozir ilovadan foydalana olmaysiz. Hisobdan chiqishingiz yoki uni o‘chirishingiz mumkin.'**
  String get consentUnderAgeSubtitle;

  /// No description provided for @aiConsentProcessing.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim suratlarim, garderob va uslub ma’lumotlarim hamda stilistga yozganlarim sun’iy intellekt xizmatida qayta ishlanishiga roziman.'**
  String get aiConsentProcessing;

  /// No description provided for @aiConsentCrossBorder.
  ///
  /// In uz, this message translates to:
  /// **'Shu ma’lumotlar O‘zbekistondan tashqariga, xorijdagi serverlarga yuborilishiga roziman.'**
  String get aiConsentCrossBorder;

  /// No description provided for @aiConsentSheetTitle.
  ///
  /// In uz, this message translates to:
  /// **'Sun’iy intellekt uchun rozilik'**
  String get aiConsentSheetTitle;

  /// No description provided for @aiConsentSheetBody.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim qo‘shish va stilist sun’iy intellekt yordamida ishlaydi. Buning uchun roziligingiz kerak.'**
  String get aiConsentSheetBody;

  /// No description provided for @aiConsentAgree.
  ///
  /// In uz, this message translates to:
  /// **'Roziman'**
  String get aiConsentAgree;

  /// No description provided for @aiConsentNotNow.
  ///
  /// In uz, this message translates to:
  /// **'Hozir emas'**
  String get aiConsentNotNow;

  /// No description provided for @aiConsentTickAll.
  ///
  /// In uz, this message translates to:
  /// **'Davom etish uchun belgilang.'**
  String get aiConsentTickAll;

  /// No description provided for @errorAiConsentRequired.
  ///
  /// In uz, this message translates to:
  /// **'Buning uchun sun’iy intellekt roziligi kerak. Uni Profil → Roziliklar bo‘limida berasiz.'**
  String get errorAiConsentRequired;

  /// No description provided for @consentsTitle.
  ///
  /// In uz, this message translates to:
  /// **'Roziliklar'**
  String get consentsTitle;

  /// No description provided for @consentsIntro.
  ///
  /// In uz, this message translates to:
  /// **'Har birini alohida berasiz va istalgan payt qaytarib olasiz. Bittasi bo‘lmasa ham, kiyim qo‘shish va stilist ishlamaydi.'**
  String get consentsIntro;

  /// No description provided for @consentsProcessingName.
  ///
  /// In uz, this message translates to:
  /// **'Sun’iy intellektda qayta ishlash'**
  String get consentsProcessingName;

  /// No description provided for @consentsCrossBorderName.
  ///
  /// In uz, this message translates to:
  /// **'Xorijga yuborish'**
  String get consentsCrossBorderName;

  /// No description provided for @consentsGiven.
  ///
  /// In uz, this message translates to:
  /// **'{date} berilgan'**
  String consentsGiven(String date);

  /// No description provided for @consentsWithdrawn.
  ///
  /// In uz, this message translates to:
  /// **'{date} qaytarib olingan'**
  String consentsWithdrawn(String date);

  /// No description provided for @consentsNotGiven.
  ///
  /// In uz, this message translates to:
  /// **'Berilmagan'**
  String get consentsNotGiven;

  /// No description provided for @consentsWithdrawTitle.
  ///
  /// In uz, this message translates to:
  /// **'Rozilikni qaytarib olasizmi?'**
  String get consentsWithdrawTitle;

  /// No description provided for @consentsWithdrawMessage.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim qo‘shish va stilist ishlamay qoladi, obrazlar sun’iy intellektsiz tanlanadi. Garderobingiz va saqlangan obrazlaringiz joyida qoladi.'**
  String get consentsWithdrawMessage;

  /// No description provided for @consentsWithdraw.
  ///
  /// In uz, this message translates to:
  /// **'Qaytarib olish'**
  String get consentsWithdraw;

  /// No description provided for @homeWearThis.
  ///
  /// In uz, this message translates to:
  /// **'Bugun shuni kiying'**
  String get homeWearThis;

  /// No description provided for @homeAskStylistAction.
  ///
  /// In uz, this message translates to:
  /// **'Stilistdan so‘rash'**
  String get homeAskStylistAction;

  /// No description provided for @commonView.
  ///
  /// In uz, this message translates to:
  /// **'Ko‘rish'**
  String get commonView;

  /// No description provided for @outfitsAnother.
  ///
  /// In uz, this message translates to:
  /// **'Boshqasi'**
  String get outfitsAnother;

  /// No description provided for @weatherButtonUnknown.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo: shahringizni tanlang'**
  String get weatherButtonUnknown;

  /// Read aloud for the weather button; temperature is tempSpoken.
  ///
  /// In uz, this message translates to:
  /// **'Ob-havo: {place}, {temperature}, {condition}'**
  String weatherButton(String place, String temperature, String condition);

  /// No description provided for @outfitItemCount.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{{count} ta kiyim}}'**
  String outfitItemCount(int count);

  /// No description provided for @outfitItemsForToday.
  ///
  /// In uz, this message translates to:
  /// **'{count, plural, other{{count} ta kiyim. Ob-havo va kunga mos.}}'**
  String outfitItemsForToday(int count);

  /// What an outfit is for, on its page; occasion is an occasion label.
  ///
  /// In uz, this message translates to:
  /// **'{occasion} uchun'**
  String outfitFor(String occasion);

  /// No description provided for @commonMore.
  ///
  /// In uz, this message translates to:
  /// **'Yana'**
  String get commonMore;

  /// No description provided for @wardrobeSearch.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim qidirish'**
  String get wardrobeSearch;

  /// No description provided for @wardrobeSearchClose.
  ///
  /// In uz, this message translates to:
  /// **'Qidiruvni yopish'**
  String get wardrobeSearchClose;

  /// No description provided for @wardrobeSearchNone.
  ///
  /// In uz, this message translates to:
  /// **'Hech narsa topilmadi'**
  String get wardrobeSearchNone;

  /// No description provided for @wardrobeSearchNoneBody.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim nomi, rangi yoki mavsumini yozib ko‘ring.'**
  String get wardrobeSearchNoneBody;

  /// No description provided for @wardrobeSeasonAll.
  ///
  /// In uz, this message translates to:
  /// **'Hamma mavsum'**
  String get wardrobeSeasonAll;

  /// No description provided for @itemColor.
  ///
  /// In uz, this message translates to:
  /// **'Rang'**
  String get itemColor;

  /// No description provided for @itemAllAttributes.
  ///
  /// In uz, this message translates to:
  /// **'Barcha xususiyatlar'**
  String get itemAllAttributes;

  /// No description provided for @itemMakeOutfit.
  ///
  /// In uz, this message translates to:
  /// **'Shu kiyim bilan obraz tuzish'**
  String get itemMakeOutfit;

  /// The number of garments beside the wardrobe title; shown may end in a plus.
  ///
  /// In uz, this message translates to:
  /// **'{shown} ta'**
  String wardrobeCountShort(String shown);

  /// day is dateDayMonth.
  ///
  /// In uz, this message translates to:
  /// **'Oxirgi marta {day}da kiyilgan'**
  String itemLastWorn(String day);

  /// No description provided for @signInPhoneLine.
  ///
  /// In uz, this message translates to:
  /// **'Kirish yoki ro‘yxatdan o‘tish uchun raqamingizni yozing.'**
  String get signInPhoneLine;

  /// No description provided for @signInEmailLine.
  ///
  /// In uz, this message translates to:
  /// **'Kirish yoki ro‘yxatdan o‘tish uchun emailingizni yozing.'**
  String get signInEmailLine;

  /// No description provided for @phoneGetSmsCode.
  ///
  /// In uz, this message translates to:
  /// **'SMS kod olish'**
  String get phoneGetSmsCode;

  /// No description provided for @profileStyleAndColors.
  ///
  /// In uz, this message translates to:
  /// **'Uslub va ranglar'**
  String get profileStyleAndColors;

  /// No description provided for @reminderOff.
  ///
  /// In uz, this message translates to:
  /// **'O‘chiq'**
  String get reminderOff;

  /// No description provided for @premiumTrialOffer.
  ///
  /// In uz, this message translates to:
  /// **'{days} kun bepul sinab ko‘ring'**
  String premiumTrialOffer(int days);

  /// No description provided for @premiumTrialOfferPlain.
  ///
  /// In uz, this message translates to:
  /// **'Bepul sinab ko‘ring'**
  String get premiumTrialOfferPlain;

  /// No description provided for @paywallTrialTitle.
  ///
  /// In uz, this message translates to:
  /// **'{days} kun bepul,\nkeyin o‘zingiz qaror qilasiz'**
  String paywallTrialTitle(int days);

  /// No description provided for @paywallTrialTitlePlain.
  ///
  /// In uz, this message translates to:
  /// **'Avval bepul,\nkeyin o‘zingiz qaror qilasiz'**
  String get paywallTrialTitlePlain;

  /// No description provided for @paywallBuyYearly.
  ///
  /// In uz, this message translates to:
  /// **'Yillik obuna bo‘lish'**
  String get paywallBuyYearly;

  /// No description provided for @paywallBuyMonthly.
  ///
  /// In uz, this message translates to:
  /// **'Oylik obuna bo‘lish'**
  String get paywallBuyMonthly;

  /// No description provided for @paywallEveryYear.
  ///
  /// In uz, this message translates to:
  /// **'har yil'**
  String get paywallEveryYear;

  /// No description provided for @paywallEveryMonth.
  ///
  /// In uz, this message translates to:
  /// **'har oy'**
  String get paywallEveryMonth;

  /// No description provided for @premiumLimitChat.
  ///
  /// In uz, this message translates to:
  /// **'Kuniga {count} ta stilist xabari'**
  String premiumLimitChat(int count);

  /// No description provided for @premiumLimitChoice.
  ///
  /// In uz, this message translates to:
  /// **'Kuniga {count} ta stilist tanlovi'**
  String premiumLimitChoice(int count);

  /// No description provided for @premiumLimitClothes.
  ///
  /// In uz, this message translates to:
  /// **'Kuniga {count} ta kiyim tahlili'**
  String premiumLimitClothes(int count);

  /// No description provided for @premiumLimitColor.
  ///
  /// In uz, this message translates to:
  /// **'Kuniga {count} ta rang tahlili'**
  String premiumLimitColor(int count);

  /// No description provided for @premiumLimitChecks.
  ///
  /// In uz, this message translates to:
  /// **'Kuniga {count} ta xarid tekshiruvi'**
  String premiumLimitChecks(int count);

  /// No description provided for @premiumLimitFree.
  ///
  /// In uz, this message translates to:
  /// **'Bepulda {count} ta'**
  String premiumLimitFree(int count);

  /// No description provided for @telegramToSms.
  ///
  /// In uz, this message translates to:
  /// **'SMS kod bilan kirish'**
  String get telegramToSms;

  /// Under the title of the buying check's first page.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kondagi yoki internetdagi kiyim rasmini bering. Garderobingizga mosligini aytamiz.'**
  String get buyingIntro;

  /// No description provided for @buyingCamera.
  ///
  /// In uz, this message translates to:
  /// **'Suratga olish'**
  String get buyingCamera;

  /// No description provided for @buyingLeft.
  ///
  /// In uz, this message translates to:
  /// **'Bugun yana {count} ta tekshiruv qoldi'**
  String buyingLeft(int count);

  /// No description provided for @buyingNoneLeft.
  ///
  /// In uz, this message translates to:
  /// **'Bugungi tekshiruvlar tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.'**
  String get buyingNoneLeft;

  /// No description provided for @buyingRecent.
  ///
  /// In uz, this message translates to:
  /// **'Oxirgi tekshiruvlar'**
  String get buyingRecent;

  /// No description provided for @buyingRecentKept.
  ///
  /// In uz, this message translates to:
  /// **'7 kun saqlanadi'**
  String get buyingRecentKept;

  /// No description provided for @buyingRecentFailed.
  ///
  /// In uz, this message translates to:
  /// **'Oxirgi tekshiruvlar ochilmadi.'**
  String get buyingRecentFailed;

  /// No description provided for @buyingStateAnalysing.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirilmoqda'**
  String get buyingStateAnalysing;

  /// No description provided for @buyingStateFailed.
  ///
  /// In uz, this message translates to:
  /// **'Tahlil qilinmadi'**
  String get buyingStateFailed;

  /// No description provided for @buyingStateUnclear.
  ///
  /// In uz, this message translates to:
  /// **'Aniqlanmadi'**
  String get buyingStateUnclear;

  /// No description provided for @buyingTooMany.
  ///
  /// In uz, this message translates to:
  /// **'Oldingi tekshiruvlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.'**
  String get buyingTooMany;

  /// No description provided for @buyingWaitTitle.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingiz bilan solishtiryapmiz'**
  String get buyingWaitTitle;

  /// No description provided for @buyingStepSending.
  ///
  /// In uz, this message translates to:
  /// **'Rasm yuklanmoqda'**
  String get buyingStepSending;

  /// No description provided for @buyingStepSent.
  ///
  /// In uz, this message translates to:
  /// **'Rasm yuklandi'**
  String get buyingStepSent;

  /// No description provided for @buyingStepRecognise.
  ///
  /// In uz, this message translates to:
  /// **'Kiyim aniqlanmoqda'**
  String get buyingStepRecognise;

  /// No description provided for @buyingStepOutfits.
  ///
  /// In uz, this message translates to:
  /// **'Obrazlar tuziladi'**
  String get buyingStepOutfits;

  /// Screen readers: the photo on the waiting page.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirilayotgan kiyim'**
  String get buyingPhoto;

  /// No description provided for @buyingKeptTitle.
  ///
  /// In uz, this message translates to:
  /// **'Shu rasm tekshirilsinmi?'**
  String get buyingKeptTitle;

  /// No description provided for @buyingKeptBody.
  ///
  /// In uz, this message translates to:
  /// **'Ilova yopilib qolganda olgan rasmingiz saqlanib qoldi. U hali yuborilmagan.'**
  String get buyingKeptBody;

  /// No description provided for @buyingSend.
  ///
  /// In uz, this message translates to:
  /// **'Tekshirishga yuborish'**
  String get buyingSend;

  /// No description provided for @buyingSendFailed.
  ///
  /// In uz, this message translates to:
  /// **'Rasm yuborilmadi'**
  String get buyingSendFailed;

  /// No description provided for @buyingResend.
  ///
  /// In uz, this message translates to:
  /// **'Qayta yuborish'**
  String get buyingResend;

  /// No description provided for @buyingOtherPhoto.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa rasm tanlash'**
  String get buyingOtherPhoto;

  /// No description provided for @buyingRetryCost.
  ///
  /// In uz, this message translates to:
  /// **'Qayta urinish bugungi tekshiruvlardan birini oladi.'**
  String get buyingRetryCost;

  /// No description provided for @buyingUnclearTitle.
  ///
  /// In uz, this message translates to:
  /// **'Bitta kiyim aniq ko‘rinmadi'**
  String get buyingUnclearTitle;

  /// No description provided for @buyingUnclearBody.
  ///
  /// In uz, this message translates to:
  /// **'Bitta kiyimni yaqinroqdan suratga oling yoki rasmni qirqing.'**
  String get buyingUnclearBody;

  /// No description provided for @buyingTipOne.
  ///
  /// In uz, this message translates to:
  /// **'Kadrda bitta kiyim bo‘lsin'**
  String get buyingTipOne;

  /// No description provided for @buyingTipLight.
  ///
  /// In uz, this message translates to:
  /// **'Yorug‘ joyda oling'**
  String get buyingTipLight;

  /// No description provided for @buyingTipCrop.
  ///
  /// In uz, this message translates to:
  /// **'Skrinshotdan ortiqcha joyni qirqing'**
  String get buyingTipCrop;

  /// No description provided for @buyingRetake.
  ///
  /// In uz, this message translates to:
  /// **'Qayta suratga olish'**
  String get buyingRetake;

  /// No description provided for @buyingWrong.
  ///
  /// In uz, this message translates to:
  /// **'Noto‘g‘ri tanidimi?'**
  String get buyingWrong;

  /// What was recognised: "Ustki kiyim, klassik uslub". The style is a wire value of the contract.
  ///
  /// In uz, this message translates to:
  /// **'{type}, {style, select, casual{kundalik uslub} smart_casual{smart-casual uslub} formal{rasmiy uslub} sporty{sport uslubi} bohemian{bogema uslubi} minimal{minimalist uslub} streetwear{ko‘cha uslubi} classic{klassik uslub} preppy{preppi uslubi} other{boshqa uslub}}'**
  String buyingStyleLine(String type, String style);

  /// No description provided for @buyingWithYours.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimlaringiz bilan'**
  String get buyingWithYours;

  /// Screen readers: one outfit with the checked garment.
  ///
  /// In uz, this message translates to:
  /// **'{number}-obraz'**
  String buyingOutfit(int number);

  /// No description provided for @buyingWhy.
  ///
  /// In uz, this message translates to:
  /// **'Nega shunday'**
  String get buyingWhy;

  /// No description provided for @buyingGapTitle.
  ///
  /// In uz, this message translates to:
  /// **'Bo‘shliqni to‘ldiradi'**
  String get buyingGapTitle;

  /// No description provided for @buyingGapSeason.
  ///
  /// In uz, this message translates to:
  /// **'Bu mavsum uchun {kind, select, top{ko‘ylagingiz} bottom{shimingiz} shoes{poyabzalingiz} outerwear{ustki kiyimingiz} other{kiyimingiz}} yetishmayapti.'**
  String buyingGapSeason(String kind);

  /// No description provided for @buyingGapKind.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingizda {kind, select, top{ko‘ylak} bottom{shim} shoes{poyabzal} outerwear{ustki kiyim} other{bunday kiyim}} yetishmayapti.'**
  String buyingGapKind(String kind);

  /// No description provided for @buyingUniqueTitle.
  ///
  /// In uz, this message translates to:
  /// **'O‘xshashi yo‘q'**
  String get buyingUniqueTitle;

  /// No description provided for @buyingUniqueBody.
  ///
  /// In uz, this message translates to:
  /// **'Garderobingizda bunga o‘xshash kiyim topilmadi.'**
  String get buyingUniqueBody;

  /// No description provided for @buyingStyleTitle.
  ///
  /// In uz, this message translates to:
  /// **'Uslubingizga mos'**
  String get buyingStyleTitle;

  /// No description provided for @buyingStyleNear.
  ///
  /// In uz, this message translates to:
  /// **'Bu kiyim siz yoqtiradigan uslubga yaqin.'**
  String get buyingStyleNear;

  /// No description provided for @buyingStyleBody.
  ///
  /// In uz, this message translates to:
  /// **'Siz ko‘proq {style, select, casual{kundalik} smart_casual{smart-casual} formal{rasmiy} sporty{sport uslubidagi} bohemian{bogema uslubidagi} minimal{minimalist} streetwear{ko‘cha uslubidagi} classic{klassik} preppy{preppi uslubidagi} other{shu uslubdagi}} kiyimlarni tanlaysiz.'**
  String buyingStyleBody(String style);

  /// No description provided for @buyingMissingTitle.
  ///
  /// In uz, this message translates to:
  /// **'Obrazga nima yetishmayapti'**
  String get buyingMissingTitle;

  /// Under the checked garment; the type in lower case ("ko‘ylak").
  ///
  /// In uz, this message translates to:
  /// **'Yangi {type}'**
  String buyingNewKind(String type);

  /// No description provided for @buyingHave.
  ///
  /// In uz, this message translates to:
  /// **'Sizda bor'**
  String get buyingHave;

  /// No description provided for @buyingKindMissing.
  ///
  /// In uz, this message translates to:
  /// **'{kind, select, top{Ko‘ylak yo‘q} bottom{Shim yo‘q} shoes{Poyabzal yo‘q} outerwear{Ustki kiyim yo‘q} other{Kiyim yo‘q}}'**
  String buyingKindMissing(String kind);

  /// No description provided for @buyingMissingHint.
  ///
  /// In uz, this message translates to:
  /// **'{kind, select, top{Ko‘ylagingiz} bottom{Shimingiz} shoes{Poyabzalingiz} outerwear{Ustki kiyimingiz} other{Shunday kiyimingiz}} bor bo‘lsa, uni garderobga qo‘shing: xulosa o‘zi yangilanadi.'**
  String buyingMissingHint(String kind);

  /// No description provided for @buyingAddKind.
  ///
  /// In uz, this message translates to:
  /// **'{kind, select, top{Ko‘ylak qo‘shish} bottom{Shim qo‘shish} shoes{Poyabzal qo‘shish} outerwear{Ustki kiyim qo‘shish} other{Kiyim qo‘shish}}'**
  String buyingAddKind(String kind);

  /// No description provided for @buyingCompare.
  ///
  /// In uz, this message translates to:
  /// **'Solishtiring'**
  String get buyingCompare;

  /// No description provided for @buyingInStore.
  ///
  /// In uz, this message translates to:
  /// **'Do‘konda'**
  String get buyingInStore;

  /// How many items of the same type the user has; the type in lower case ("sviter").
  ///
  /// In uz, this message translates to:
  /// **'Garderobingizda hozir {count} ta {type} bor.'**
  String buyingSameKind(int count, String type);

  /// No description provided for @buyingBought.
  ///
  /// In uz, this message translates to:
  /// **'Sotib oldim, garderobga qo‘sh'**
  String get buyingBought;

  /// No description provided for @buyingAnother.
  ///
  /// In uz, this message translates to:
  /// **'Boshqasini tekshirish'**
  String get buyingAnother;

  /// No description provided for @buyingInWardrobe.
  ///
  /// In uz, this message translates to:
  /// **'Garderobda ko‘rish'**
  String get buyingInWardrobe;

  /// No description provided for @buyingDeleteTitle.
  ///
  /// In uz, this message translates to:
  /// **'Tekshiruv o‘chirilsinmi?'**
  String get buyingDeleteTitle;

  /// No description provided for @buyingDeleteBody.
  ///
  /// In uz, this message translates to:
  /// **'Rasm va xulosa o‘chadi. Garderobingizdagi kiyimlar o‘zgarmaydi.'**
  String get buyingDeleteBody;

  /// No description provided for @buyingGone.
  ///
  /// In uz, this message translates to:
  /// **'Bu tekshiruv topilmadi. U o‘chirilgan bo‘lishi mumkin.'**
  String get buyingGone;

  /// No description provided for @buyingEditTitle.
  ///
  /// In uz, this message translates to:
  /// **'Tuzatish'**
  String get buyingEditTitle;

  /// No description provided for @buyingEditBody.
  ///
  /// In uz, this message translates to:
  /// **'Turi yoki rangini to‘g‘rilang. Xulosa shu zahoti yangilanadi, kunlik tekshiruv sarflanmaydi.'**
  String get buyingEditBody;

  /// No description provided for @buyingEditKind.
  ///
  /// In uz, this message translates to:
  /// **'Turi'**
  String get buyingEditKind;

  /// No description provided for @buyingEditColor.
  ///
  /// In uz, this message translates to:
  /// **'Asosiy rangi'**
  String get buyingEditColor;

  /// No description provided for @buyingEditPattern.
  ///
  /// In uz, this message translates to:
  /// **'Naqshi'**
  String get buyingEditPattern;

  /// No description provided for @buyingOtherKind.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa tur'**
  String get buyingOtherKind;

  /// No description provided for @buyingOtherColor.
  ///
  /// In uz, this message translates to:
  /// **'Boshqa rang'**
  String get buyingOtherColor;

  /// No description provided for @buyingWordSweater.
  ///
  /// In uz, this message translates to:
  /// **'Sviter'**
  String get buyingWordSweater;

  /// No description provided for @buyingWordWindbreaker.
  ///
  /// In uz, this message translates to:
  /// **'Vetrovka'**
  String get buyingWordWindbreaker;

  /// No description provided for @buyingWordPlain.
  ///
  /// In uz, this message translates to:
  /// **'Bir xil rang'**
  String get buyingWordPlain;

  /// The "+" button's sheet.
  ///
  /// In uz, this message translates to:
  /// **'Nima qilamiz?'**
  String get addSheetTitle;

  /// No description provided for @addSheetOwn.
  ///
  /// In uz, this message translates to:
  /// **'Kiyimimni qo‘shish'**
  String get addSheetOwn;

  /// No description provided for @addSheetOwnBody.
  ///
  /// In uz, this message translates to:
  /// **'O‘zimda bor kiyimni garderobga qo‘shaman'**
  String get addSheetOwnBody;

  /// No description provided for @addSheetCheck.
  ///
  /// In uz, this message translates to:
  /// **'Do‘kondagi kiyimni tekshirish'**
  String get addSheetCheck;

  /// No description provided for @addSheetCheckBody.
  ///
  /// In uz, this message translates to:
  /// **'Olishdan oldin menga mosligini bilaman'**
  String get addSheetCheckBody;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'ru', 'uz'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
    case 'uz':
      return AppLocalizationsUz();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
