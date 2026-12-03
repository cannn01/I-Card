import 'package:icard/design/ui_copy.dart';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

abstract final class IcardTokens {
  static const indigo = Color(0xff2a2450);
  static const plum = Color(0xff503880);
  static const violet = Color(0xff8656c6);
  static const forest = Color(0xff215f4e);
  static const primary = Color(0xff5340a1);
  static const ink = Color(0xff182b26);
  static const paper = Color(0xfff5f3ff);
  static const surface = Color(0xfffdfcff);
  static const mint = Color(0xffe7defa);
  static const peach = Color(0xfffdd594);
  static const lavender = Color(0xffeee7f8);
  static const line = Color(0xffe1daef);
  static const muted = Color(0xff625d6d);
  static const white = Colors.white;
  static const bright = Color(0xfffff4dd);
  static const titleInk = Color(0xff251c3b);
  static const secondaryInk = Color(0xff665e76);
  static const selectedLilac = Color(0xffeee8fa);
  static const panelStroke = Color(0xffe9e4ee);
  static const horizonMoss = Color(0xff527b6d);
  static const horizonNight = Color(0xff133240);
  static const atelierGlow = Color(0xffcbb5ff);
  static const atelierInk = Color(0xff2c2350);
  static const atelierPaper = Color(0xffe1d3fe);
  static const editorialInk = Color(0xff293c32);
  static const editorialPaper = Color(0xfff3edde);
  static const editorialLabel = Color(0xff5d6e57);
  static const editorialRule = Color(0xff8c9b70);
  static const editorialPanel = Color(0xffd7dfc9);
  static const editorialDivider = Color(0xffb7c2a5);
  static const horizonLightTint = Color(0x19040c13);
  static const horizonDeepTint = Color(0xef0a2026);
  static const horizonPaper = Color(0xfff3efdc);
  static const horizonTag = Color(0xfff7efc8);
  static const signalPaper = Color(0xffffead9);
  static const signalLabel = Color(0xff743923);
  static const signalInk = Color(0xff492419);
  static const signalCoral = Color(0xffff9d73);
  static const signalInitialInk = Color(0xff642713);
  static const portraitInk = Color(0xff24394a);
  static const portraitPaper = Color(0xffcceaf0);
  static const portraitInitialInk = Color(0xff223845);
  static const signatureGold = Color(0xffeec887);
  static const signatureInk = Color(0xff201e1e);
  static const signaturePaper = Color(0xfffaf0de);
  static const atelierArcLight = Color(0xff855cc3);
  static const atelierArcDark = Color(0xff443174);
  static const atelierArcStroke = Color(0x44ecddff);
  static const editorialArc = Color(0xffc4d3b5);
  static const editorialArcDark = Color(0xffa9bc99);
  static const signalRibbon = Color(0xffa34731);
  static const signalRibbonLight = Color(0xffec865b);
  static const portraitArc = Color(0xff386879);
  static const portraitArcLight = Color(0xff518590);
  static const signatureRule = Color(0xffb88e5b);
  static const templatePad = Color(0xffeeeae3);
  static const templateCheck = Color(0xff553a9b);
  static const profileStroke = Color(0xffe0d7ef);
  static const profileButton = Color(0xfffffcf5);
  static const profilePill = Color(0xfff0eafa);
  static const canvasSurface = Color(0xffede8f2);
  static const canvasStroke = Color(0xffe5dceb);
  static const small = 14.0;
  static const medium = 20.0;
  static const large = 27.0;
  static const masthead = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [indigo, plum, violet],
  );
  static const botanical = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xff17362f), forest, Color(0xff6d9379)],
  );
  static const sunset = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xff633328), Color(0xffa06149), Color(0xffdb9d67)],
  );
  static const shade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x0c000000), Color(0xb8191430)],
  );
}

@immutable
class IcardDepth extends ThemeExtension<IcardDepth> {
  const IcardDepth({required this.soft, required this.lifted});
  final List<BoxShadow> soft;
  final List<BoxShadow> lifted;

  @override
  IcardDepth copyWith({List<BoxShadow>? soft, List<BoxShadow>? lifted}) =>
      IcardDepth(soft: soft ?? this.soft, lifted: lifted ?? this.lifted);
  @override
  IcardDepth lerp(covariant IcardDepth? other, double t) => other == null
      ? this
      : IcardDepth(
          soft: BoxShadow.lerpList(soft, other.soft, t)!,
          lifted: BoxShadow.lerpList(lifted, other.lifted, t)!,
        );
}

