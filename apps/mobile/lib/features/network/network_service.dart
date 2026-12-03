import 'dart:async';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../poc/poc_share_tools.dart';

const profileOrigin = String.fromEnvironment('ICARD_PROFILE_ORIGIN');
final _uuid = RegExp(
  r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

class ReceivedLink {
  const ReceivedLink(
    this.url,
    this.cardId,
    this.tapToken, {
    this.connect = false,
  });

  final String url;
  final String? cardId;
  final String? tapToken;
  final bool connect;

  static ReceivedLink? parse(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    final origin = isPocShareUrl(profileOrigin)
        ? Uri.parse(profileOrigin)
        : null;
    final segments = uri.pathSegments;
    if (uri.scheme == 'icard') {
      final action = uri.queryParameters['action'];
      if (origin == null ||
          uri.authority != 'card' ||
          segments.length != 1 ||
          !_uuid.hasMatch(segments.single) ||
          (action != 'save' && action != 'quick' && action != 'connect')) {
        return null;
      }
      final id = segments.single.toLowerCase();
      return ReceivedLink(
        '${origin.origin}/c/$id',
        id,
        null,
        connect: action == 'quick' || action == 'connect',
      );
    }
    if (!isPocShareUrl(value)) return null;
    if (origin == null ||
        uri.origin != origin.origin ||
        segments.length != 2 ||
        segments.first != 'c' ||
        !_uuid.hasMatch(segments.last)) {
      return ReceivedLink(value, null, null);
    }
    final id = segments.last.toLowerCase();
    final token = uri.queryParameters['tap'];
    return ReceivedLink(
      '${origin.origin}/c/$id',
      id,
      token != null && _uuid.hasMatch(token) ? token : null,
    );
  }
}

class NetworkPreferences {
  const NetworkPreferences({
    this.allowInvites = true,
    this.acceptNfc = false,
    this.saveLocation = false,
    this.shareNfcMeetings = false,
  });
  factory NetworkPreferences.fromRow(Map<String, dynamic>? row) =>
      NetworkPreferences(
        allowInvites: row?['allow_invites'] != false,
        acceptNfc: row?['accept_nfc'] == true,
        saveLocation: row?['save_location'] == true,
        shareNfcMeetings: row?['share_nfc_meetings'] == true,
      );

  final bool allowInvites;
  final bool acceptNfc;
  final bool saveLocation;
  final bool shareNfcMeetings;

  NetworkPreferences copyWith({
    bool? allowInvites,
    bool? acceptNfc,
    bool? saveLocation,
    bool? shareNfcMeetings,
  }) => NetworkPreferences(
    allowInvites: allowInvites ?? this.allowInvites,
    acceptNfc: acceptNfc ?? this.acceptNfc,
    saveLocation: saveLocation ?? this.saveLocation,
    shareNfcMeetings: shareNfcMeetings ?? this.shareNfcMeetings,
  );
}

typedef MeetLocation = ({double latitude, double longitude, String place});

class NetworkService {
  const NetworkService(this.client);

  final SupabaseClient client;

  Future<NetworkPreferences> preferences() async => NetworkPreferences.fromRow(
    await client.from('icard_network_preferences').select().maybeSingle(),
  );

  Future<void> savePreferences(NetworkPreferences value) async {
    final current = await client
        .from('icard_network_preferences')
        .select('owner_id')
        .maybeSingle();
    final data = {
      'allow_invites': value.allowInvites,
      'accept_nfc': value.acceptNfc,
      'save_location': value.saveLocation,
      'share_nfc_meetings': value.shareNfcMeetings,
    };
    if (current == null) {
      try {
        await client.from('icard_network_preferences').insert(data);
        return;
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow;
      }
    }
    await client
        .from('icard_network_preferences')
        .update(data)
        .eq('owner_id', client.auth.currentUser!.id);
  }

  Future<String> nfcUrl(String url) async {
    final link = ReceivedLink.parse(url);
    if (link?.cardId == null) return url;
    try {
      final token = await _issueTap(link!).timeout(const Duration(seconds: 2));
      if (token is String && _uuid.hasMatch(token)) {
        final tagged = '${link.url}?tap=$token';
        if (isPocShareUrl(tagged)) return tagged;
      }
    } catch (_) {
      // NFC shares the normal public URL when the network is unavailable.
    }
    return url;
  }

  Future<Object?> _issueTap(ReceivedLink link) async {
    try {
      return await client.rpc(
        'icard_issue_meeting_tap',
        params: {'p_card': link.cardId, 'p_url': link.url},
      );
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      return await client.rpc(
        'icard_issue_tap',
        params: {'p_card': link.cardId},
      );
    }
  }

  Future<String> record(ReceivedLink link, String method) async {
    Map<String, dynamic>? receipt;
    final isNfcTap = method == 'nfc' && link.tapToken != null;
    if (isNfcTap) {
      try {
        receipt = await client.rpc(
          'icard_receive_nfc',
          params: {
            'p_url': link.url,
            'p_card': link.cardId,
            'p_tap': link.tapToken,
          },
        ) as Map<String, dynamic>;
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202') rethrow;
      }
    }
    final data =
        receipt ??
        await client.rpc(
          'icard_receive_card',
          params: {
            'p_url': link.url,
            'p_method': method,
            'p_card': link.cardId,
          },
        ) as Map<String, dynamic>;
    if (method != 'link') {
      unawaited(
        _saveLocationIfAllowed(data['encounter_id'] as String, isNfcTap),
      );
    }
    return data['received_id'] as String;
  }

  Future<void> _saveLocationIfAllowed(String encounter, bool nfcTap) async {
    try {
      final prefs = await preferences();
      if (!prefs.saveLocation && !(nfcTap && prefs.shareNfcMeetings)) return;
      final value = await readLocation().timeout(const Duration(seconds: 15));
      if (value != null) {
        await client.rpc(
          'icard_place_encounter',
          params: {
            'p_encounter': encounter,
            'p_lat': value.latitude,
            'p_lng': value.longitude,
            'p_place': value.place,
          },
        );
      }
    } catch (_) {
      // Location errors leave the received card available.
    }
  }

  Future<String> invite(ReceivedLink link, String method) async =>
      await client.rpc(
        'icard_invite',
        params: {
          'p_card': link.cardId,
          'p_tap': method == 'nfc' ? link.tapToken : null,
        },
      ) as String;

  Future<List<Map<String, dynamic>>> received() => client
      .from('icard_received_cards')
      .select()
      .order('met_at', ascending: false);

  Stream<List<Map<String, dynamic>>> watchReceived() {
    final owner = client.auth.currentUser?.id;
    if (owner == null) return const Stream.empty();
    return client
        .from('icard_received_cards')
        .stream(primaryKey: ['id'])
        .eq('owner_id', owner)
        .order('met_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> connections() async =>
      (await client.rpc('icard_network') as List).cast<Map<String, dynamic>>();

  Future<bool> action(String id, String action) async =>
      await client.rpc(
        'icard_network_action',
        params: {'p_connection': id, 'p_action': action},
      ) ==
      true;

  Future<void> editCard(String id, String category, String note) async {
    await client
        .from('icard_received_cards')
        .update({'category': category, 'note': note})
        .eq('id', id);
  }

  Future<void> deleteReceivedCard(String id) async {
    final owner = client.auth.currentUser?.id;
    if (owner == null) throw StateError('No signed-in user');
    await client
        .from('icard_received_cards')
        .delete()
        .eq('id', id)
        .eq('owner_id', owner);
  }

  Future<void> saveLocation(String id, MeetLocation value) async {
    await client
        .from('icard_received_cards')
        .update({
          'latitude': value.latitude,
          'longitude': value.longitude,
          'place': value.place,
          'located_at': DateTime.now().toUtc().toIso8601String(),
          'hidden_from_map': false,
        })
        .eq('id', id);
  }

  Future<void> hideFromMap(String id) async {
    await client.rpc('icard_hide_map_contact', params: {'p_received': id});
  }

  Future<Map<String, dynamic>?> publicCard(String cardId) async {
    for (final rpc in ['icard_public_card_v2', 'icard_public_card']) {
      try {
        return await client
            .rpc(rpc, params: {'p_card_id': cardId})
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202') rethrow;
      }
    }
    return null;
  }
}

Future<MeetLocation?> readLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) return null;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    return null;
  }
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.medium,
      timeLimit: Duration(seconds: 9),
    ),
  );
  return locate(position.latitude, position.longitude);
}

Future<MeetLocation> locate(double lat, double lng) async {
  var place = '';
  try {
    final values = await Geocoding()
        .placemarkFromCoordinates(lat, lng)
        .timeout(const Duration(seconds: 4));
    if (values.firstOrNull case final entry?) {
      place = {
        entry.street,
        entry.subLocality,
        entry.locality,
        entry.administrativeArea,
      }.whereType<String>().where((item) => item.isNotEmpty).join(', ');
      if (place.length > 200) place = place.substring(0, 200);
    }
  } catch (_) {
    // Coordinates remain usable even when the geocoder has no result.
  }
  return (latitude: lat, longitude: lng, place: place);
}
