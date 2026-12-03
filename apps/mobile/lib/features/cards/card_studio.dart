part of 'cards_page.dart';

const _plum = IcardTokens.titleInk;
const _muted = IcardTokens.secondaryInk;
const _lavender = IcardTokens.selectedLilac;
const _stroke = IcardTokens.panelStroke;

class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.name,
    this.details = '',
    this.company = '',
    this.design,
    this.url,
  });

  final String name;
  final String details;
  final String company;
  final CardDesign? design;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final style = design ?? CardDesign.fromJson(null);
    final tall = style.layout == CardLayout.portrait;
    final size = tall ? const Size(360, 440) : const Size(600, 350);
    return Semantics(
      image: true,
      label: [
        style.layout.label,
        name,
        details,
        company,
      ].where((value) => value.isNotEmpty).join(' · '),
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: size.aspectRatio,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: size,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: MediaQuery.withNoTextScaling(
                child: _CardArtwork(face: this, design: style),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardArtwork extends StatelessWidget {
  const _CardArtwork({required this.face, required this.design});
  final _CardFace face;
  final CardDesign design;

  String get name => face.name.trim().isEmpty ? UiCopy.tenCuaBan : face.name;
  String get role =>
      [face.details, face.company].where((text) => text.isNotEmpty).join(' · ');
  String get organization => face.company.isEmpty ? UiCopy.iCard : face.company;

  Widget _image(Uint8List bytes, {Alignment alignment = Alignment.center}) =>
      Image.memory(
        bytes,
        fit: BoxFit.cover,
        alignment: alignment,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.expand(),
      );

  Widget _mark(
    Color background,
    Color ink, {
    double size = 74,
    double radius = 20,
  }) {
    final letter = name.trim().characters.firstOrNull?.toUpperCase() ?? 'I';
    final bytes = design.portrait;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: background,
        child: SizedBox.square(
          dimension: size,
          child: bytes != null
              ? _image(bytes, alignment: const Alignment(0, -0.2))
              : Center(
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontSize: size * .46,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _identity(
    Color ink, {
    bool serif = false,
    TextAlign align = TextAlign.left,
    double size = 52,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: align == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: TextStyle(
          color: ink,
          fontSize: size,
          height: 1.01,
          letterSpacing: -1.8,
          fontWeight: serif ? FontWeight.w500 : FontWeight.w800,
          fontFamily: serif ? 'serif' : null,
        ),
      ),
      if (role.isNotEmpty) ...[
        const SizedBox(height: 9),
        Text(
          role,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
            color: ink.withValues(alpha: .83),
            fontSize: 21,
            height: 1.2,
          ),
        ),
      ],
    ],
  );

  Widget _label(String text, Color ink) => Text(
    text.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: ink,
      fontSize: 16,
      letterSpacing: 2,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _tagline(Color ink) {
    final text = design.extras['tagline'];
    return (text == null || text.isEmpty)
        ? const SizedBox.shrink()
        : Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink,
              fontSize: 17,
              fontWeight: FontWeight.w500,
            ),
          );
  }

  Widget _qr({double size = 86}) {
    final url = face.url;
    if (url == null || !design.showQr) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: QrImageView(
        data: url,
        size: size,
        padding: const EdgeInsets.all(9),
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      ),
    );
  }

  Widget _cover() {
    final bytes = design.cover;
    if (bytes != null) return _image(bytes);
    return Image.asset(
      'assets/horizon.jpg',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [IcardTokens.horizonMoss, IcardTokens.horizonNight],
          ),
        ),
      ),
    );
  }

  Widget _atelier() {
    const glow = IcardTokens.atelierGlow;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: IcardTokens.atelierInk),
        const CustomPaint(painter: _TemplateMotif(CardLayout.atelier)),
        Positioned(
          left: 34,
          top: 33,
          right: 124,
          child: Row(
            children: [
              _mark(glow, _plum, size: 71),
              const SizedBox(width: 16),
              Expanded(child: _label(organization, IcardTokens.atelierPaper)),
            ],
          ),
        ),
        Positioned(
          left: 34,
          bottom: 42,
          right: 110,
          child: _identity(Colors.white, size: 53),
        ),
        Positioned(right: 30, bottom: 32, child: _qr()),
      ],
    );
  }

  Widget _editorial() {
    const ink = IcardTokens.editorialInk;
    const paper = IcardTokens.editorialPaper;
    return ColoredBox(
      color: paper,
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(38, 32, 24, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(organization, IcardTokens.editorialLabel),
                  const Spacer(),
                  _identity(ink, serif: true, size: 51),
                  const SizedBox(height: 20),
                  Container(
                    width: 65,
                    height: 3,
                    color: IcardTokens.editorialRule,
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: 194,
            decoration: const BoxDecoration(
              color: IcardTokens.editorialPanel,
              border: Border(
                left: BorderSide(color: IcardTokens.editorialDivider),
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(
                  painter: _TemplateMotif(CardLayout.editorial),
                ),
                Align(
                  alignment: const Alignment(0, -.33),
                  child: _mark(ink, paper, size: 91, radius: 50),
                ),
                Positioned(bottom: 26, right: 54, child: _qr(size: 82)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _horizon() => Stack(
    fit: StackFit.expand,
    children: [
      _cover(),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [IcardTokens.horizonLightTint, IcardTokens.horizonDeepTint],
            stops: [0, .73],
          ),
        ),
      ),
      Positioned(
        left: 33,
        top: 30,
        right: 135,
        child: Row(
          children: [
            if (design.portrait != null) ...[
              _mark(IcardTokens.horizonPaper, _plum, size: 56, radius: 14),
              const SizedBox(width: 13),
            ],
            Expanded(child: _label(organization, IcardTokens.horizonPaper)),
          ],
        ),
      ),
      Positioned(
        left: 33,
        bottom: 32,
        right: 130,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _identity(Colors.white, size: 51),
            const SizedBox(height: 12),
            _tagline(IcardTokens.horizonTag),
          ],
        ),
      ),
      Positioned(right: 28, bottom: 32, child: _qr()),
    ],
  );

  Widget _signal() => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: IcardTokens.signalPaper),
      const CustomPaint(painter: _TemplateMotif(CardLayout.signal)),
      Positioned(
        top: 27,
        left: 31,
        right: 190,
        child: _label(organization, IcardTokens.signalLabel),
      ),
      Positioned(
        bottom: 47,
        left: 32,
        right: 140,
        child: _identity(IcardTokens.signalInk, size: 54),
      ),
      Positioned(
        top: 31,
        right: 32,
        child: _mark(IcardTokens.signalCoral, IcardTokens.signalInitialInk),
      ),
      Positioned(bottom: 26, right: 28, child: _qr()),
    ],
  );

  Widget _portrait() => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: IcardTokens.portraitInk),
      const CustomPaint(painter: _TemplateMotif(CardLayout.portrait)),
      if (design.cover case final bytes?)
        Positioned.fill(bottom: 215, child: _image(bytes)),
      const Positioned.fill(
        bottom: 165,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, IcardTokens.portraitInk],
            ),
          ),
        ),
      ),
      Positioned(
        left: 28,
        right: 28,
        top: 67,
        child: Column(
          children: [
            _mark(
              IcardTokens.portraitPaper,
              IcardTokens.portraitInitialInk,
              size: 103,
              radius: 54,
            ),
            const SizedBox(height: 19),
            _identity(Colors.white, align: TextAlign.center, size: 42),
          ],
        ),
      ),
      Positioned(
        bottom: 22,
        left: 0,
        right: 0,
        child: Center(child: _qr(size: 78)),
      ),
    ],
  );

  Widget _signature() {
    const gold = IcardTokens.signatureGold;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: IcardTokens.signatureInk),
        const CustomPaint(painter: _TemplateMotif(CardLayout.signature)),
        Positioned(
          left: 102,
          right: 102,
          top: 37,
          child: Center(child: _label(organization, gold)),
        ),
        Positioned(
          left: 39,
          right: 39,
          top: 109,
          child: _identity(
            IcardTokens.signaturePaper,
            serif: true,
            align: TextAlign.center,
            size: 55,
          ),
        ),
        if (design.portrait != null)
          Positioned(
            top: 35,
            left: 38,
            child: _mark(gold, _plum, size: 52, radius: 13),
          ),
        Positioned(left: 40, bottom: 27, right: 124, child: _tagline(gold)),
        Positioned(right: 28, bottom: 22, child: _qr(size: 76)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => switch (design.layout) {
    CardLayout.atelier => _atelier(),
    CardLayout.editorial => _editorial(),
    CardLayout.horizon => _horizon(),
    CardLayout.signal => _signal(),
    CardLayout.portrait => _portrait(),
    CardLayout.signature => _signature(),
  };
}

