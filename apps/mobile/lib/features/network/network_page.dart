import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:icard/design/ui_copy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design/icard_theme.dart';
import '../cards/card_design.dart';
import '../poc/poc_share_tools.dart';
import 'network_service.dart';

const mapsEnabled = String.fromEnvironment('ICARD_GOOGLE_MAPS_KEY') != '';
const _labels = {
  '': UiCopy.chuaGanNhan,
  'client': UiCopy.khachHang,
  'partner': UiCopy.doiTac,
  'friend': UiCopy.banBe,
};

Future<void> _open(
  BuildContext context,
  Uri uri, {
  bool webPreview = false,
}) async {
  var okay = false;
  try {
    okay = await launchUrl(
      uri,
      mode: webPreview
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
  } on Exception {
    okay = false;
  }
  if (!okay && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(UiCopy.chuaMoDuocLienKet)));
  }
}

class NetworkPage extends StatefulWidget {
  const NetworkPage({
    super.key,
    required this.service,
    required this.onReceive,
  });

  final NetworkService service;
  final VoidCallback onReceive;

  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> {
  Timer? _refresh;
  StreamSubscription<List<Map<String, dynamic>>>? _receivedUpdates;
  final _search = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  List<Map<String, dynamic>> _cards = [];
  final _deletingReceived = <String>{};
  final _deletedReceived = <String>{};
  bool _loading = true;
  bool _failed = false;
  bool _running = false;
  bool _byName = false;
  bool _map = false;
  var _section = 0;
  var _category = '*';
  DateTimeRange? _range;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _receivedUpdates = widget.service.watchReceived().listen(
      (cards) {
        if (mounted) setState(() => _cards = _withoutDeletedCards(cards));
      },
      onError: (Object _) {
        // Periodic refresh also covers installations without Realtime.
      },
    );
    _refresh = Timer.periodic(const Duration(seconds: 20), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_load());
      }
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    unawaited(_receivedUpdates?.cancel());
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_running) return;
    _running = true;
    try {
      final (people, cards) = await (
        widget.service.connections(),
        widget.service.received(),
      ).wait;
      if (mounted) {
        setState(() {
          _people = people;
          _cards = _withoutDeletedCards(cards);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _running = false;
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  // A fetch or Realtime snapshot can still contain a recently deleted row.
  List<Map<String, dynamic>> _withoutDeletedCards(
    List<Map<String, dynamic>> cards,
  ) => cards.where((card) => !_deletedReceived.contains(card['id'])).toList();

  String _name(Map<String, dynamic> item) {
    final name = item['name'] as String? ?? '';
    if (name.isNotEmpty) return name;
    final url = Uri.tryParse(item['url'] as String? ?? '');
    return url != null && url.host.isNotEmpty ? url.host : UiCopy.hoSoRiengTu;
  }

  List<Map<String, dynamic>> get _visible {
    final text = _search.text.trim().toLowerCase();
    final source = switch (_section) {
      0 => _people.where((x) => x['status'] == 'accepted'),
      1 => _people.where((x) => x['status'] != 'accepted'),
      _ => _cards,
    };
    final rows = source.where((x) {
      final saved = _savedFor(x);
      final search = '${_name(x)} ${x['title'] ?? ''} ${saved?['note'] ?? ''}';
      return search.toLowerCase().contains(text) &&
          (_category == '*' || (saved?['category'] ?? '') == _category);
    }).toList();
    if (_byName) {
      rows.sort(
        (a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()),
      );
    }
    return rows;
  }

  Map<String, dynamic>? _savedFor(Map<String, dynamic> row) {
    if (row.containsKey('met_at')) return row;
    final cardId = row['card_id'];
    return cardId == null
        ? null
        : _cards.where((item) => item['card_id'] == cardId).firstOrNull;
  }

  Future<void> _respond(String id, String action) async {
    try {
      final changed = await widget.service.action(id, action);
      await _load();
      if (mounted && changed && action == 'accept') {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.haiBanDaKetNoi)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(UiCopy.chuaCapNhatDuocKetNoi)),
        );
      }
    }
  }

  Future<void> _details(Map<String, dynamic> item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ContactDetail(
          item: item,
          name: _name(item),
          saved: _savedFor(item),
          service: widget.service,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _filterDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _range,
    );
    if (mounted && range != null) setState(() => _range = range);
  }

  Future<void> _hideFromMap(Map<String, dynamic> row) async {
    if (!await _confirmMapRemoval(context) || !mounted) return;
    try {
      await widget.service.hideFromMap(row['id'] as String);
      if (!mounted) return;
      setState(
        () => _cards = [
          for (final card in _cards)
            if (card['id'] == row['id'])
              {...card, 'hidden_from_map': true}
            else
              card,
        ],
      );
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.chuaLuuDuoc)));
      }
    }
  }

  Future<void> _deleteReceived(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    if (_deletingReceived.contains(id) || _deletedReceived.contains(id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text(UiCopy.xoaDanhThiepDaNhan),
        content: Text(UiCopy.xacNhanXoaDanhThiepDaNhan(_name(row))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text(UiCopy.huy),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            child: const Text(UiCopy.xoa),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deletingReceived.add(id));
    try {
      await widget.service.deleteReceivedCard(id);
      if (!mounted) return;
      setState(() {
        _deletedReceived.add(id);
        _cards = _withoutDeletedCards(_cards);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(UiCopy.daXoaDanhThiepDaNhan)),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(UiCopy.chuaXoaDanhThiepDaNhan)),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingReceived.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          if (!compact) ...[
            Text(
              UiCopy.ketNoi,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 8),
          ],
          FilledButton.icon(
            onPressed: widget.onReceive,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text(UiCopy.nhanDanhThiep),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 0,
                label: Text(UiCopy.banBe, textAlign: TextAlign.center),
              ),
              ButtonSegment(
                value: 1,
                label: Text(UiCopy.loiMoi, textAlign: TextAlign.center),
              ),
              ButtonSegment(
                value: 2,
                label: Text(UiCopy.daNhan, textAlign: TextAlign.center),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (value) => setState(() {
              _section = value.first;
              _map = false;
              _category = '*';
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: UiCopy.timNguoiHoacGhiChu,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _byName = !_byName),
                  child: _NetworkTool(
                    Icons.sort_rounded,
                    _byName ? UiCopy.theoTen : UiCopy.moiNhat,
                  ),
                ),
              ),
              Expanded(
                child: PopupMenuButton<String>(
                  tooltip: UiCopy.locTheoNhan,
                  onSelected: (value) => setState(() => _category = value),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: '*',
                      child: Text(UiCopy.tatCaNhan),
                    ),
                    for (final item in _labels.entries)
                      PopupMenuItem(value: item.key, child: Text(item.value)),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 2,
                    ),
                    child: _NetworkTool(
                      Icons.filter_list_rounded,
                      _labels[_category] ?? UiCopy.tatCaNhan,
                    ),
                  ),
                ),
              ),
              if (_section == 2)
                Expanded(
                  child: TextButton(
                    onPressed: () => setState(() => _map = !_map),
                    child: _NetworkTool(
                      _map ? Icons.list_rounded : Icons.map_outlined,
                      _map ? UiCopy.danhSach : UiCopy.banDo,
                    ),
                  ),
                ),
            ],
          ),
          if (_loading) const IcardSkeleton(),
          if (_failed)
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(UiCopy.chuaTaiDuocThuLai),
            ),
          if (!_loading && !_failed && !_map && rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 38),
              child: Column(
                children: [
                  Icon(
                    Icons.people_outline_rounded,
                    size: 46,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _category != '*' || _search.text.trim().isNotEmpty
                        ? UiCopy.khongKhopBoLoc
                        : switch (_section) {
                            0 => UiCopy.chuaCoBanBe,
                            1 => UiCopy.chuaCoLoiMoi,
                            _ => UiCopy.chuaNhanDanhThiep,
                          },
                  ),
                ],
              ),
            ),
          if (_map) ...[
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _filterDates,
                  icon: const Icon(Icons.date_range_outlined),
                  label: const Text(UiCopy.locTheoNgay),
                ),
                if (_range != null)
                  TextButton(
                    onPressed: () => setState(() => _range = null),
                    child: const Text(UiCopy.xoaLocNgay),
                  ),
              ],
            ),
            _MeetMap(
              rows: rows.where((x) {
                final day = DateTime.tryParse(
                  (x['located_at'] ?? x['met_at']) as String? ?? '',
                )?.toLocal();
                final range = _range;
                if (range == null) return true;
                return day != null &&
                    !day.isBefore(range.start) &&
                    day.isBefore(
                      DateTime(
                        range.end.year,
                        range.end.month,
                        range.end.day + 1,
                      ),
                    );
              }).toList(),
              onOpen: _details,
              onHide: _hideFromMap,
              nameOf: _name,
            ),
          ] else
            for (final item in rows) _row(item),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> row) {
    final name = _name(row);
    final saved = _savedFor(row);
    final status = row['status'];
    final date = DateTime.tryParse(saved?['met_at'] as String? ?? '')
        ?.toLocal();
    final details = [
      if (row['title'] case final String title when title.isNotEmpty) title,
      if (date != null) MaterialLocalizations.of(context).formatShortDate(date),
      if (saved?['place'] case final String place when place.isNotEmpty) place,
      if (status == 'incoming') UiCopy.loiMoiDen,
      if (status == 'outgoing') UiCopy.daGuiLoiMoi,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(top: 9),
      child: Column(
        children: [
          ListTile(
            onTap: () => _details(row),
            leading: CircleAvatar(
              child: Text(name.characters.firstOrNull?.toUpperCase() ?? 'I'),
            ),
            title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: details.isEmpty
                ? null
                : Text(details, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: status == null
                ? PopupMenuButton<String>(
                    tooltip: UiCopy.tuyChonDanhThiepDaNhan,
                    enabled: !_deletingReceived.contains(row['id']),
                    onSelected: (_) => _deleteReceived(row),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(UiCopy.xoaDanhThiep),
                      ),
                    ],
                  )
                : PopupMenuButton<String>(
                    tooltip: UiCopy.tuyChonKetNoi,
                    onSelected: (action) async {
                      if (action == 'block') {
                        final okay = await showDialog<bool>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                            title: const Text(UiCopy.chanKetNoiNay),
                            content: const Text(
                              UiCopy.loiMoiGiuaHaiTaiKhoanSeBi,
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog, false),
                                child: const Text(UiCopy.quayLai),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialog, true),
                                child: const Text(UiCopy.chan),
                              ),
                            ],
                          ),
                        );
                        if (okay != true || !mounted) return;
                      }
                      await _respond(row['id'] as String, action);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'remove',
                        child: Text(switch (status) {
                          'accepted' => UiCopy.huyKetBan,
                          'incoming' => UiCopy.tuChoi,
                          _ => UiCopy.rutLoiMoi,
                        }),
                      ),
                      const PopupMenuItem(
                        value: 'block',
                        child: Text(UiCopy.chan),
                      ),
                    ],
                  ),
          ),
          if (status == 'incoming')
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: OutlinedButton(
                onPressed: () => _respond(row['id'] as String, 'accept'),
                child: const Text(UiCopy.chapNhan),
              ),
            ),
        ],
      ),
    );
  }
}

