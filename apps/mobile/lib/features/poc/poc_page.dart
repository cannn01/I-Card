import 'package:icard/design/ui_copy.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../design/icard_theme.dart';
import 'poc_share_tools.dart';

const _demoUrls = {
  'A': 'https://icard.example/c/poc-a',
  'B': 'https://icard.example/c/poc-b',
};

enum _Mode { idle, share, receive }

class PocPage extends StatefulWidget {
  const PocPage({
    super.key,
    this.initialUrl,
    this.productMode = false,
    this.startSharing = false,
    this.prepareNfcUrl,
    this.receivedBuilder,
    this.openReceivedLink,
  });

  final bool startSharing;
  final Future<String> Function(String)? prepareNfcUrl;
  final Widget Function(String url, String method)? receivedBuilder;
  final Future<void> Function(String url)? openReceivedLink;

  final bool productMode;

  final String? initialUrl;

  @override
  State<PocPage> createState() => _PocPageState();
}

class _PocPageState extends State<PocPage> with WidgetsBindingObserver {
  static const _nfc = MethodChannel('icard/poc_nfc');
  static const _events = EventChannel('icard/poc_events');

  late final StreamSubscription<dynamic> _subscription;
  bool _hasNfc = false;
  bool _enabled = false;
  bool _hasHce = false;
  bool _canTryListenB = false;
  bool _listenB = false;
  bool _canTryPrivateAid = false;
  bool _privateAid = false;
  bool _busy = false;
  int _roleEpoch = 0;
  String _card = 'A';
  _Mode _mode = _Mode.idle;
  String _message = UiCopy.chonVaiHoacDungQr;
  String? _received;
  String _receivedMethod = 'nfc';
  late final _publicUrl = TextEditingController(text: widget.initialUrl);

