import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/l10n/language_rebuild.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Reads its text outside the `Localizations`, as a domain value's label.
class _Label extends StatelessWidget {
  const _Label();

  @override
  Widget build(BuildContext context) => Text(AppStrings.current.commonCancel);
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var taps = 0;

  @override
  Widget build(BuildContext context) => TextButton(onPressed: () => setState(() => taps++), child: Text('$taps'));
}

void main() {
  tearDown(() => AppStrings.use(const Locale('uz')));

  Widget app(Locale locale) => MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
    builder: (context, child) => LanguageRebuild(child: child!),
    home: const Scaffold(body: Column(children: [_Label(), _Counter()])),
  );

  testWidgets('a language change rebuilds a text read outside the Localizations, state kept', (tester) async {
    AppStrings.use(const Locale('uz'));
    await tester.pumpWidget(app(const Locale('uz')));
    await tester.pumpAndSettle();
    expect(find.text('Bekor qilish'), findsOneWidget);
    await tester.tap(find.text('0'));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    AppStrings.use(const Locale('ru'));
    await tester.pumpWidget(app(const Locale('ru')));
    await tester.pumpAndSettle();
    expect(find.text('Отмена'), findsOneWidget, reason: 'the const label built again');
    expect(find.text('1'), findsOneWidget, reason: 'the state is kept');
  });
}