class _NetworkTool extends StatelessWidget {
  const _NetworkTool(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 4),
      Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

const _mapStyle = '''[
  {"elementType":"geometry","stylers":[{"color":"#f3f0e6"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#b5d4d6"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#dceadf"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]}
]''';

class _MeetMap extends StatelessWidget {
  const _MeetMap({
    required this.rows,
    required this.onOpen,
    required this.onHide,
    required this.nameOf,
  });
  final List<Map<String, dynamic>> rows;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final ValueChanged<Map<String, dynamic>> onHide;
  final String Function(Map<String, dynamic>) nameOf;

  @override
  Widget build(BuildContext context) {
    final plotted = rows
        .where(
          (row) =>
              row['hidden_from_map'] != true &&
              row['latitude'] is num &&
              row['longitude'] is num,
        )
        .toList();
    if (plotted.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 30),
        child: Center(child: Text(UiCopy.chuaCoDiaDiemDaLuu)),
      );
    }
    if (!mapsEnabled) {
      return Column(
        children: [
          const Text(UiCopy.banDoTrongAppCanCauHinhGoogle),
          for (final row in plotted)
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(nameOf(row)),
              subtitle: Text(_locationLabel(row)),
              onTap: () => onOpen(row),
              trailing: IconButton(
                onPressed: () => onHide(row),
                tooltip: UiCopy.xoaKhoiBanDo,
                icon: const Icon(Icons.location_off_outlined),
              ),
            ),
        ],
      );
    }
    const cluster = ClusterManagerId('meetings');
    final rowsAtPosition = <LatLng, List<Map<String, dynamic>>>{};
    for (final row in plotted) {
      (rowsAtPosition[_latLng(row)] ??= []).add(row);
    }
    final rowsByMarker = {
      for (final group in rowsAtPosition.values)
        MarkerId(group.first['id'] as String): group,
    };
    return SizedBox(
      height: 430,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: _ZoomableMap(
          style: _mapStyle,
          initialCameraPosition: CameraPosition(
            target: _latLng(plotted.first),
            zoom: 10,
          ),
          clusterManagers: {
            ClusterManager(
              clusterManagerId: cluster,
              onClusterTap: (group) => _openPins(context, [
                for (final id in group.markerIds) ...?rowsByMarker[id],
              ]),
            ),
          },
          markers: {
            for (final entry in rowsByMarker.entries)
              Marker(
                markerId: entry.key,
                clusterManagerId: cluster,
                position: _latLng(entry.value.first),
                icon: entry.value.length > 1
                    ? BitmapDescriptor.defaultMarkerWithHue(
                        BitmapDescriptor.hueAzure,
                      )
                    : BitmapDescriptor.defaultMarker,
                onTap: () => _openPins(context, entry.value),
              ),
          },
        ),
      ),
    );
  }

  Future<void> _openPins(
    BuildContext context,
    List<Map<String, dynamic>> items,
  ) async {
    if (items.isEmpty || !context.mounted) return;
    var item = items.first;
    if (items.length > 1) {
      final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (sheet) => SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Text(
                    UiCopy.danhThiepTrongCum(items.length),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                );
              }
              final row = items[index - 1];
              final date = _meetingDate(context, row);
              return ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(nameOf(row)),
                subtitle: Text([_locationLabel(row), ?date].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(sheet, row),
              );
            },
          ),
        ),
      );
      if (picked == null || !context.mounted) return;
      item = picked;
    }
    final date = _meetingDate(context, item);
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        minimum: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(nameOf(item), style: Theme.of(sheet).textTheme.titleLarge),
              Text(_locationLabel(item)),
              if (date != null) Text(date),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(sheet, 'open'),
                child: const Text(UiCopy.xemDanhThiep),
              ),
              OutlinedButton(
                onPressed: () => _directions(sheet, item),
                child: const Text(UiCopy.chiDuong),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet, 'hide'),
                child: const Text(UiCopy.xoaKhoiBanDo),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'open') onOpen(item);
    if (action == 'hide') onHide(item);
  }
}

