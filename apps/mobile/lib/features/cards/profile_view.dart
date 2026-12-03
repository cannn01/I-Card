part of 'cards_page.dart';

const _profileInk = IcardTokens.ink;
const _profileTint = IcardTokens.mint;
const _profileAccent = IcardTokens.mint;
const _profileMuted = IcardTokens.muted;

String _phoneDigits(String value) =>
    value.trim().replaceAll(RegExp(r'[ .()-]'), '');

Uri? _whatsAppUri(String value) {
  final phone = _phoneDigits(value);
  if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) return null;
  return Uri.https('wa.me', '/${phone.substring(1)}');
}

Uri? _zaloUri(String value) {
  final phone = _phoneDigits(value);
  final match = RegExp(r'^(?:0|\+84|84)([35789]\d{8})$').firstMatch(phone);
  return match == null ? null : Uri.https('zalo.me', '/0${match[1]}');
}

extension _Profile on _CardEditorState {
  Future<void> _openProfileAction(Uri uri, {bool webPreview = false}) async {
    var opened = false;
    try {
      opened = await launchUrl(
        uri,
        mode: webPreview
            ? LaunchMode.inAppBrowserView
            : LaunchMode.externalApplication,
      );
    } on Exception {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(UiCopy.dienThoaiChuaMoDuocLienKetNay)),
      );
    }
  }

  List<Widget> _profilePage() {
    final card = _card;
    if (card == null) return const [];
    final url = _publicUrl;
    final profile = url == null ? null : Uri.parse(url);
    final contact = profile?.replace(path: '${profile.path}/contact.vcf');
    final name = card['name'] as String? ?? '';
    final title = card['title'] as String? ?? '';
    final company = card['company'] as String? ?? '';
    final location = _design.extras['location'] ?? '';
    final phone = _phoneDigits(card['phone'] as String? ?? '');
    final email = _design.extras['email'] ?? '';
    final whatsapp = _whatsAppUri(_design.extras['whatsapp'] ?? '');
    final zalo = _publicPhone && _publicZalo ? _zaloUri(phone) : null;
    final contacts = <(IconData, String, Uri)>[
      if (RegExp(r'^\+?\d{5,20}$').hasMatch(phone))
        (Icons.call_outlined, UiCopy.goiDien, Uri(scheme: 'tel', path: phone)),
      if (zalo != null) (Icons.chat_bubble_outline_rounded, UiCopy.zalo, zalo),
      if (whatsapp != null)
        (Icons.phone_in_talk_outlined, UiCopy.whatsapp, whatsapp),
      if (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email))
        (
          Icons.mail_outline_rounded,
          UiCopy.email,
          Uri(scheme: 'mailto', path: email),
        ),
    ];
    final links = _design.links;
    final additional = [
      (
        Icons.format_quote_rounded,
        UiCopy.cauGioiThieu,
        (_design.extras['bio'] ?? '').isEmpty
            ? _design.extras['tagline']
            : null,
      ),
      (Icons.work_outline_rounded, UiCopy.linhVuc, _design.extras['industry']),
      (
        Icons.star_outline_rounded,
        UiCopy.chuyenMon,
        _design.extras['specialty'],
      ),
      (Icons.place_outlined, UiCopy.diaChi, _design.extras['address']),
      (Icons.info_outline_rounded, UiCopy.gioiThieu, _design.extras['bio']),
    ].where((entry) => entry.$3?.isNotEmpty == true).toList();
    return [
      _ProfileHero(
        name: name,
        title: title,
        company: company,
        location: location,
        photo: _design.portrait,
        cover: _design.profileCover,
        focal: _design.profileFocal,
        style: _design.profileBackground,
        onPortrait: _blocked || !_designSupported
            ? null
            : () => _pickImage(portrait: true),
        published: _published,
        onEdit: _blocked ? null : () => _startEditing(),
      ),
      if (contacts.isNotEmpty ||
          contact != null ||
          links.isNotEmpty ||
          additional.isNotEmpty) ...[
        const SizedBox(height: 16),
        const _SectionHeading(UiCopy.lienHe),
        if (contact != null) ...[
          const SizedBox(height: 9),
          OutlinedButton.icon(
            onPressed: _blocked ? null : () => _openProfileAction(contact),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 21),
            label: const Text(UiCopy.luuLienHe),
            style: OutlinedButton.styleFrom(
              backgroundColor: _profileAccent,
              foregroundColor: _profileInk,
              side: BorderSide.none,
            ),
          ),
        ],
        if (contacts.isNotEmpty) ...[
          const SizedBox(height: 14),
          IcardContactActions(
            actions: [
              for (final (icon, label, uri) in contacts)
                (icon, label, _blocked ? null : () => _openProfileAction(uri)),
            ],
          ),
        ],
        if (links.isNotEmpty || additional.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Panel(
            children: [
              for (final uri in links)
                ListTile(
                  leading: const Icon(
                    Icons.link_rounded,
                    size: 21,
                    color: _profileInk,
                  ),
                  title: Text(profileLinkLabel(uri)),
                  trailing: const Icon(Icons.arrow_outward_rounded, size: 17),
                  onTap: _blocked ? null : () => _openProfileAction(uri),
                ),
              if (additional.isNotEmpty)
                ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const Icon(
                    Icons.notes_rounded,
                    color: _profileMuted,
                    size: 20,
                  ),
                  title: const Text(UiCopy.xemThem),
                  children: [
                    for (final (icon, label, value) in additional)
                      _Detail(icon, label, value!),
                  ],
                ),
            ],
          ),
        ],
      ],
    ];
  }

  Widget _sharingActions() {
    final url = _publicUrl;
    final active = !_blocked && url != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: active ? () => _openTransfer(nfc: true) : null,
          icon: const Icon(Icons.nfc_rounded),
          label: const Text(
            UiCopy.chiaSeNfc,
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        if (url == null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _published
                  ? UiCopy.chuaCoDiaChiTrangHoSo
                  : UiCopy.batCongKhaiTrongMucRiengTuDe,
              style: const TextStyle(color: _profileMuted),
            ),
          ),
      ],
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.title,
    required this.company,
    required this.location,
    required this.photo,
    required this.cover,
    required this.focal,
    required this.style,
    required this.onPortrait,
    required this.published,
    required this.onEdit,
  });

  final String name;
  final String title;
  final String company;
  final String location;
  final Uint8List? photo;
  final Uint8List? cover;
  final double focal;
  final String style;
  final VoidCallback? onPortrait;
  final bool published;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .reversed
        .take(2)
        .toList()
        .reversed
        .map((part) => part.characters.firstOrNull ?? '')
        .join()
        .toUpperCase();
    final bytes = photo;
    return Material(
      color: IcardTokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(25),
        side: const BorderSide(color: IcardTokens.profileStroke),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 130,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: switch (style) {
                      'forest' => IcardTokens.botanical,
                      'sunset' => IcardTokens.sunset,
                      _ => IcardTokens.masthead,
                    },
                  ),
                ),
                if (cover case final bytes?) ...[
                  Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    alignment: Alignment(0, focal),
                    gaplessPlayback: true,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(gradient: IcardTokens.shade),
                  ),
                ] else
                  const CustomPaint(painter: IcardPass()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      published
                          ? Icons.public_rounded
                          : Icons.lock_outline_rounded,
                      size: 16,
                      color: IcardTokens.bright,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        published ? UiCopy.congKhai : UiCopy.riengTu,
                        style: const TextStyle(
                          color: IcardTokens.bright,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onEdit,
                      tooltip: UiCopy.chinhSuaHoSo,
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: _profileInk,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: IcardTokens.profileButton,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Semantics(
                  button: onPortrait != null,
                  label: UiCopy.doiAnhDaiDien,
                  child: GestureDetector(
                    onTap: onPortrait,
                    child: Container(
                      width: 105,
                      height: 105,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: IcardTokens.surface,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _profileInk.withValues(alpha: .13),
                            offset: const Offset(0, 5),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: ColoredBox(
                          color: _profileTint,
                          child: bytes == null
                              ? _initials(initials)
                              : Image.memory(
                                  bytes,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      _initials(initials),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 31,
                    height: 1.08,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.9,
                    color: _profileInk,
                  ),
                ),
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        color: _profileMuted,
                      ),
                    ),
                  ),
                if (company.isNotEmpty || location.isNotEmpty) ...[
                  const SizedBox(height: 13),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      if (company.isNotEmpty)
                        _ProfileChip(Icons.business_outlined, company),
                      if (location.isNotEmpty)
                        _ProfileChip(Icons.location_on_outlined, location),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _initials(String text) => Center(
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        color: _profileInk,
      ),
    ),
  );
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: IcardTokens.profilePill,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: _profileMuted),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(color: _profileInk, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}
