import 'package:icard/design/ui_copy.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

bool isPocShareUrl(String value) {
  if (value.isEmpty ||
      value.length > 200 ||
      value.codeUnits.any((code) => code < 33 || code > 126)) {
    return false;
  }
  final uri = Uri.tryParse(value);
  return uri != null &&
      value.startsWith('https://') &&
      uri.host.isNotEmpty &&
      !uri.authority.contains('@');
}

class PocQrPreview extends StatelessWidget {
  const PocQrPreview({
    super.key,
    required this.url,
    this.title = UiCopy.maQrChiaSe,
    this.details = const [],
    this.hideUrl = false,
  });

  final String url;
  final String title;
  final List<Widget> details;
  final bool hideUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth - 48).clamp(1.0, 320.0);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: side.toDouble(),
                      child: QrImageView(
                        data: url,
                        padding: const EdgeInsets.all(20),
                        backgroundColor: Colors.white,
                        semanticsLabel: UiCopy.maQrLienKetChiaSe,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!hideUrl)
                      SelectableText(url, textAlign: TextAlign.center),
                    ...details,
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class PocNfcDiagnostics extends StatefulWidget {
  const PocNfcDiagnostics({super.key});

  @override
  State<PocNfcDiagnostics> createState() => _PocNfcDiagnosticsState();
}

class _PocNfcDiagnosticsState extends State<PocNfcDiagnostics> {
  static const _nfc = MethodChannel('icard/poc_nfc');
  late final _details = Stream<void>.periodic(
    const Duration(milliseconds: 500),
  ).asyncMap((_) => _nfc.invokeMapMethod<String, Object?>('shareDiagnostics'));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, Object?>?>(
      stream: _details,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(UiCopy.chuaDocDuocChanDoanNfc);
        }
        final values = snapshot.data;
        final observe = switch (values?['observe']) {
          'on' => UiCopy.dangBat,
          'off' => UiCopy.dangTat,
          'n/a' => UiCopy.khongHoTro,
          _ => UiCopy.chuaRo,
        };
        return Text(
          'Lệnh APDU tới I-card: ${values?['apduCount'] ?? 0} · Observe: $observe',
          textAlign: TextAlign.center,
        );
      },
    );
  }
}

Future<void> shareCardLink(BuildContext context, String url) async {
  if (!isPocShareUrl(url)) return;
  try {
    await SharePlus.instance.share(
      ShareParams(text: url, title: UiCopy.chiaSeDanhThiep),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(UiCopy.khongMoDuocBangChiaSeHayThu)),
      );
    }
  }
}
