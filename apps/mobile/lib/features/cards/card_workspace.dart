part of 'cards_page.dart';

enum _WorkspacePage { profile, card, network, templates }

class _LinkDraft {
  _LinkDraft([this.value = '']);
  String value;
}

extension _Workspace on _CardEditorState {
  String? get _publicUrl {
    final id = _card?['id'] as String?;
    if (id == null || _card?['published'] != true) return null;
    final origin = profileOrigin.replaceFirst(RegExp(r'/$'), '');
    final url = '$origin/c/$id';
    return isPocShareUrl(url) ? url : null;
  }

  bool get _blocked => _busy || _picking;

  Future<void> _openTransfer({bool nfc = false, bool receive = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PocPage(
          initialUrl: receive ? null : _publicUrl,
          productMode: true,
          startSharing: nfc,
          prepareNfcUrl: _network.nfcUrl,
          openReceivedLink: (url) => _openProfileAction(
            Uri.parse(ReceivedLink.parse(url)?.url ?? url),
            webPreview: true,
          ),
          receivedBuilder: (url, method) {
            final link = ReceivedLink.parse(url);
            return link == null
                ? const SizedBox.shrink()
                : ReceiveCard(link: link, method: method, service: _network);
          },
        ),
      ),
    );
    if (mounted) {
      if (receive) _change(() => _page = _WorkspacePage.network);
      unawaited(_refreshNetwork());
    }
  }

  Widget _workspace(BuildContext context) {
    return PopScope(
      canPop: !_editing || (_card == null && !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _editing) _cancelEdit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _editing && _card != null
              ? IconButton(
                  onPressed: _blocked ? null : _cancelEdit,
                  tooltip: UiCopy.quayLai,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: _editing ? const Text(UiCopy.chinhSuaHoSo) : const _Brand(),
          actions: [
            if (!_editing && _page != _WorkspacePage.network)
              IconButton(
                onPressed: _blocked ? null : () => _openTransfer(receive: true),
                tooltip: UiCopy.nhanDanhThiep,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                style: IconButton.styleFrom(backgroundColor: IcardTokens.mint),
              ),
            if (!_editing || _card == null)
              PopupMenuButton<String>(
                tooltip: UiCopy.taiKhoan,
                icon: const Icon(Icons.more_horiz_rounded),
                enabled: !_blocked,
                onSelected: (item) {
                  if (item == 'settings') {
                    _startEditing();
                    _change(() => _editorSection = 2);
                  }
                  if (item == 'signOut') _signOut();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'settings', child: Text(UiCopy.caiDat)),
                  PopupMenuItem(value: 'signOut', child: Text(UiCopy.dangXuat)),
                ],
              ),
            const SizedBox(width: 8),
          ],
        ),
        bottomNavigationBar: !_loaded
            ? null
            : _editing
            ? SafeArea(
                minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton.icon(
                  onPressed: _blocked ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 21),
                  label: const Text(UiCopy.luuHoSo),
                ),
              )
            : _bottomNav(),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: !_editing && _loaded && _page == _WorkspacePage.network
                  ? NetworkPage(
                      service: _network,
                      onReceive: () => _openTransfer(receive: true),
                    )
                  : ListView(
                      key: ValueKey((_editing, _page, _editorSection)),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                      children: [
                        if (_blocked)
                          const LinearProgressIndicator(minHeight: 2),
                        if (_status.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(_status),
                            ),
                          ),
                        if (!_loaded && !_blocked)
                          FilledButton(
                            onPressed: _load,
                            child: const Text(UiCopy.taiLai),
                          ),
                        if (_loaded && _editing) ...[
                          _editorHeader(),
                          const SizedBox(height: 10),
                          ..._editor(),
                        ],
                        if (_loaded && !_editing)
                          ...switch (_page) {
                            _WorkspacePage.profile => _profilePage(),
                            _WorkspacePage.card => _cardPage(),
                            _WorkspacePage.templates => _templatePage(),
                            _WorkspacePage.network => const <Widget>[],
                          },
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomNav() => SafeArea(
    minimum: const EdgeInsets.fromLTRB(13, 4, 13, 9),
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: Container(
          decoration: BoxDecoration(
            color: IcardTokens.surface,
            boxShadow: depth.soft,
            border: Border.all(color: IcardTokens.line),
            borderRadius: BorderRadius.circular(27),
          ),
          clipBehavior: Clip.antiAlias,
          child: NavigationBar(
            height: MediaQuery.textScalerOf(context).scale(12) > 16 ? 78 : 68,
            labelBehavior:
                MediaQuery.sizeOf(context).width < 370 ||
                    MediaQuery.textScalerOf(context).scale(12) > 16
                ? NavigationDestinationLabelBehavior.onlyShowSelected
                : NavigationDestinationLabelBehavior.alwaysShow,
            backgroundColor: Colors.transparent,
            indicatorColor: IcardTokens.mint,
            selectedIndex: _page.index,
            onDestinationSelected: _blocked
                ? null
                : (index) {
                    _change(() => _page = _WorkspacePage.values[index]);
                    unawaited(_refreshNetwork());
                  },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: UiCopy.hoSo,
              ),
              const NavigationDestination(
                icon: Icon(Icons.badge_outlined),
                selectedIcon: Icon(Icons.badge_rounded),
                label: UiCopy.danhThiep,
              ),
              NavigationDestination(
                icon: Badge.count(
                  isLabelVisible: _incomingCount > 0,
                  count: _incomingCount,
                  child: const Icon(Icons.people_outline_rounded),
                ),
                label: UiCopy.ketNoi,
              ),
              const NavigationDestination(
                icon: Icon(Icons.dashboard_customize_outlined),
                selectedIcon: Icon(Icons.dashboard_customize_rounded),
                label: UiCopy.mauThe,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void _showQr() {
    final url = _publicUrl;
    if (url == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SafeArea(
        minimum: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                UiCopy.maQrDanhThiep,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              QrImageView(
                data: url,
                size: 246,
                backgroundColor: IcardTokens.white,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _face() {
    final card = _card;
    final name = _editing
        ? _edit['name']!.text.trim()
        : card?['name'] as String? ?? '';
    final title = _editing
        ? _edit['title']!.text.trim()
        : card?['title'] as String? ?? '';
    final company = _editing
        ? _edit['company']!.text.trim()
        : card?['company'] as String? ?? '';
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _design.layout == CardLayout.portrait ? 245 : 610,
        ),
        child: _CardFace(
          name: name.isEmpty ? UiCopy.tenCuaBan : name,
          details: title,
          company: company,
          design: _design,
          url: _publicUrl,
        ),
      ),
    );
  }

  Widget _canvas({bool showState = false}) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: IcardTokens.canvasSurface,
      borderRadius: BorderRadius.circular(21),
      border: Border.all(color: IcardTokens.canvasStroke),
    ),
    child: Column(
      children: [
        if (showState) ...[
          Row(
            children: [
              const Icon(Icons.layers_outlined, size: 15, color: _muted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _design.layout.label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _plum,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                _published ? Icons.public_rounded : Icons.lock_outline_rounded,
                size: 14,
                color: _muted,
              ),
              const SizedBox(width: 5),
              Text(
                _published ? UiCopy.congKhai : UiCopy.riengTu,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        _face(),
      ],
    ),
  );

  List<Widget> _cardPage() => [
    const _PageHeading(UiCopy.danhThiepCuaToi),
    const SizedBox(height: 10),
    _FlipCard(
      aspectRatio: _design.layout == CardLayout.portrait ? 1.05 : 1.66,
      front: _canvas(showState: false),
      back: _CardBack(
        url: _publicUrl,
        name: _card?['name'] as String? ?? '',
        subtitle: [
          _card?['title'],
          _card?['company'],
        ].whereType<String>().where((value) => value.isNotEmpty).join(' · '),
      ),
    ),
    const SizedBox(height: 8),
    const Center(
      child: Text(
        UiCopy.chamTheDeLat,
        style: TextStyle(color: IcardTokens.muted),
      ),
    ),
    const SizedBox(height: 12),
    _sharingActions(),
    const SizedBox(height: 8),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        TextButton.icon(
          onPressed: _blocked || !_designSupported
              ? null
              : () => _startEditing(design: true),
          icon: const Icon(Icons.edit_outlined),
          label: const Text(UiCopy.thietKe),
        ),
        TextButton.icon(
          onPressed: _publicUrl == null
              ? null
              : () => shareCardLink(context, _publicUrl!),
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text(UiCopy.guiLienKet),
        ),
        TextButton.icon(
          onPressed: _publicUrl == null ? null : _showQr,
          icon: const Icon(Icons.qr_code_2_rounded),
          label: const Text(UiCopy.maQr),
        ),
      ],
    ),
  ];

  Future<void> _previewTemplate(CardLayout layout) async {
    final draft = CardDesign.fromJson(_design.toJson())..layout = layout;
    final applied = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (preview) => Scaffold(
          appBar: AppBar(title: Text(layout.label)),
          body: SafeArea(
            minimum: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: layout == CardLayout.portrait ? 285 : 600,
                ),
                child: Hero(
                  tag: 'template-${layout.name}',
                  child: Material(
                    type: MaterialType.transparency,
                    child: _CardFace(
                      name: _card?['name'] as String? ?? UiCopy.tenCuaBan,
                      details: _card?['title'] as String? ?? '',
                      company: _card?['company'] as String? ?? '',
                      design: draft,
                      url: _publicUrl,
                    ),
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(
              onPressed: () => Navigator.pop(preview, true),
              child: const Text(UiCopy.apDungMau),
            ),
          ),
        ),
      ),
    );
    if (mounted && applied == true) _startEditing(layout: layout);
  }

  List<Widget> _templatePage() => [
    const _PageHeading(UiCopy.thuVienMau),
    const SizedBox(height: 8),
    if (!_designSupported) const _DatabaseNotice(),
    _LayoutGallery(
      selected: _design.layout,
      hero: true,
      onSelect: _blocked || !_designSupported ? null : _previewTemplate,
    ),
  ];

  Widget _editorHeader() => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_editorSection == 1 && MediaQuery.viewInsetsOf(context).bottom == 0)
          SizedBox(
            height: 118,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: _design.layout == CardLayout.portrait ? 105 : 205,
                child: _face(),
              ),
            ),
          ),
        if (_dirty)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(
              UiCopy.coThayDoiChuaLuu,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text(UiCopy.noiDung)),
            ButtonSegment(value: 1, label: Text(UiCopy.thietKe)),
            ButtonSegment(value: 2, label: Text(UiCopy.riengTu)),
          ],
          selected: {_editorSection},
          onSelectionChanged: _blocked
              ? null
              : (index) => _change(() => _editorSection = index.first),
        ),
      ],
    ),
  );

  List<Widget> _editor() => [
    if (_editorSection == 0) ..._information(),
    if (_editorSection == 1) ..._appearance(),
    if (_editorSection == 2) ..._privacy(),
  ];

  List<Widget> _information() => [
    for (final field in _fields.entries) _input(field, extra: false),
    if (!_designSupported) const _DatabaseNotice(),
    if (_designSupported)
      for (final key in ['email', 'location', 'industry'])
        _input(MapEntry(key, extraFields[key]!), extra: true),
    _Panel(
      children: [
        ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.notes_rounded, size: 20),
          title: const Text(UiCopy.thongTinBoSung),
          enabled: _designSupported,
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          children: [
            for (final key in ['specialty', 'address', 'bio', 'whatsapp'])
              _input(MapEntry(key, extraFields[key]!), extra: true),
          ],
        ),
      ],
    ),
    if (_designSupported) ...[
      const SizedBox(height: 14),
      _Panel(
        children: [
          ListTile(
            title: const Text(UiCopy.lienKetNgheNghiepLabel),
            trailing: IconButton(
              onPressed: _blocked || _links.length >= maxProfileLinks
                  ? null
                  : () => _change(() => _links.add(_LinkDraft())),
              tooltip: UiCopy.themLienKet,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ),
          for (final draft in _links)
            Padding(
              key: ObjectKey(draft),
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: draft.value,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      maxLength: maxProfileLinkLength,
                      enabled: !_blocked,
                      onChanged: (value) => _change(() => draft.value = value),
                      decoration: const InputDecoration(
                        labelText: UiCopy.lienKetHttps,
                        hintText: 'https://',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _blocked
                        ? null
                        : () => _change(() => _links.remove(draft)),
                    tooltip: UiCopy.boLienKet,
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  ];

  Widget _input(MapEntry<String, (String, int)> field, {required bool extra}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TextField(
          controller: _edit[field.key],
          enabled: !_blocked,
          maxLength: field.value.$2,
          minLines: field.key == 'bio' ? 3 : 1,
          maxLines: field.key == 'bio' ? 5 : 1,
          keyboardType: switch (field.key) {
            'phone' || 'whatsapp' => TextInputType.phone,
            'email' => TextInputType.emailAddress,
            'bio' => TextInputType.multiline,
            _ => TextInputType.text,
          },
          textInputAction: field.key == 'bio'
              ? TextInputAction.newline
              : TextInputAction.next,
          onChanged: (value) => _change(() {
            if (extra) _design.extras[field.key] = value;
          }),
          decoration: InputDecoration(
            labelText: field.value.$1,
            helperText: field.key == 'whatsapp' ? UiCopy.viDuSoWhatsapp : null,
            helperMaxLines: 2,
            prefixIcon: Icon(switch (field.key) {
              'name' => Icons.person_outline_rounded,
              'title' => Icons.work_outline_rounded,
              'company' => Icons.apartment_rounded,
              'phone' || 'whatsapp' => Icons.call_outlined,
              'email' => Icons.mail_outline_rounded,
              'address' || 'location' => Icons.place_outlined,
              'industry' => Icons.work_outline_rounded,
              'specialty' => Icons.star_outline_rounded,
              'bio' => Icons.short_text_rounded,
              _ => Icons.link_rounded,
            }),
            counterText: '',
          ),
        ),
      );

  List<Widget> _appearance() => [
    if (!_designSupported) const _DatabaseNotice(),
    const _SectionHeading(UiCopy.anhCuaBan),
    const SizedBox(height: 8),
    _Panel(
      children: [
        _imageAction(portrait: true),
        const Divider(height: 1, indent: 15, endIndent: 15),
        if (_design.portrait != null)
          TextButton.icon(
            onPressed: _blocked ? null : () => _cropPhoto(_PhotoKind.avatar),
            icon: const Icon(Icons.crop_rounded),
            label: const Text(UiCopy.catAnh),
          ),
        _imageAction(portrait: false),
        if (_design.cover != null)
          TextButton.icon(
            onPressed: _blocked ? null : () => _cropPhoto(_PhotoKind.card),
            icon: const Icon(Icons.crop_rounded),
            label: const Text(UiCopy.catAnh),
          ),
        const Divider(height: 1, indent: 15, endIndent: 15),
        ListTile(
          leading: const Icon(Icons.wallpaper_rounded),
          title: const Text(UiCopy.anhNenHoSo),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _blocked || !_designSupported ? null : _chooseProfileCover,
        ),
        SwitchListTile(
          title: const Text(UiCopy.maQrTrenMatThe),
          subtitle: const Text(UiCopy.hienKhiTheCoLienKetCongKhai),
          value: _design.showQr,
          onChanged: _blocked || !_designSupported
              ? null
              : (value) => _change(() => _design.showQr = value),
        ),
      ],
    ),
    if (_design.profileCover case final cover?) ...[
      const SizedBox(height: 12),
      const _SectionHeading(UiCopy.viTriAnhNen),
      SizedBox(
        height: 105,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            cover,
            fit: BoxFit.cover,
            alignment: Alignment(0, _design.profileFocal),
          ),
        ),
      ),
      Slider(
        value: _design.profileFocal,
        min: -1,
        max: 1,
        onChanged: _blocked
            ? null
            : (value) => _change(() => _design.profileFocal = value),
      ),
      TextButton.icon(
        onPressed: _blocked ? null : () => _cropPhoto(_PhotoKind.profile),
        icon: const Icon(Icons.crop_rounded),
        label: const Text(UiCopy.catAnh),
      ),
    ],
    const SizedBox(height: 20),
    const _SectionHeading(UiCopy.chonMau),
    const SizedBox(height: 8),
    _LayoutGallery(
      selected: _design.layout,
      onSelect: _blocked || !_designSupported
          ? null
          : (layout) => _change(() => _design.layout = layout),
    ),
  ];

  Widget _imageAction({required bool portrait}) {
    final bytes = portrait ? _design.portrait : _design.cover;
    final label = portrait ? UiCopy.anhDaiDienHoacLogo : UiCopy.anhNen;
    return ListTile(
      onTap: _blocked || !_designSupported
          ? null
          : () => _pickImage(portrait: portrait),
      leading: SizedBox.square(
        dimension: 41,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: bytes == null
              ? ColoredBox(
                  color: _lavender,
                  child: Icon(
                    portrait
                        ? Icons.person_outline_rounded
                        : Icons.image_outlined,
                    color: _plum,
                    size: 21,
                  ),
                )
              : Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
                ),
        ),
      ),
      title: Text(label),
      subtitle: Text(
        portrait ? UiCopy.chonTuThuVien : UiCopy.dungVoiMauHorizonVaPortrait,
      ),
      trailing: bytes == null
          ? const Icon(Icons.add_rounded)
          : IconButton(
              tooltip: 'Xóa ${portrait ? 'ảnh đại diện' : UiCopy.anhNen2}',
              onPressed: _blocked
                  ? null
                  : () => _change(() {
                      if (portrait) {
                        _design.portrait = null;
                      } else {
                        _design.cover = null;
                      }
                    }),
              icon: const Icon(Icons.close_rounded),
            ),
    );
  }

  Future<void> _chooseProfileCover() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        minimum: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              UiCopy.anhNenHoSo,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(UiCopy.chonAnhTuThuVien),
              onTap: () => Navigator.pop(sheet, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text(UiCopy.chupAnh),
              onTap: () => Navigator.pop(sheet, 'camera'),
            ),
            for (final (id, title) in [
              ('indigo', UiCopy.timIndigo),
              ('forest', UiCopy.xanhRung),
              ('sunset', UiCopy.mauMo),
            ])
              ListTile(
                leading: const Icon(Icons.gradient_rounded),
                title: Text(title),
                onTap: () => Navigator.pop(sheet, id),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'gallery' || action == 'camera') {
      await _pickImage(
        portrait: false,
        profile: true,
        camera: action == 'camera',
      );
    } else {
      _change(() {
        _design.profileCover = null;
        _design.profileBackground = action;
      });
    }
  }

  List<Widget> _privacy() => [
    _Panel(
      children: [
        SwitchListTile(
          title: const Text(UiCopy.congKhaiDanhThiep),
          subtitle: const Text(UiCopy.nguoiCoLienKetXemDuocTenChuc),
          value: _published,
          onChanged: _blocked
              ? null
              : (value) => _change(() => _published = value),
        ),
        SwitchListTile(
          title: const Text(UiCopy.hienSoDienThoai),
          value: _publicPhone,
          onChanged: _blocked
              ? null
              : (value) => _change(() {
                  _publicPhone = value;
                  if (!value) _publicZalo = false;
                }),
        ),
        SwitchListTile(
          title: const Text(UiCopy.zaloTuSoDienThoai),
          subtitle: const Text(UiCopy.zaloCanSoCongKhai),
          value: _publicPhone && _publicZalo,
          onChanged: _blocked || !_publicPhone
              ? null
              : (value) => _change(() => _publicZalo = value),
        ),
        SwitchListTile(
          title: const Text(UiCopy.chiaSeMauVaAnh),
          value: _design.publicDesign,
          onChanged: _blocked || !_designSupported
              ? null
              : (value) => _change(() => _design.publicDesign = value),
        ),
        SwitchListTile(
          title: const Text(UiCopy.chiaSeThongTinBoSung),
          subtitle: const Text(UiCopy.khuVucEmailWhatsappMangXaHoiVa),
          value: _design.publicDetails,
          onChanged: _blocked || !_designSupported
              ? null
              : (value) => _change(() => _design.publicDetails = value),
        ),
      ],
    ),
    const SizedBox(height: 16),
    const _SectionHeading(UiCopy.ketNoiVaViTri),
    const SizedBox(height: 8),
    if (_networkPrefs case final prefs?)
      _Panel(
        children: [
          SwitchListTile(
            title: const Text(UiCopy.choPhepNhanLoiMoiKetBan),
            value: prefs.allowInvites,
            onChanged: _prefBusy
                ? null
                : (value) =>
                      _setNetworkPrefs(prefs.copyWith(allowInvites: value)),
          ),
          SwitchListTile(
            title: const Text(UiCopy.tuDongChapNhanKhiChamNfcTruc),
            subtitle: const Text(UiCopy.apDungChoLuotChiaSeCoMa),
            value: prefs.acceptNfc,
            onChanged: _prefBusy || !prefs.allowInvites
                ? null
                : (value) => _setNetworkPrefs(prefs.copyWith(acceptNfc: value)),
          ),
          SwitchListTile(
            title: const Text(UiCopy.luuDiaDiemKhiQuet),
            subtitle: const Text(UiCopy.viTriChiHienTrongTaiKhoanCua),
            value: prefs.saveLocation,
            onChanged: _prefBusy
                ? null
                : (value) =>
                      _setNetworkPrefs(prefs.copyWith(saveLocation: value)),
          ),
          SwitchListTile(
            title: const Text(UiCopy.luuNoiGapHaiChieuQuaNfc),
            subtitle: const Text(UiCopy.quyenLuuNoiGapHaiChieu),
            value: prefs.shareNfcMeetings,
            onChanged: _prefBusy
                ? null
                : (value) =>
                      _setNetworkPrefs(prefs.copyWith(shareNfcMeetings: value)),
          ),
        ],
      )
    else
      OutlinedButton(
        onPressed: _readNetworkPrefs,
        child: const Text(UiCopy.taiQuyenKetNoi),
      ),
    if (_card != null) ...[
      const SizedBox(height: 10),
      TextButton(
        onPressed: _blocked ? null : _load,
        child: const Text(UiCopy.taiLaiTuMayChu),
      ),
      TextButton(
        onPressed: _blocked ? null : _delete,
        child: const Text(UiCopy.xoaDanhThiep),
      ),
    ],
  ];
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IcardMark(),
      SizedBox(width: 9),
      Flexible(
        child: Text(UiCopy.iCard, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      if (appFlavor == 'devSideload' || appFlavor == 'devPlay') ...[
        SizedBox(width: 7),
        DecoratedBox(
          decoration: BoxDecoration(
            color: IcardTokens.lavender,
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(
              UiCopy.dev,
              style: TextStyle(
                fontSize: 9,
                color: IcardTokens.indigo,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

class _PageHeading extends StatelessWidget {
  const _PageHeading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: _plum,
      fontSize: 29,
      fontWeight: FontWeight.w800,
      height: 1.12,
      letterSpacing: -1.05,
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: _plum,
      fontSize: 18,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: _stroke),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _Detail extends StatelessWidget {
  const _Detail(this.icon, this.label, this.text);
  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, size: 20, color: _muted),
    minLeadingWidth: 23,
    title: Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
    subtitle: SelectableText(
      text,
      style: const TextStyle(fontSize: 15, color: _plum),
    ),
  );
}

class _DatabaseNotice extends StatelessWidget {
  const _DatabaseNotice();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: Text(UiCopy.canCapNhatSupabaseDeLuuMauAnh),
  );
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({
    required this.front,
    required this.back,
    required this.aspectRatio,
  });
  final Widget front;
  final Widget back;
  final double aspectRatio;
  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard> {
  var _turned = false;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: UiCopy.latDanhThiep,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _turned = !_turned),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _turned ? 1 : 0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 420),
        curve: Curves.easeInOutCubic,
        builder: (context, value, _) {
          final face = value < .5 ? widget.front : widget.back;
          final angle = (value < .5 ? value : value - 1) * 3.14159265;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..rotateY(angle),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: depth.lifted,
              ),
              child: value < .5
                  ? face
                  : AspectRatio(aspectRatio: widget.aspectRatio, child: face),
            ),
          );
        },
      ),
    ),
  );
}

class _CardBack extends StatelessWidget {
  const _CardBack({
    required this.url,
    required this.name,
    required this.subtitle,
  });
  final String? url;
  final String name;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: [
      name,
      subtitle,
      if (url != null) UiCopy.maQrDanhThiep,
    ].where((value) => value.isNotEmpty).join(' · '),
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: IcardTokens.masthead,
        borderRadius: BorderRadius.circular(24),
      ),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 500,
          height: 235,
          child: MediaQuery.withNoTextScaling(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const IcardMark(size: 42),
                      const SizedBox(height: 8),
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: IcardTokens.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: IcardTokens.bright,
                            fontSize: 21,
                          ),
                        ),
                    ],
                  ),
                ),
                if (url case final encoded?)
                  QrImageView(
                    data: encoded,
                    size: 138,
                    backgroundColor: IcardTokens.white,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
