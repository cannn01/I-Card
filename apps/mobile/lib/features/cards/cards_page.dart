import 'package:icard/design/ui_copy.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show appFlavor;

import 'package:app_links/app_links.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../network/network_page.dart';
import '../network/network_service.dart';
import '../network/receive_card.dart';
import '../poc/poc_page.dart';
import '../../design/icard_theme.dart';
import '../poc/poc_share_tools.dart';

import 'card_design.dart';

part 'card_studio.dart';
part 'card_workspace.dart';
part 'profile_view.dart';
part 'sign_in_view.dart';
part 'photo_crop_view.dart';

const supabaseUrl = String.fromEnvironment('ICARD_SUPABASE_URL');
const publishableKey = String.fromEnvironment('ICARD_SUPABASE_PUBLISHABLE_KEY');

final _configured =
    isPocShareUrl(supabaseUrl) && publishableKey.startsWith('sb_publishable_');

Future<void> _initializeCards() async {
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: publishableKey,
    debug: false,
    authOptions: FlutterAuthClientOptions(
      localStorage: _SecureSession(
        'icard.auth.v1.${Uri.parse(supabaseUrl).host}',
      ),
      detectSessionInUri: false,
    ),
  );
}

class _SecureSession extends LocalStorage {
  const _SecureSession(this.key);

  final String key;
  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: key);
  @override
  Future<String?> accessToken() => _storage.read(key: key);
  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: key, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => _storage.delete(key: key);
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key});

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  final _incoming = ValueNotifier<Uri?>(null);
  StreamSubscription<Uri>? _appLinks;
  bool _recovering = false;
  Uri? _lastLink;
  DateTime? _lastLinkTime;
  late final _initialized = _initialize();

  Future<void> _initialize() async {
    final appLinks = AppLinks();
    await _initializeCards();
    if (!mounted) return;
    _appLinks = appLinks.uriLinkStream.listen(
      (uri) => unawaited(_handleLink(uri)),
    );
    try {
      final initial = await appLinks.getInitialLink();
      if (initial != null) unawaited(_handleLink(initial));
    } on Exception {
      // App links are optional during startup.
    }
  }

  Future<void> _handleLink(Uri uri) async {
    if (!mounted) return;
    final now = DateTime.now();
    final last = _lastLinkTime;
    if (_lastLink == uri &&
        last != null &&
        now.difference(last) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastLink = uri;
    _lastLinkTime = now;
    if (uri.scheme == 'icard' &&
        uri.host == 'auth' &&
        uri.path == '/callback') {
      try {
        final result = await Supabase.instance.client.auth.getSessionFromUrl(
          uri,
        );
        if (mounted &&
            (result.redirectType == 'passwordRecovery' ||
                result.redirectType == 'recovery')) {
          setState(() => _recovering = true);
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(UiCopy.lienKetTaiKhoanDaHetHanHoac)),
          );
        }
      }
    } else if (ReceivedLink.parse(uri.toString())?.cardId != null) {
      _incoming.value = uri;
    }
  }

  @override
  void dispose() {
    unawaited(_appLinks?.cancel());
    _incoming.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_configured) return _notice(UiCopy.chuaCauHinhSupabaseChoBanNay);
    return FutureBuilder<void>(
      future: _initialized,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _notice(UiCopy.khongKhoiTaoDuocTaiKhoanMoLai);
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: SafeArea(child: IcardSkeleton()));
        }
        final client = Supabase.instance.client;
        return StreamBuilder<AuthState>(
          stream: client.auth.onAuthStateChange,
          builder: (context, snapshot) {
            final user = client.auth.currentUser;
            if (_recovering && user != null) {
              return _RecoveryPassword(
                client: client,
                onDone: () => setState(() => _recovering = false),
              );
            }
            return user == null
                ? _SignIn(client: client)
                : _CardEditor(
                    key: ValueKey(user.id),
                    client: client,
                    incoming: _incoming,
                  );
          },
        );
      },
    );
  }

  Widget _notice(String message) => Scaffold(
    appBar: AppBar(title: const Text(UiCopy.theCuaToi)),
    body: Center(child: Text(message)),
  );
}