class _TemplateMotif extends CustomPainter {
  const _TemplateMotif(this.layout);
  final CardLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    switch (layout) {
      case CardLayout.atelier:
        final halo = Paint()
          ..shader = const LinearGradient(
            colors: [IcardTokens.atelierArcLight, IcardTokens.atelierArcDark],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ).createShader(Offset.zero & size);
        canvas.drawOval(
          Rect.fromLTWH(w * .53, -h * .73, w * .71, h * 1.51),
          halo,
        );
        final stroke = Paint()
          ..color = IcardTokens.atelierArcStroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        for (final radius in [103.0, 139.0, 178.0, 218.0, 259.0]) {
          canvas.drawCircle(Offset(w * .91, 20), radius, stroke);
        }
      case CardLayout.editorial:
        final paint = Paint()..color = IcardTokens.editorialArc;
        canvas.drawOval(
          Rect.fromLTWH(-w * .32, h * .29, w * 1.57, h * .69),
          paint,
        );
        paint.color = IcardTokens.editorialArcDark;
        canvas.drawOval(Rect.fromLTWH(w * .36, -80, w, h * .71), paint);
      case CardLayout.signal:
        final paint = Paint()..color = IcardTokens.signalRibbon;
        canvas.drawPath(
          Path()
            ..moveTo(w * .68, 0)
            ..lineTo(w, 0)
            ..lineTo(w, h)
            ..lineTo(w * .92, h)
            ..close(),
          paint,
        );
        paint.color = IcardTokens.signalRibbonLight;
        canvas.drawPath(
          Path()
            ..moveTo(w * .57, 0)
            ..lineTo(w * .67, 0)
            ..lineTo(w * .91, h)
            ..lineTo(w * .82, h)
            ..close(),
          paint,
        );
      case CardLayout.portrait:
        final paint = Paint()..color = IcardTokens.portraitArc;
        canvas.drawOval(Rect.fromLTWH(-50, -200, w + 100, 460), paint);
        paint.color = IcardTokens.portraitArcLight;
        canvas.drawOval(Rect.fromLTWH(-160, -209, w + 166, 360), paint);
      case CardLayout.signature:
        final paint = Paint()
          ..color = IcardTokens.signatureRule
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(13, 13, w - 26, h - 26),
            const Radius.circular(13),
          ),
          paint,
        );
        canvas.drawLine(
          Offset(w * .41, h * .22),
          Offset(w * .59, h * .22),
          paint,
        );
        canvas.drawLine(
          Offset(w * .41, h * .77),
          Offset(w * .59, h * .77),
          paint,
        );
      case CardLayout.horizon:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _TemplateMotif other) => other.layout != layout;
}

