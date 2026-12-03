import 'package:flutter/services.dart';

import 'design/icard_theme.dart';

import 'package:material_ui/material_ui.dart';

import 'features/cards/cards_page.dart';
import 'l10n/app_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ICardApp());
}

class ICardApp extends StatelessWidget {
  const ICardApp({super.key, this.locale = const Locale('vi')});
  final Locale locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'I-card',
      locale: locale,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildIcardTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
        child: IcardBackdrop(child: child!),
      ),
      home: const CardsPage(),
    );
  }
}