Future<bool> _confirmMapRemoval(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text(UiCopy.xoaKhoiBanDo),
        content: const Text(UiCopy.danhThiepVanTrongDaNhan),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text(UiCopy.quayLai),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text(UiCopy.xoaKhoiBanDo),
          ),
        ],
      ),
    ) ??
    false;

String? _meetingDate(BuildContext context, Map<String, dynamic> row) {
  final date = DateTime.tryParse(
    (row['located_at'] ?? row['met_at']) as String? ?? '',
  );
  return date == null
      ? null
      : MaterialLocalizations.of(context).formatShortDate(date.toLocal());
}

class _ZoomableMap extends StatefulWidget {
  const _ZoomableMap({
    required this.initialCameraPosition,
    required this.markers,
    this.clusterManagers = const {},
    this.onTap,
    this.style,
  });

  final CameraPosition initialCameraPosition;
  final Set<Marker> markers;
  final Set<ClusterManager> clusterManagers;
  final ValueChanged<LatLng>? onTap;
  final String? style;

  @override
  State<_ZoomableMap> createState() => _ZoomableMapState();
}

class _ZoomableMapState extends State<_ZoomableMap> {
  // Let the map handle drags and pinches that start inside it.
  static final _gestures = <Factory<OneSequenceGestureRecognizer>>{
    Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
  };

