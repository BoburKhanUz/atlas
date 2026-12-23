import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// What a test's own `MaterialApp` needs to show the app's texts as the app
/// does (docs/plan/M3.md): Uzbek, the app's and Flutter's own texts.
const testLocale = Locale('uz');
const testLocalizationsDelegates = [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates];
const testSupportedLocales = AppLocalizations.supportedLocales;