const _fields = {
  'name': (UiCopy.hoVaTen, 100),
  'title': (UiCopy.chucDanh, 100),
  'company': (UiCopy.congTy, 100),
  'phone': (UiCopy.soDienThoai, 32),
};

class _CardEditor extends StatefulWidget {
  const _CardEditor({
    required super.key,
    required this.client,
    required this.incoming,
  });
  final SupabaseClient client;
  final ValueNotifier<Uri?> incoming;

  @override
  State<_CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends State<_CardEditor> {
  final _edit = {
    for (final field in [..._fields.keys, ...extraFields.keys])
      field: TextEditingController(),
  };
  final _links = <_LinkDraft>[];
  Map<String, dynamic>? _card;
  bool _published = false;
  bool _publicPhone = false;
  bool _publicZalo = false;
  bool _busy = true;
  bool _loaded = false;
  bool _editing = false;
  int _editorSection = 0;
  _WorkspacePage _page = _WorkspacePage.profile;
  CardDesign _design = CardDesign.fromJson(null);
  bool _designSupported = false;
  bool _picking = false;
  String _status = '';
  List<Object?>? _editSnapshot;
  bool get _dirty {
    final snapshot = _editSnapshot;
    if (snapshot == null) return false;
    final current = _editValues();
    if (current.length != snapshot.length) return true;
    for (var i = 0; i < current.length; i++) {
      if (current[i] != snapshot[i]) return true;
    }
    return false;
  }

  List<Object?> _editValues() => [
    for (final input in _edit.values) input.text,
    for (final link in _links) link.value,
    _published,
    _publicPhone,
    _publicZalo,
    _design.publicDesign,
    _design.publicDetails,
    _design.layout,
    _design.showQr,
    _design.portrait,
    _design.cover,
    _design.profileCover,
    _design.profileBackground,
    _design.profileFocal,
  ];
  late final _network = NetworkService(widget.client);
  NetworkPreferences? _networkPrefs;
  int _incomingCount = 0;
  Timer? _networkTimer;
  bool _receivingLink = false;
  bool _prefBusy = false;

  Future<void> _refreshNetwork() async {
    try {
      final values = await _network.connections().timeout(
        const Duration(seconds: 5),
      );
      if (mounted) {
        setState(
          () => _incomingCount = values
              .where((x) => x['status'] == 'incoming')
              .length,
        );
      }
    } catch (_) {
      // An older database can still run the existing profile and card features.
    }
  }

  Future<void> _readNetworkPrefs() async {
    try {
      final prefs = await _network.preferences().timeout(
        const Duration(seconds: 5),
      );
      if (mounted) setState(() => _networkPrefs = prefs);
    } catch (_) {
      if (mounted) setState(() => _networkPrefs = null);
    }
  }

  Future<void> _setNetworkPrefs(NetworkPreferences value) async {
    if (_prefBusy) return;
    setState(() => _prefBusy = true);
    try {
      await _network.savePreferences(value);
      if (mounted) setState(() => _networkPrefs = value);
    } catch (_) {
      if (mounted) _notify(UiCopy.chuaLuuDuocQuyenKetNoi);
    } finally {
      if (mounted) setState(() => _prefBusy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _offerLink() {
    if (widget.incoming.value == null || _receivingLink) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _receivingLink) return;
      final uri = widget.incoming.value;
      final link = uri == null ? null : ReceivedLink.parse(uri.toString());
      if (link == null) return;
      _receivingLink = true;
      widget.incoming.value = null;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ContactDetail(
            item: {'card_id': link.cardId, 'url': link.url},
            name: UiCopy.danhThiep,
            saved: null,
            service: _network,
            incoming: link,
            ownProfileUrl: () => _publicUrl,
          ),
        ),
      );
      if (mounted) {
        _receivingLink = false;
        _offerLink();
        unawaited(_refreshNetwork());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    widget.incoming.addListener(_offerLink);
    _offerLink();
    unawaited(_readNetworkPrefs());
    unawaited(_refreshNetwork());
    _networkTimer = Timer.periodic(const Duration(seconds: 24), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refreshNetwork());
      }
    });
  }

  @override
  void dispose() {
    _networkTimer?.cancel();
    widget.incoming.removeListener(_offerLink);
    for (final input in _edit.values) {
      input.dispose();
    }
    super.dispose();
  }

  void _setCard(Map<String, dynamic>? card) {
    _card = card;
    for (final field in _edit.entries) {
      field.value.text = card?[field.key] as String? ?? '';
    }
    _published = card?['published'] == true;
    _publicPhone = card?['public_phone'] == true;
    _publicZalo = card?['public_zalo'] == true;
  }

  void _resetDesign({CardLayout fallback = CardLayout.atelier}) {
    _design = CardDesign.fromJson(_card?['card_design'], fallback: fallback);
    final design = _card?['card_design'];
    final urls = profileLinks(
      design is Map ? design : null,
      legacyWebsite: _card?['website'] as String?,
    );
    _design.links
      ..clear()
      ..addAll(urls);
    _links
      ..clear()
      ..addAll(urls.map((uri) => _LinkDraft(uri.toString())));
    for (final field in extraFields.keys) {
      _edit[field]!.text = _design.extras[field] ?? '';
    }
  }

  Future<CardLayout> _legacyStyle(Object? id) async {
    if (id == null) return CardLayout.atelier;
    try {
      return switch (await const FlutterSecureStorage().read(
        key: 'icard.style.v1.$id',
      )) {
        'fern' => CardLayout.editorial,
        'plum' => CardLayout.signature,
        'amber' => CardLayout.signal,
        _ => CardLayout.atelier,
      };
    } catch (_) {
      return CardLayout.atelier;
    }
  }

  CardLayout _loadedFallback = CardLayout.atelier;

  Future<bool> _hasDesignColumn() async {
    try {
      await widget.client.from('icard_cards').select('card_design').limit(0);
      return true;
    } on PostgrestException catch (error) {
      if (error.code == '42703' || error.code == 'PGRST204') return false;
      rethrow;
    }
  }

  void _startEditing({CardLayout? layout, bool design = false}) {
    setState(() {
      _editSnapshot = _editValues();
      if (layout != null) _design.layout = layout;
      _editorSection = layout != null || design ? 1 : 0;
      _editing = true;
      _status = '';
    });
  }

  Future<void> _cancelEdit() async {
    if (_busy || _picking) return;
    if (_dirty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text(UiCopy.boThayDoiChuaLuu),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text(UiCopy.tiepTucSua),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text(UiCopy.boThayDoi),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (_card == null) {
      _setCard(null);
      _resetDesign();
      setState(() => _editSnapshot = _editValues());
      return;
    }
    setState(() {
      _setCard(_card);
      _resetDesign(fallback: _loadedFallback);
      _editing = false;
      _status = '';
    });
  }

  Future<void> _pickImage({
    required bool portrait,
    bool profile = false,
    bool camera = false,
  }) async {
    if (_picking || _busy) return;
    setState(() => _picking = true);
    try {
      final bytes = await chooseCardImage(portrait: portrait, camera: camera);
      if (!mounted || bytes == null) return;
      setState(() {
        if (profile) {
          _design.profileCover = bytes;
          _design.profileFocal = 0;
        } else if (portrait) {
          _design.portrait = bytes;
        } else {
          _design.cover = bytes;
          if (_design.layout != CardLayout.portrait) {
            _design.layout = CardLayout.horizon;
          }
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(UiCopy.khongDocDuocAnhHayChonAnhJpeg)),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _loaded = false;
      _status = '';
    });
    try {
      final card = await widget.client
          .from('icard_cards')
          .select()
          .eq('slot', 0)
          .maybeSingle();
      final supported =
          card?.containsKey('card_design') ?? await _hasDesignColumn();
      final fallback = card?['card_design'] == null
          ? await _legacyStyle(card?['id'])
          : CardLayout.atelier;
      if (!mounted) return;
      setState(() {
        _setCard(card);
        _designSupported = supported;
        _loadedFallback = fallback;
        _resetDesign(fallback: fallback);
        _editorSection = 0;
        _loaded = true;
        _editing = card == null;
        _editSnapshot = _editing ? _editValues() : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _status = UiCopy.khongTaiDuocTheKiemTraKetNoi);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final data = <String, dynamic>{
      for (final field in _fields.keys) field: _edit[field]!.text.trim(),
      'published': _published,
      'public_phone': _publicPhone,
      'public_zalo': _publicZalo,
    };
    if ((data['name'] as String).isEmpty) {
      setState(() => _status = UiCopy.nhapHoVaTen);
      return;
    }
    final email = _design.extras['email']?.trim() ?? '';
    if (email.isNotEmpty &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _status = UiCopy.kiemTraEmailLienHeVaLienKet);
      return;
    }
    final urls = _links
        .map((link) => link.value.trim())
        .where((value) => value.isNotEmpty);
    if (urls.any(
      (value) => value.length > maxProfileLinkLength || !isPocShareUrl(value),
    )) {
      setState(() => _status = UiCopy.kiemTraLienKetHoSo);
      return;
    }
    final whatsapp = _design.extras['whatsapp']?.trim() ?? '';
    if (whatsapp.isNotEmpty && _whatsAppUri(whatsapp) == null) {
      setState(() => _status = UiCopy.nhapSoWhatsappCoMaQuocGiaVi);
      return;
    }
    if (_designSupported) {
      _design.links
        ..clear()
        ..addAll(urls.map(Uri.parse).toSet());
      data['card_design'] = _design.toJson();
      if (_card?['website'] case final String website
          when isPocShareUrl(website)) {
        data['website'] = '';
      }
    }
    final current = _card;
    setState(() => _busy = true);
    try {
      final table = widget.client.from('icard_cards');
      final saved = current == null
          ? await table.insert(data).select().single()
          : await table
                .update(data)
                .eq('id', current['id'] as String)
                .eq('revision', current['revision'] as int)
                .select()
                .maybeSingle();
      if (!mounted) return;
      setState(() {
        if (saved != null) {
          _setCard(saved);
          _resetDesign(fallback: _loadedFallback);
          if (_page == _WorkspacePage.templates) _page = _WorkspacePage.card;
          _editing = false;
        }
        _status = saved == null ? UiCopy.theDaThayDoiTaiLaiTruocKhi : '';
      });
      if (saved != null) {
        _notify(UiCopy.daLuuHoSo);
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        setState(
          () => _status = error.code == '23505'
              ? UiCopy.theDaDuocTaoTaiLaiDeTiep
              : UiCopy.khongLuuDuocTheKiemTraDuLieu,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _status = UiCopy.khongLuuDuocTheHayThuLai);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final current = _card;
    if (current == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(UiCopy.xoaTheNay),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(UiCopy.huy),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(UiCopy.xoa),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final row = await widget.client
          .from('icard_cards')
          .delete()
          .eq('id', current['id'] as String)
          .eq('revision', current['revision'] as int)
          .select('id')
          .maybeSingle();
      if (!mounted) return;
      if (row != null) {
        await _load();
        if (mounted && _loaded) setState(() => _status = UiCopy.daXoaThe);
      } else {
        setState(() => _status = UiCopy.theDaThayDoiTaiLaiTruocKhi2);
      }
    } catch (_) {
      if (mounted) setState(() => _status = UiCopy.khongXoaDuocTheHayThuLai);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await widget.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      if (mounted) {
        setState(() => _status = UiCopy.khongDangXuatDuocHayThuLai);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _change(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => _workspace(context);
}
