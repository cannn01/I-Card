import 'package:icard/design/ui_copy.dart';

import 'package:material_ui/material_ui.dart';

import 'network_service.dart';

class ReceiveCard extends StatefulWidget {
  const ReceiveCard({
    super.key,
    required this.link,
    required this.method,
    required this.service,
  });

  final ReceivedLink link;
  final String method;
  final NetworkService service;

  @override
  State<ReceiveCard> createState() => _ReceiveCardState();
}

class _ReceiveCardState extends State<ReceiveCard> {
  late Future<String> _saved = _store();
  Future<Map<String, dynamic>?>? _preview;
  bool _sending = false;
  String? _invite;

  @override
  void initState() {
    super.initState();
    final id = widget.link.cardId;
    if (id != null) _preview = _loadPreview(id);
  }

  Future<Map<String, dynamic>?> _loadPreview(String id) async {
    try {
      return await widget.service.publicCard(id);
    } catch (_) {
      return null;
    }
  }

  Future<String> _store() => widget.service.record(widget.link, widget.method);

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final sent = await widget.service.invite(widget.link, widget.method);
      if (mounted) {
        setState(
          () => _invite = switch (sent) {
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
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: _preview,
    builder: (context, result) {
      final name = result.data?['name'] as String?;
      final title = result.data?['title'] as String?;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (name != null)
            Text(name, style: Theme.of(context).textTheme.headlineSmall),
          if (title != null && title.isNotEmpty) Text(title),
          const SizedBox(height: 8),
          FutureBuilder<String>(
            future: _saved,
            builder: (context, saved) {
              if (saved.hasError) {
                return TextButton.icon(
                  onPressed: () => setState(() => _saved = _store()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text(UiCopy.chuaLuuDuocThuLai),
                );
              }
              if (!saved.hasData) {
                return const LinearProgressIndicator(minHeight: 2);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(UiCopy.daLuuVaoDanhThiepDaNhan),
                  if (widget.link.cardId != null) ...[
                    const SizedBox(height: 8),
                    if (_invite case final status?)
                      Semantics(liveRegion: true, child: Text(status))
                    else if (widget.link.connect)
                      FilledButton.icon(
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: Text(
                          _sending ? UiCopy.dangGui : UiCopy.guiLoiMoiKetBan,
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: Text(_sending ? UiCopy.dangGui : UiCopy.ketNoi),
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      );
    },
  );
}