  GoogleMapController? _controller;

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        GoogleMap(
          initialCameraPosition: widget.initialCameraPosition,
          markers: widget.markers,
          clusterManagers: widget.clusterManagers,
          gestureRecognizers: _gestures,
          zoomGesturesEnabled: true,
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          style: widget.style,
          onTap: widget.onTap,
          onMapCreated: (value) {
            if (mounted) setState(() => _controller = value);
          },
        ),
        PositionedDirectional(
          top: 10,
          end: 10,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            elevation: 2,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: UiCopy.phongToBanDo,
                  icon: const Icon(Icons.add),
                  onPressed: controller == null
                      ? null
                      : () => controller.animateCamera(CameraUpdate.zoomIn()),
                ),
                IconButton(
                  tooltip: UiCopy.thuNhoBanDo,
                  icon: const Icon(Icons.remove),
                  onPressed: controller == null
                      ? null
                      : () => controller.animateCamera(CameraUpdate.zoomOut()),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

LatLng _latLng(Map<String, dynamic> row) => LatLng(
  (row['latitude'] as num).toDouble(),
  (row['longitude'] as num).toDouble(),
);

String _locationLabel(Map<String, dynamic> row) {
  final place = row['place'] as String? ?? '';
  final point = _latLng(row);
  return place.isEmpty
      ? '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}'
      : place;
}

Future<void> _directions(BuildContext context, Map<String, dynamic> row) {
  final point = _latLng(row);
  return _open(
    context,
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${point.latitude},${point.longitude}',
    }),
  );
}