const depth = IcardDepth(
  soft: [
    BoxShadow(color: Color(0x101d2520), blurRadius: 17, offset: Offset(0, 7)),
    BoxShadow(color: Color(0x091d2520), blurRadius: 4, offset: Offset(0, 1)),
  ],
  lifted: [
    BoxShadow(color: Color(0x302a2450), blurRadius: 29, offset: Offset(0, 15)),
    BoxShadow(color: Color(0x162a2450), blurRadius: 7, offset: Offset(0, 3)),
  ],
);

ThemeData buildIcardTheme() {
  const t = IcardTokens.ink;
  final colors = ColorScheme.fromSeed(seedColor: IcardTokens.primary).copyWith(
    primary: IcardTokens.primary,
    onPrimary: IcardTokens.white,
    surface: IcardTokens.surface,
    onSurface: t,
    outline: IcardTokens.line,
    secondaryContainer: IcardTokens.mint,
    onSecondaryContainer: t,
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(IcardTokens.small),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(IcardTokens.small),
    borderSide: const BorderSide(color: IcardTokens.line),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Be Vietnam Pro',
    colorScheme: colors,
    scaffoldBackgroundColor: Colors.transparent,
    extensions: const [depth],
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: t,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontFamily: 'Be Vietnam Pro',
        color: t,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        side: const BorderSide(color: IcardTokens.line),
        backgroundColor: IcardTokens.surface,
        shape: shape,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      color: IcardTokens.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IcardTokens.medium),
        side: const BorderSide(color: IcardTokens.line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: IcardTokens.indigo,
      contentTextStyle: const TextStyle(
        color: IcardTokens.white,
        fontFamily: 'Be Vietnam Pro',
      ),
      shape: shape,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: IcardTokens.surface,
      border: border,
      enabledBorder: border,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
    ),
  );
}

class IcardBackdrop extends StatelessWidget {
  const IcardBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffeee6ff), Color(0xfff7f5ff), Color(0xffe6f1fa)],
        stops: [0, .52, 1],
      ),
    ),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(.96, -.84),
          radius: .63,
          colors: [Color(0xccffd8b7), Color(0x00ffd8b7)],
        ),
      ),
      child: child,
    ),
  );
}

class IcardContactActions extends StatelessWidget {
  const IcardContactActions({super.key, required this.actions});
  final List<(IconData, String, VoidCallback?)> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (actions.isEmpty) return const SizedBox.shrink();
      const gap = 8.0;
      const textStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      );
      var minimum = 84.0;
      for (final (_, label, _) in actions) {
        painter.text = TextSpan(
          text: label,
          style: DefaultTextStyle.of(context).style.merge(textStyle),
        );
        painter.layout();
        if (painter.width + 20 > minimum) minimum = painter.width + 20;
      }
      painter.dispose();
      final columns =
          constraints.maxWidth >= (minimum + gap) * actions.length - gap
          ? actions.length
          : constraints.maxWidth >= minimum * 2 + gap
          ? 2
          : 1;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (icon, label, onPressed) in actions)
            SizedBox(
              width: width,
              child: OutlinedButton(
                onPressed: onPressed,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 9,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 21),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle,
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class IcardMark extends StatelessWidget {
  const IcardMark({super.key, this.size = 34});
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/brand/icard-mark.svg',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class IcardPass extends CustomPainter {
  const IcardPass();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = IcardTokens.white.withValues(alpha: .18);
    final center = Offset(size.width * .92, size.height * .16);
    for (final radius in [40.0, 66.0, 96.0, 130.0, 170.0]) {
      canvas.drawCircle(center, radius, stroke);
    }
  }

  @override
  bool shouldRepaint(IcardPass oldDelegate) => false;
}

class IcardSkeleton extends StatelessWidget {
  const IcardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: UiCopy.dangTai,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
      child: Column(
        children: [
          for (final width in [1.0, .86, .72])
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: width,
                  child: Container(
                    height: 41,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [IcardTokens.mint, IcardTokens.surface],
                      ),
                      borderRadius: BorderRadius.circular(IcardTokens.small),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