  String? get _shareUrl {
    final value = _publicUrl.text.trim();
    if (value.isEmpty) return widget.productMode ? null : _demoUrls[_card];
    return isPocShareUrl(value) ? value : null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = _events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error) => _show(error.toString()),
    );
    unawaited(_refresh(startSharing: widget.startSharing));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription.cancel());
    _publicUrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh({bool startSharing = false}) async {
    try {
      final status = await _nfc.invokeMapMethod<String, bool>('status');
      if (!mounted) return;
      setState(() {
        _hasNfc = status?['nfc'] ?? false;
        _enabled = status?['enabled'] ?? false;
        _hasHce = status?['hce'] ?? false;
        _canTryPrivateAid = status?['canTryPrivateAid'] ?? false;
        _canTryListenB = status?['canTryListenB'] ?? false;
      });
      if (startSharing &&
          _enabled &&
          _hasHce &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await _setMode(_Mode.share);
      }
    } on PlatformException catch (error) {
      _show(error.message ?? UiCopy.khongKiemTraDuocNfc);
    }
  }

  void _show(String message) {
    if (mounted) setState(() => _message = message);
  }

  void _onEvent(Object? event) {
    if (!mounted || event is! Map) return;
    switch (event['type']) {
      case 'read':
        final url = event['url'] as String?;
        if (url != null && isPocShareUrl(url)) {
          _accept(
            url,
            widget.productMode ? 'NFC' : 'NFC · ${event['ms']} ms đọc APDU',
            method: 'nfc',
          );
        }
      case 'paused':
        _roleEpoch++;
        setState(() {
          _mode = _Mode.idle;
          _busy = false;
          if (_received == null) {
            _message = UiCopy.daDungNfcKhiRoiUngDungChon;
          }
        });
      case 'error':
        _show(
          "Đọc chưa xong. Nhấc hai máy rồi chạm lại. ${event['message'] ?? ''}",
        );
    }
  }

  void _accept(String url, String transport, {required String method}) {
    var label = UiCopy.lienKet;
    for (final sample in _demoUrls.entries) {
      if (sample.value == url) {
        label = 'thẻ ${sample.key}';
        break;
      }
    }
    setState(() {
      _received = url;
      _receivedMethod = method;
      _message = 'Đã nhận $label · $transport';
    });
    unawaited(HapticFeedback.mediumImpact());
    unawaited(SystemSound.play(SystemSoundType.click));
  }

  Future<bool> _setMode(_Mode mode) async {
    if (_busy || (mode != _Mode.idle && _mode != _Mode.idle)) return false;
    final url = _shareUrl;
    if (mode == _Mode.share && url == null) {
      _show(UiCopy.nhapUrlHttpsHopLeToiDa200);
      return false;
    }

    final epoch = ++_roleEpoch;
    setState(() {
      _busy = true;
      _received = null;
    });
    try {
      final action = switch (mode) {
        _Mode.share => 'share',
        _Mode.receive => 'receive',
        _Mode.idle => 'stop',
      };
      String? payloadUrl = url;
      if (mode == _Mode.share && url != null && widget.prepareNfcUrl != null) {
        payloadUrl = await widget.prepareNfcUrl!(url);
        if (!mounted ||
            epoch != _roleEpoch ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
          return false;
        }
      }
      final protection = await _nfc.invokeMethod<String>(action, {
        'url': payloadUrl,
        'privateAid': widget.productMode || (_canTryPrivateAid && _privateAid),
        'listenB': _canTryListenB && _listenB,
      });
      if (!mounted || epoch != _roleEpoch) return false;
      setState(() {
        _mode = mode;
        if (_received != null) return;
        _message = switch (mode) {
          _Mode.share => switch (protection) {
            'listen_b' => UiCopy.dangPhatDaYeuCauChiNgheNfc,
            'dispatch' => UiCopy.dangPhatVoiCauHinhNfcCuaHe,
            _ => UiCopy.dangPhatAndroidDungCauHinhMacDinh,
          },
          _Mode.receive => UiCopy.dangNhanApVungAntenHaiMayVa,
          _Mode.idle => UiCopy.daDungNfc,
        };
      });
      return true;
    } on PlatformException catch (error) {
      if (mounted && epoch == _roleEpoch) {
        _show(error.message ?? UiCopy.khongTheDoiTrangThaiNfc);
      }
      return false;
    } finally {
      if (mounted && epoch == _roleEpoch) setState(() => _busy = false);
    }
  }

  Future<void> _rearm() async {
    final previous = _received;
    if (_busy || _mode != _Mode.receive || previous == null) return;
    final epoch = _roleEpoch;
    setState(() {
      _busy = true;
      _received = null;
      _message = UiCopy.dangChoLuotMoiTachHaiMayRoi;
    });
    try {
      await _nfc.invokeMethod<void>('rearm');
    } on PlatformException catch (error) {
      if (mounted && epoch == _roleEpoch) {
        setState(() {
          _received = previous;
          _message = error.message ?? UiCopy.chuaTheBatDauLuotNhanMoi;
        });
      }
    } finally {
      if (mounted && epoch == _roleEpoch) setState(() => _busy = false);
    }
  }

  Future<void> _qr({required bool scan}) async {
    final shareUrl = _shareUrl;
    if (!scan && shareUrl == null) {
      _show(UiCopy.nhapUrlHttpsHopLeToiDa200);
      return;
    }
    if (!await _setMode(_Mode.idle) || !mounted) return;

    if (!scan && shareUrl != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => PocQrPreview(url: shareUrl)),
      );
      return;
    }

    final url = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const _QrScanner()));
    if (mounted && url != null && isPocShareUrl(url)) {
      _accept(url, 'QR', method: 'qr');
    }
  }

  Future<void> _openReceivedUrl(String url) async {
    try {
      if (widget.openReceivedLink case final open?) {
        await open(url);
        return;
      }
      await _nfc.invokeMethod<void>('openUrl', {'url': url});
    } on PlatformException catch (error) {
      _show(error.message ?? UiCopy.khongMoDuocLienKet);
    }
  }

  Future<void> _settings() async {
    try {
      await _nfc.invokeMethod<void>('settings');
    } on PlatformException catch (error) {
      _show(error.message ?? UiCopy.hayBatNfcTrongCaiDatAndroid);
    }
  }

  Widget _buildProduct(String? shareUrl) {
    if (shareUrl != null) {
      final sharing = _mode == _Mode.share;
      return PocQrPreview(
        url: shareUrl,
        title: UiCopy.chiaSeDanhThiep,
        hideUrl: widget.productMode,
        details: [
          if (sharing) const _NfcPulse(),
          const SizedBox(height: 16),
          Text(
            sharing
                ? UiCopy.duaHaiMayLaiGanKhachCungCo
                : UiCopy.khachCoTheQuetMaQrHoacCham,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy || (!sharing && !(_enabled && _hasHce))
                ? null
                : () => _setMode(sharing ? _Mode.idle : _Mode.share),
            icon: const Icon(Icons.nfc_rounded),
            label: Text(sharing ? UiCopy.dungNfc : UiCopy.batChiaSeNfc),
          ),
          if (_hasNfc && !_enabled)
            TextButton(
              onPressed: _settings,
              child: const Text(UiCopy.moCaiDatNfc),
            ),
          OutlinedButton.icon(
            onPressed: () => shareCardLink(context, shareUrl),
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text(UiCopy.guiLienKet),
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: shareUrl));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text(UiCopy.daSaoChepLienKet)),
                );
              }
            },
            icon: const Icon(Icons.link_rounded),
            label: const Text(UiCopy.saoChepLienKet),
          ),
          if (!sharing &&
              _message != UiCopy.chonVaiHoacDungQr &&
              _message != UiCopy.daDungNfc)
            Text(_message),
        ],
      );
    }
    final receiving = _mode == _Mode.receive;
    final received = _received;
    return Scaffold(
      appBar: AppBar(title: const Text(UiCopy.nhanDanhThiep)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (received != null)
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UiCopy.daNhanLienKet,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (widget.receivedBuilder case final builder?)
                      KeyedSubtree(
                        key: ValueKey((received, _receivedMethod)),
                        child: builder(received, _receivedMethod),
                      )
                    else
                      SelectableText(received),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _openReceivedUrl(received),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text(UiCopy.moLienKet),
                    ),
                  ],
                ),
              ),
            ),
          if (receiving) ...[
            if (received == null) const _NfcPulse(),
            const SizedBox(height: 10),
            Semantics(liveRegion: true, child: Text(_message)),
            if (received != null)
              TextButton(
                onPressed: _busy ? null : _rearm,
                child: const Text(UiCopy.nhanLuotMoi),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || receiving ? null : () => _qr(scan: true),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text(UiCopy.quetMaQr),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy || (!receiving && !_enabled)
                ? null
                : () => _setMode(receiving ? _Mode.idle : _Mode.receive),
            icon: const Icon(Icons.nfc_rounded),
            label: Text(
              receiving ? UiCopy.dungNhanNfc : UiCopy.nhanTuICardQuaNfc,
            ),
          ),
          if (_hasNfc && !_enabled)
            TextButton(
              onPressed: _settings,
              child: const Text(UiCopy.moCaiDatNfc),
            ),
          if (!receiving &&
              _message != UiCopy.chonVaiHoacDungQr &&
              _message != UiCopy.daDungNfc &&
              received == null)
            Text(_message),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shareUrl = _shareUrl;
    if (widget.productMode) return _buildProduct(shareUrl);
    if (_mode == _Mode.share && shareUrl != null) {
      return PocQrPreview(
        url: shareUrl,
        title: UiCopy.chiaSeDanhThiep,
        hideUrl: widget.productMode,
        details: [
          const SizedBox(height: 16),
          Text(_message, textAlign: TextAlign.center),
          const PocNfcDiagnostics(),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _busy ? null : () => _setMode(_Mode.idle),
            child: const Text(UiCopy.dungNfc),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text(UiCopy.chamQuet)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              UiCopy.banThuNfcVaQr,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'NFC ${!_hasNfc ? 'không hỗ trợ' : (_enabled ? 'đang bật' : UiCopy.dangTat)}'
              ' · HCE ${_hasHce ? 'có' : 'không'}',
            ),
            const SizedBox(height: 12),
            if (_hasNfc && !_enabled)
              OutlinedButton(
                onPressed: _settings,
                child: const Text(UiCopy.moCaiDatNfc),
              ),
            Wrap(
              spacing: 12,
              children: [
                for (final card in _demoUrls.keys)
                  ChoiceChip(
                    label: Text('Thẻ $card'),
                    selected: _card == card,
                    onSelected: !_busy && _mode == _Mode.idle
                        ? (_) => setState(() => _card = card)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _publicUrl,
              enabled: !_busy && _mode == _Mode.idle,
              keyboardType: TextInputType.url,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: UiCopy.urlHoSoCongKhai,
                hintText: 'https://example.com/',
                helperText: UiCopy.deTrongDeDungTheThuAB,
              ),
            ),
            Text(switch (_mode) {
              _Mode.idle => UiCopy.vaiHienTaiChuaChon,
              _Mode.share => UiCopy.vaiHienTaiPhatNfc,
              _Mode.receive => UiCopy.vaiHienTaiNhanNfc,
            }),
            if (_canTryPrivateAid)
              SwitchListTile(
                title: const Text(UiCopy.thuNhanBangAidRieng),
                subtitle: const Text(UiCopy.dungKhiCaHaiMayCaiBanThu),
                value: _privateAid,
                onChanged: !_busy && _mode == _Mode.idle
                    ? (value) => setState(() => _privateAid = value)
                    : null,
              ),
            if (_canTryListenB)
              SwitchListTile(
                title: const Text(UiCopy.thuChiNgheNfcB),
                subtitle: const Text(UiCopy.deTatDeDungCauHinhNfcHe),
                value: _listenB,
                onChanged: !_busy && _mode == _Mode.idle
                    ? (value) => setState(() => _listenB = value)
                    : null,
              ),
            FilledButton(
              onPressed: !_busy && _mode == _Mode.idle && _enabled && _hasHce
                  ? () => _setMode(_Mode.share)
                  : null,
              child: const Text(UiCopy.chiaSeNfc),
            ),
            FilledButton.tonal(
              onPressed: !_busy && _mode == _Mode.idle && _enabled
                  ? () => _setMode(_Mode.receive)
                  : null,
              child: const Text(UiCopy.nhanNfcThuNghiem),
            ),
            TextButton(
              onPressed: !_busy && _mode != _Mode.idle
                  ? () => _setMode(_Mode.idle)
                  : null,
              child: const Text(UiCopy.dungNfc),
            ),
            TextButton(
              onPressed: !_busy && _mode == _Mode.receive && _received != null
                  ? _rearm
                  : null,
              child: const Text(UiCopy.nhanLuotMoi),
            ),
            OutlinedButton(
              onPressed: !_busy && _mode == _Mode.idle
                  ? () => _qr(scan: false)
                  : null,
              child: const Text(UiCopy.hienQr),
            ),
            OutlinedButton(
              onPressed: !_busy && _mode == _Mode.idle
                  ? () => _qr(scan: true)
                  : null,
              child: const Text(UiCopy.quetQr),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Card(
                key: ValueKey(_received ?? _message),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_message),
                      if (_received case final url?) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: () => _openReceivedUrl(url),
                          icon: const Icon(Icons.open_in_new),
                          label: const Text(UiCopy.moLienKet),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(url),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrScanner extends StatefulWidget {
  const _QrScanner();

  @override
  State<_QrScanner> createState() => _QrScannerState();
}

class _QrScannerState extends State<_QrScanner> {
  bool _returned = false;
  bool _unknownQr = false;

  void _detect(BarcodeCapture capture) {
    if (_returned || !mounted) return;
    for (final barcode in capture.barcodes) {
      if (barcode.format != BarcodeFormat.qrCode) continue;
      final url = barcode.rawValue;
      if (url != null && isPocShareUrl(url)) {
        _returned = true;
        Navigator.of(context).pop(url);
        return;
      }
    }
    if (!_unknownQr) setState(() => _unknownQr = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(UiCopy.quetQrTheThu)),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              onDetect: _detect,
              errorBuilder: (context, error) => Center(
                child: Text('Không mở được camera (${error.errorCode.name}).'),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _unknownQr
                    ? UiCopy.hayQuetQrChuaUrlHttps
                    : UiCopy.duaQrVaoKhungHinh,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NfcPulse extends StatelessWidget {
  const _NfcPulse();

  @override
  Widget build(BuildContext context) => Center(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 820),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => SizedBox.square(
        dimension: 61,
        child: CustomPaint(
          painter: _NfcRings(progress),
          child: const Icon(
            Icons.nfc_rounded,
            color: IcardTokens.forest,
            size: 25,
          ),
        ),
      ),
    ),
  );
}

class _NfcRings extends CustomPainter {
  const _NfcRings(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final mark = size.center(Offset.zero);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    for (final unit in [0.0, 1.0]) {
      brush.color = IcardTokens.forest.withValues(alpha: .33 - unit * .12);
      canvas.drawCircle(mark, 19 + unit * 6 + progress * 4, brush);
    }
  }

  @override
  bool shouldRepaint(_NfcRings oldDelegate) => oldDelegate.progress != progress;
}
