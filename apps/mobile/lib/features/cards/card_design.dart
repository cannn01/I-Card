import 'package:icard/design/ui_copy.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';

import '../poc/poc_share_tools.dart';

enum CardLayout {
  atelier('Atelier', UiCopy.chuLonXanhCham),
  editorial('Editorial', UiCopy.haiCotGiayKem),
  horizon('Horizon', UiCopy.anhToanThe),
  signal('Signal', UiCopy.cheoGocCamDat),
  portrait('Portrait', UiCopy.theDocAnhChanDung),
  signature('Signature', UiCopy.denAnhDong);

  const CardLayout(this.label, this.description);
  final String label;
  final String description;
}

const extraFields = {
  'tagline': (UiCopy.cauGioiThieu, 100),
  'email': (UiCopy.emailLienHe, 160),
  'industry': (UiCopy.linhVuc, 100),
  'specialty': (UiCopy.chuyenMon, 180),
  'whatsapp': (UiCopy.whatsapp, 32),
  'location': (UiCopy.thanhPhoKhuVuc, 100),
  'address': (UiCopy.diaChiLamViec, 180),
  'bio': (UiCopy.gioiThieu, 440),
};

const maxProfileLinks = 8;
const maxProfileLinkLength = 200;

List<Uri> profileLinks(Map? design, {String? legacyWebsite}) {
  final items = design?['links'];
  final values = items is List ? items : [design?['social'], legacyWebsite];
  return {
    for (final value in values)
      if (value is String &&
          value.trim().length <= maxProfileLinkLength &&
          isPocShareUrl(value.trim()))
        Uri.parse(value.trim()),
  }.take(maxProfileLinks).toList();
}

String profileLinkLabel(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www\.|m\.)'), '');
  return switch (host) {
    'linkedin.com' => 'LinkedIn',
    'facebook.com' || 'fb.com' => 'Facebook',
    'instagram.com' => 'Instagram',
    'tiktok.com' => 'TikTok',
    'youtube.com' || 'youtu.be' => 'YouTube',
    'github.com' => 'GitHub',
    'x.com' || 'twitter.com' => 'X',
    _ => host,
  };
}

class CardDesign {
  CardDesign.fromJson(Object? value, {CardLayout fallback = CardLayout.atelier})
    : layout = fallback {
    if (value is! Map) return;
    layout = CardLayout.values.firstWhere(
      (candidate) => candidate.name == value['layout'],
      orElse: () => fallback,
    );
    extras.addAll({
      for (final field in extraFields.keys)
        if (value[field] case final String text) field: text,
    });
    links.addAll(profileLinks(value));
    portrait = _readJpeg(value['portrait']);
    cover = _readJpeg(value['cover']);
    profileCover = _readJpeg(value['profile_cover']);
    profileBackground = switch (value['profile_background']) {
      'forest' => 'forest',
      'sunset' => 'sunset',
      _ => 'indigo',
    };
    if (value['profile_focal'] case final num focal) {
      profileFocal = focal.toDouble().clamp(-1.0, 1.0).toDouble();
    }
    showQr = value['show_qr'] != false;
    publicDesign = value['public_design'] == true;
    publicDetails = value['public_details'] == true;
  }

  CardLayout layout;
  final extras = <String, String>{};
  final links = <Uri>[];
  Uint8List? portrait;
  Uint8List? cover;
  Uint8List? profileCover;
  String profileBackground = 'indigo';
  double profileFocal = 0;
  bool showQr = true;
  bool publicDesign = false;
  bool publicDetails = false;

  Map<String, Object> toJson() => {
    'layout': layout.name,
    for (final entry in extras.entries)
      if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
    'links': links.map((uri) => uri.toString()).toList(),
    if (links.isNotEmpty) 'social': links.first.toString(),
    if (portrait != null) 'portrait': base64Encode(portrait!),
    if (cover != null) 'cover': base64Encode(cover!),
    if (profileCover != null) 'profile_cover': base64Encode(profileCover!),
    'profile_background': profileBackground,
    'profile_focal': profileFocal,
    'show_qr': showQr,
    'public_design': publicDesign,
    'public_details': publicDetails,
  };

  static Uint8List? _readJpeg(Object? value) {
    if (value is! String ||
        value.length > 260000 ||
        !value.startsWith('/9j/')) {
      return null;
    }
    try {
      return base64Decode(value);
    } on FormatException {
      return null;
    }
  }
}

Future<Uint8List?> chooseCardImage({
  required bool portrait,
  bool camera = false,
}) async {
  final selection = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1800,
    maxHeight: 1800,
    imageQuality: 88,
    requestFullMetadata: false,
  );
  if (selection == null) return null;
  if (await selection.length() > 20 * 1024 * 1024) {
    throw const FormatException(UiCopy.anhVuotQua20Mb);
  }
  return compute(_prepareImage, (await selection.readAsBytes(), portrait));
}

Uint8List _prepareImage((Uint8List, bool) input) {
  final (bytes, portrait) = input;
  final decoder = image.findDecoderForData(bytes);
  final metadata = decoder?.startDecode(bytes);
  if (metadata == null || metadata.width * metadata.height > 24000000) {
    throw const FormatException(UiCopy.anhVuotQuaKichThuocDuocHoTro);
  }
  final decoded = decoder?.decodeFrame(0);
  if (decoded == null) {
    throw const FormatException(UiCopy.dinhDangAnhChuaDuocHoTro);
  }
  final oriented = image.bakeOrientation(decoded);
  final bound = portrait ? 480 : 1200;
  final largest = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  var resized = largest <= bound
      ? oriented
      : image.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? bound : null,
          height: oriented.height > oriented.width ? bound : null,
          interpolation: image.Interpolation.average,
        );
  // Strip source metadata by copying only the rendered pixels.
  resized = image.compositeImage(
    image.Image(width: resized.width, height: resized.height, numChannels: 3)
      ..clear(image.ColorRgb8(250, 247, 240)),
    resized,
  );
  final cap = portrait ? 80000 : 190000;
  for (final quality in [87, 76, 63, 49]) {
    final jpeg = image.encodeJpg(resized, quality: quality);
    if (jpeg.length <= cap) return jpeg;
  }
  final smaller = image.copyResize(
    resized,
    width: 380,
    interpolation: image.Interpolation.average,
  );
  final jpeg = image.encodeJpg(smaller, quality: 66);
  if (jpeg.length > cap) {
    throw const FormatException(UiCopy.khongTheThuNhoAnhNay);
  }
  return jpeg;
}

Future<Uint8List> cropCardImage(
  Uint8List bytes,
  double aspect,
  double x,
  double y,
  double zoom,
) => compute(_crop, (bytes, aspect, x, y, zoom));

Uint8List _crop((Uint8List, double, double, double, double) args) {
  final (bytes, aspect, x, y, zoom) = args;
  final source = image.decodeJpg(bytes);
  if (source == null) throw const FormatException('JPEG');
  final maxWidth = source.width.toDouble().clamp(1, source.height * aspect);
  final width = (maxWidth / zoom).round().clamp(1, source.width).toInt();
  final height = (maxWidth / aspect / zoom)
      .round()
      .clamp(1, source.height)
      .toInt();
  final left = ((source.width - width) * (x + 1) / 2).round();
  final top = ((source.height - height) * (y + 1) / 2).round();
  final cropped = image.copyCrop(
    source,
    x: left,
    y: top,
    width: width,
    height: height,
  );
  return _prepareImage((image.encodeJpg(cropped, quality: 87), aspect == 1));
}