class ContactDetail extends StatefulWidget {
  const ContactDetail({
    super.key,
    required this.item,
    required this.saved,
    required this.service,
    required this.name,
    this.incoming,
    this.ownProfileUrl,
  });
  final Map<String, dynamic> item;
  final Map<String, dynamic>? saved;
  final NetworkService service;
  final String name;
  final ReceivedLink? incoming;
  final String? Function()? ownProfileUrl;

  @override
  State<ContactDetail> createState() => _ContactDetailState();
}

class _ContactDetailState extends State<ContactDetail> {
  late Map<String, dynamic>? _saved = widget.saved == null
      ? null
      : {...widget.saved!};
  late final _note = TextEditingController(
    text: _saved?['note'] as String? ?? '',
  );
  late final Future<Map<String, dynamic>?> _profile = _readProfile();
  late String _category = _saved?['category'] as String? ?? '';
  bool _writing = false;

  String? _inviteStatus;

  @override
  void initState() {
    super.initState();
    final incoming = widget.incoming;
    if (incoming != null && !incoming.connect) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_saveContact(incoming.url));
      });
    }
  }

  Future<void> _invite() async {
    final link = widget.incoming;
    if (link == null || _writing || link.url == widget.ownProfileUrl?.call()) {
      return;
    }
    setState(() => _writing = true);
    try {
      final result = await widget.service.invite(link, 'link');
      if (mounted) {
        setState(
          () => _inviteStatus = switch (result) {
            'accepted' => UiCopy.haiBanDaKetNoi,
            'pending' => UiCopy.daGuiLoiMoiKetNoi,
            _ => UiCopy.nguoiNayHienKhongNhanLoiMoi,
          },
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(UiCopy.chuaGuiDuocLoiMoiVuiLongThu)),
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  String? _greeting(String name) {
    final ownUrl = widget.ownProfileUrl?.call();
    if (ownUrl != null && isPocShareUrl(ownUrl)) {
      return 'Chào $name, mình muốn kết nối với bạn. Đây là danh thiếp I-card của mình.\n$ownUrl';
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(UiCopy.congKhaiThiepDeChao)));
    return null;
  }

  Future<void> _greetOnZalo(Uri zalo, String name) async {
    final greeting = _greeting(name);
    if (greeting == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: greeting));
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.chuaLuuDuoc)));
      }
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(UiCopy.loiChaoDaSaoChep)));
    await _open(context, zalo);
  }

  Future<void> _greetByEmail(String email, String name) async {
    final greeting = _greeting(name);
    if (greeting == null) return;
    final subject = Uri.encodeComponent(UiCopy.loiChaoICard);
    final body = Uri.encodeComponent(greeting);
    final draft = Uri(
      scheme: 'mailto',
      path: email,
      query: 'subject=$subject&body=$body',
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final opened = await const MethodChannel('icard/contact')
            .invokeMethod<bool>('composeGmail', draft.toString());
        if (opened == true) return;
      } on Exception {
        // Devices without Gmail can use the configured email app.
      }
    }
    if (mounted) await _open(context, draft);
  }

  List<Widget> _publicProfile(Map<String, dynamic> card, String? url) {
    final design = CardDesign.fromJson(card['design']);
    final rawDesign = card['design'];
    final name = card['name'] as String? ?? widget.name;
    final rawPhone = card['phone'] as String? ?? '';
    final phone = rawPhone.replaceAll(RegExp(r'[ .()-]'), '');
    final rawZalo = card['zalo'] as String? ?? '';
    final zalo = isPocShareUrl(rawZalo) && Uri.parse(rawZalo).host == 'zalo.me'
        ? Uri.parse(rawZalo)
        : null;
    final rawEmail = design.extras['email']?.trim() ?? '';
    final email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(rawEmail)
        ? rawEmail
        : null;
    final whatsapp = (design.extras['whatsapp'] ?? '').replaceAll(
      RegExp(r'[ .()-]'),
      '',
    );
    final links = profileLinks(
      rawDesign is Map ? rawDesign : null,
      legacyWebsite: card['website'] as String?,
    );
    final contacts = <(IconData, String, VoidCallback?)>[
      if (RegExp(r'^\+?\d{5,20}$').hasMatch(phone))
        (
          Icons.call_outlined,
          UiCopy.goiDien,
          () => _open(context, Uri(scheme: 'tel', path: phone)),
        ),
      if (zalo != null)
        (
          Icons.chat_bubble_outline_rounded,
          UiCopy.zalo,
          () => _open(context, zalo),
        ),
      if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(whatsapp))
        (
          Icons.phone_in_talk_outlined,
          UiCopy.whatsapp,
          () => _open(context, Uri.https('wa.me', '/${whatsapp.substring(1)}')),
        ),
      if (email != null)
        (
          Icons.mail_outline_rounded,
          UiCopy.email,
          () => _open(context, Uri(scheme: 'mailto', path: email)),
        ),
    ];
    final details = [
      (UiCopy.linhVuc, design.extras['industry']),
      (UiCopy.chuyenMon, design.extras['specialty']),
      (UiCopy.diaChiLamViec, design.extras['address']),
      (UiCopy.gioiThieu, design.extras['bio'] ?? design.extras['tagline']),
    ];
    final incoming = widget.incoming;
    final quick = incoming?.connect == true;
    return [
      if (quick) ...[
        const SizedBox(height: 16),
        Text(UiCopy.ketBanNhanh, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (zalo != null)
          OutlinedButton.icon(
            onPressed: () => _greetOnZalo(zalo, name),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: const Text(
              UiCopy.moZaloSaoChep,
              textAlign: TextAlign.center,
            ),
          ),
        if (email != null)
          OutlinedButton.icon(
            onPressed: () => _greetByEmail(email, name),
            icon: const Icon(Icons.mail_outline_rounded),
            label: const Text(
              UiCopy.soanEmailChao,
              textAlign: TextAlign.center,
            ),
          ),
        if (zalo == null && email == null) const Text(UiCopy.khongCoKenhChao),
      ],
      if (incoming != null && incoming.url != widget.ownProfileUrl?.call())
        if (_inviteStatus case final status?)
          Text(status)
        else
          TextButton.icon(
            onPressed: _writing ? null : _invite,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text(UiCopy.guiLoiMoiKetBan),
          ),
      if (contacts.isNotEmpty) ...[
        const SizedBox(height: 12),
        IcardContactActions(actions: contacts),
      ],
      if (url != null && isPocShareUrl(url))
        TextButton(
          onPressed: () => _open(context, Uri.parse(url), webPreview: true),
          child: const Text(UiCopy.xemDanhThiepTrenWeb),
        ),
      if (links.isNotEmpty ||
          details.any((entry) => entry.$2?.isNotEmpty == true))
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, value) in details)
                if (value != null && value.isNotEmpty)
                  ListTile(title: Text(label), subtitle: Text(value)),
              for (final link in links)
                ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: Text(profileLinkLabel(link)),
                  trailing: const Icon(Icons.arrow_outward_rounded, size: 18),
                  onTap: () => _open(context, link),
                ),
            ],
          ),
        ),
      if (url != null && isPocShareUrl(url))
        TextButton(
          onPressed: () => _open(context, Uri.parse('$url/contact.vcf')),
          child: const Text(UiCopy.luuLienHe),
        ),
    ];
  }

  Future<Map<String, dynamic>?> _readProfile() async {
    final id = widget.item['card_id'] as String?;
    return id == null ? null : widget.service.publicCard(id);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _write(
    Future<void> Function() operation,
    VoidCallback apply,
  ) async {
    if (_writing) return;
    setState(() => _writing = true);
    try {
      await operation();
      if (mounted) {
        setState(apply);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.daLuu)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(UiCopy.chuaLuuDuoc)));
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _saveContact(String url) async {
    final link = ReceivedLink.parse(url);
    if (link == null || link.url == widget.ownProfileUrl?.call()) return;
    Map<String, dynamic>? saved;
    await _write(() async {
      final id = await widget.service.record(link, 'link');
      saved = (await widget.service.received()).firstWhere(
        (entry) => entry['id'] == id,
      );
    }, () => _saved = saved);
  }

  Future<void> _place() async {
    final row = _saved!;
    final point = row['latitude'] == null
        ? const LatLng(10.7769, 106.7009)
        : _latLng(row);
    final value = await showModalBottomSheet<MeetLocation>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LocationPicker(start: point),
    );
    if (!mounted || value == null) return;
    await _write(
      () => widget.service.saveLocation(row['id'] as String, value),
      () => row.addAll({
        'latitude': value.latitude,
        'longitude': value.longitude,
        'place': value.place,
        'hidden_from_map': false,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardId = widget.item['card_id'] as String?;
    final base = profileOrigin.replaceFirst(RegExp(r'/$'), '');
    final url = cardId == null
        ? widget.item['url'] as String?
        : '$base/c/$cardId';
    final row = _saved;
    return Scaffold(
      appBar: AppBar(title: const Text(UiCopy.hoSoLienHe)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          FutureBuilder<Map<String, dynamic>?>(
            future: _profile,
            builder: (context, state) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ContactIdentity(name: widget.name, card: state.data),
                if (state.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(minHeight: 2),
                if (state.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(UiCopy.chuaTaiDuocThuLai),
                  ),
                if (state.data case final card?) ..._publicProfile(card, url),
              ],
            ),
          ),
          if (widget.incoming != null &&
              widget.incoming?.connect != true &&
              row != null)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(UiCopy.daLuuVaoDanhThiepDaNhan),
            ),
          if (row == null &&
              url != null &&
              cardId != null &&
              widget.incoming?.connect != true)
            OutlinedButton(
              onPressed: _writing ? null : () => _saveContact(url),
              child: const Text(UiCopy.luuVaoDanhThiepDaNhan),
            ),
          if (row != null) ...[
            const SizedBox(height: 18),
            DropdownMenu<String>(
              initialSelection: _category,
              label: const Text(UiCopy.nhanRieng),
              dropdownMenuEntries: [
                for (final e in _labels.entries)
                  DropdownMenuEntry(value: e.key, label: e.value),
              ],
              onSelected: (value) => setState(() => _category = value ?? ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLength: 400,
              maxLines: 3,
              decoration: const InputDecoration(labelText: UiCopy.ghiChuRieng),
            ),
            OutlinedButton(
              onPressed: _writing
                  ? null
                  : () => _write(
                      () => widget.service.editCard(
                        row['id'] as String,
                        _category,
                        _note.text.trim(),
                      ),
                      () {},
                    ),
              child: const Text(UiCopy.luuGhiChu),
            ),
            if (row['hidden_from_map'] != true && row['latitude'] != null) ...[
              Text(_locationLabel(row)),
              TextButton(
                onPressed: () => _directions(context, row),
                child: const Text(UiCopy.chiDuong),
              ),
              TextButton(
                onPressed: _writing
                    ? null
                    : () async {
                        if (!await _confirmMapRemoval(context) || !mounted) {
                          return;
                        }
                        await _write(
                          () => widget.service.hideFromMap(row['id'] as String),
                          () => row.addAll({
                            'latitude': null,
                            'longitude': null,
                            'place': '',
                            'hidden_from_map': true,
                          }),
                        );
                      },
                child: const Text(UiCopy.xoaKhoiBanDo),
              ),
            ],
            TextButton(
              onPressed: _writing ? null : _place,
              child: const Text(UiCopy.chonDiaDiem),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactIdentity extends StatelessWidget {
  const _ContactIdentity({required this.name, required this.card});
  final String name;
  final Map<String, dynamic>? card;

  @override
  Widget build(BuildContext context) {
    final design = CardDesign.fromJson(card?['design']);
    final displayName = card?['name'] as String? ?? name;
    final subtitle = [
      card?['title'],
      card?['company'],
      design.extras['location'],
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 104,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: IcardTokens.masthead),
                ),
                if (design.profileCover case final cover?)
                  Image.memory(
                    cover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                const CustomPaint(painter: IcardPass()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: IcardTokens.mint,
                  foregroundImage: design.portrait == null
                      ? null
                      : MemoryImage(design.portrait!),
                  child: Text(
                    displayName.characters.firstOrNull?.toUpperCase() ?? 'I',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  displayName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (subtitle.isNotEmpty)
                  Text(subtitle, textAlign: TextAlign.center),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationPicker extends StatefulWidget {
  const _LocationPicker({required this.start});
  final LatLng start;

  @override
  State<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<_LocationPicker> {
  LatLng? _point;
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _place = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _lat.dispose();
    _lng.dispose();
    _place.dispose();
    super.dispose();
  }

  Future<void> _commit() async {
    final latitude = double.tryParse(_lat.text.replaceAll(',', '.'));
    final longitude = double.tryParse(_lng.text.replaceAll(',', '.'));
    final point =
        _point ??
        (latitude != null &&
                longitude != null &&
                latitude.isFinite &&
                longitude.isFinite &&
                latitude.abs() <= 90 &&
                longitude.abs() <= 180
            ? LatLng(latitude, longitude)
            : null);
    if (point == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(UiCopy.chonDiemHoacNhapToaDoHopLe)),
      );
      return;
    }
    setState(() => _saving = true);
    final place = _place.text.trim();
    final value = place.isEmpty
        ? await locate(point.latitude, point.longitude)
        : (latitude: point.latitude, longitude: point.longitude, place: place);
    if (mounted) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 14,
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            UiCopy.chonNoiDaGap,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          if (mapsEnabled)
            SizedBox(
              height: 240,
              child: _ZoomableMap(
                initialCameraPosition: CameraPosition(
                  target: widget.start,
                  zoom: 12,
                ),
                onTap: (point) => setState(() => _point = point),
                markers: {
                  if (_point case final point?)
                    Marker(
                      markerId: const MarkerId('selected'),
                      position: point,
                    ),
                },
              ),
            )
          else ...[
            TextField(
              controller: _lat,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: UiCopy.viDo),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _lng,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: UiCopy.kinhDo),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _place,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: UiCopy.tenDiaDiemTuyChon,
            ),
          ),
          FilledButton(
            onPressed: _saving ? null : _commit,
            child: const Text(UiCopy.luuDiaDiem),
          ),
        ],
      ),
    ),
  );
}