class _LayoutGallery extends StatelessWidget {
  const _LayoutGallery({
    required this.selected,
    required this.onSelect,
    this.hero = false,
  });
  final bool hero;
  final CardLayout selected;
  final ValueChanged<CardLayout>? onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 520 ? 3 : 2;
      const gap = 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final layout in CardLayout.values)
            SizedBox(
              width: width,
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                decoration: BoxDecoration(
                  boxShadow: selected == layout ? depth.lifted : depth.soft,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Material(
                  color: selected == layout ? _lavender : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(17),
                    side: BorderSide(
                      color: selected == layout ? IcardTokens.violet : _stroke,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onSelect == null ? null : () => onSelect!(layout),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 1.65,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: IcardTokens.templatePad,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(child: _templateArtwork(layout)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  layout.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: _plum,
                                  ),
                                ),
                              ),
                              if (selected == layout)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 17,
                                  color: IcardTokens.templateCheck,
                                ),
                            ],
                          ),
                          Text(
                            layout.description,
                            style: const TextStyle(fontSize: 11, color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
  Widget _templateArtwork(CardLayout layout) {
    final artwork = _CardFace(
      name: 'Mai An',
      details: UiCopy.giamDocSangTao,
      company: UiCopy.studioMay,
      design: CardDesign.fromJson({'layout': layout.name}),
    );
    return hero
        ? Hero(tag: 'template-${layout.name}', child: artwork)
        : artwork;
  }
}
