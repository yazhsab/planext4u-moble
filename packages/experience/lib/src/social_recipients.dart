import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'phase5.dart' show SocialConversation;

final class SocialRecipientEntry {
  const SocialRecipientEntry({
    required this.profileId,
    required this.handle,
    required this.displayName,
    required this.verified,
    required this.relationship,
    required this.action,
    this.conversationId = '',
  });
  factory SocialRecipientEntry.fromJson(Object? value) {
    final j = _object(value);
    final action = _text(j, 'messaging_action');
    final relationship = _text(j, 'relationship');
    final handle = _text(j, 'handle');
    final name = _text(j, 'display_name');
    final conversation = j['conversation_id'] == null
        ? ''
        : _id(j, 'conversation_id');
    if (!const {
          'MESSAGE',
          'REQUEST_MESSAGE',
          'ACCEPT_REQUEST',
          'REQUEST_PENDING',
        }.contains(action) ||
        !const {
          'NONE',
          'ACCEPTED',
          'PENDING',
          'MUTED',
        }.contains(relationship) ||
        !RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(handle) ||
        name.runes.length > 100 ||
        j['verified'] is! bool ||
        (const {'ACCEPT_REQUEST', 'REQUEST_PENDING'}.contains(action) &&
            conversation.isEmpty)) {
      throw const FormatException('Invalid recipient entry.');
    }
    return SocialRecipientEntry(
      profileId: _id(j, 'profile_id'),
      handle: handle,
      displayName: name,
      verified: j['verified']! as bool,
      relationship: relationship,
      action: action,
      conversationId: conversation,
    );
  }
  final String profileId,
      handle,
      displayName,
      relationship,
      action,
      conversationId;
  final bool verified;
  String get actionLabel => switch (action) {
    'MESSAGE' => 'Message',
    'ACCEPT_REQUEST' => 'Review request',
    'REQUEST_PENDING' => 'View request',
    _ => 'Request to message',
  };
}

final class SocialRecipientPage {
  const SocialRecipientPage({required this.items, this.nextCursor = ''});
  factory SocialRecipientPage.fromJson(Object? value) {
    final j = _object(value), rows = _object(value)['items'];
    if (rows is! List || rows.length > 30) {
      throw const FormatException('Invalid recipient page.');
    }
    final items = rows
        .map(SocialRecipientEntry.fromJson)
        .toList(growable: false);
    final cursor = j['next_cursor'] == null ? '' : _text(j, 'next_cursor');
    if (items.map((e) => e.profileId).toSet().length != items.length ||
        cursor.length > 768 ||
        (cursor.isNotEmpty && !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(cursor))) {
      throw const FormatException('Invalid recipient page.');
    }
    return SocialRecipientPage(
      items: List.unmodifiable(items),
      nextCursor: cursor,
    );
  }
  final List<SocialRecipientEntry> items;
  final String nextCursor;
}

abstract interface class SocialRecipientProvider {
  SocialRecipientRemote get socialRecipients;
}

abstract interface class SocialRecipientRemote {
  Future<SocialRecipientPage> search(
    String query, {
    String cursor = '',
    int limit = 20,
  });
  Future<SocialRecipientEntry> entry(String profileId);
  Future<SocialConversation> open(SocialRecipientEntry entry, String key);
}

final class SocialRecipientApi implements SocialRecipientRemote {
  const SocialRecipientApi(this.client, {this.isScopeActive = _activeScope});
  final ApiClient client;
  final bool Function() isScopeActive;
  void _checkScope() {
    if (!isScopeActive()) {
      throw const ApiAuthenticationFailure(
        code: 'RECIPIENT_SESSION_CHANGED',
        message: 'Sign in again to continue messaging.',
        correlationId: 'recipient-session',
      );
    }
  }

  @override
  Future<SocialRecipientPage> search(
    String query, {
    String cursor = '',
    int limit = 20,
  }) async {
    _checkScope();
    if (!_validQuery(query) || limit < 1 || limit > 30 || cursor.length > 768) {
      throw const FormatException('Enter a name or handle.');
    }
    final result = (await client.send(
      ApiRequest.get(
        operation: 'social.search_message_recipients',
        path: '/v1/social/message-recipients',
        query: {
          'q': [query.trim()],
          'limit': ['$limit'],
          if (cursor.isNotEmpty) 'cursor': [cursor],
        },
      ),
      SocialRecipientPage.fromJson,
    )).value;
    _checkScope();
    return result;
  }

  @override
  Future<SocialRecipientEntry> entry(String profileId) async {
    _checkScope();
    if (!_validId(profileId)) throw const FormatException('Invalid recipient.');
    final result = (await client.send(
      ApiRequest.get(
        operation: 'social.messaging_entry',
        path:
            '/v1/social/profiles/${Uri.encodeComponent(profileId)}/messaging-entry',
      ),
      SocialRecipientEntry.fromJson,
    )).value;
    _checkScope();
    if (result.profileId != profileId) {
      throw const FormatException('Recipient context changed.');
    }
    return result;
  }

  @override
  Future<SocialConversation> open(
    SocialRecipientEntry selected,
    String key,
  ) async {
    // Search is advisory. Refresh current eligibility before the independently
    // guarded server command; never accept a request or send text here.
    final current = await entry(selected.profileId);
    _checkScope();
    final result = (await client.send(
      ApiRequest.command(
        operation: 'social.open_conversation',
        method: 'POST',
        path: '/v1/social/conversations',
        idempotencyKey: key,
        body: {'profile_id': current.profileId},
      ),
      SocialConversation.fromJson,
    )).value;
    _checkScope();
    if (result.participantIds.length != 2 ||
        result.participantIds.toSet().length != 2 ||
        !result.participantIds.contains(current.profileId) ||
        !const {'REQUESTED', 'ACCEPTED'}.contains(result.status) ||
        (current.conversationId.isNotEmpty &&
            current.conversationId != result.id)) {
      throw const FormatException('Conversation context changed.');
    }
    return result;
  }
}

bool _activeScope() => true;
SocialRecipientRemote scopedSocialRecipients(
  SocialRecipientRemote remote,
  bool Function() active,
) => remote is SocialRecipientApi
    ? SocialRecipientApi(
        remote.client,
        isScopeActive: () => active() && remote.isScopeActive(),
      )
    : _ScopedRecipientRemote(remote, active);

final class _ScopedRecipientRemote implements SocialRecipientRemote {
  const _ScopedRecipientRemote(this.remote, this.active);
  final SocialRecipientRemote remote;
  final bool Function() active;
  void _check() {
    if (!active()) {
      throw const ApiAuthenticationFailure(
        code: 'RECIPIENT_SESSION_CHANGED',
        message: 'Sign in again to continue messaging.',
        correlationId: 'recipient-session',
      );
    }
  }

  @override
  Future<SocialRecipientPage> search(
    String query, {
    String cursor = '',
    int limit = 20,
  }) async {
    _check();
    final value = await remote.search(query, cursor: cursor, limit: limit);
    _check();
    return value;
  }

  @override
  Future<SocialRecipientEntry> entry(String id) async {
    _check();
    final value = await remote.entry(id);
    _check();
    return value;
  }

  @override
  Future<SocialConversation> open(
    SocialRecipientEntry entry,
    String key,
  ) async {
    _check();
    final value = await remote.open(entry, key);
    _check();
    return value;
  }
}

final class SocialRecipientController extends ChangeNotifier {
  SocialRecipientController(this.remote);
  final SocialRecipientRemote remote;
  String query = '', nextCursor = '';
  List<SocialRecipientEntry> items = const [];
  String? message;
  bool loading = false, searched = false, _disposed = false, _active = true;
  int _generation = 0;
  final Set<String> _cursors = {};
  bool get canSearch => _validQuery(query);
  void changeQuery(String value) {
    if (_disposed) return;
    _generation++;
    query = value;
    items = const [];
    nextCursor = '';
    message = null;
    loading = false;
    searched = false;
    _cursors.clear();
    notifyListeners();
  }

  Future<void> search({bool more = false}) async {
    if (_disposed ||
        !_active ||
        loading ||
        !canSearch ||
        (more && nextCursor.isEmpty)) {
      return;
    }
    final generation = ++_generation,
        requested = query,
        cursor = more ? nextCursor : '';
    loading = true;
    message = null;
    if (!more) {
      items = const [];
      nextCursor = '';
      _cursors.clear();
    }
    notifyListeners();
    try {
      final page = await remote.search(requested, cursor: cursor);
      if (_disposed ||
          !_active ||
          generation != _generation ||
          query != requested) {
        return;
      }
      if (page.items.length > 20 ||
          (page.nextCursor.isNotEmpty &&
              (_cursors.contains(page.nextCursor) ||
                  page.nextCursor == cursor))) {
        throw const FormatException('Recipient page did not advance.');
      }
      final merged = more
          ? [
              ...items,
              ...page.items.where(
                (e) => !items.any((old) => old.profileId == e.profileId),
              ),
            ]
          : page.items;
      items = List.unmodifiable(merged.take(200));
      nextCursor = merged.length >= 200 ? '' : page.nextCursor;
      if (cursor.isNotEmpty) _cursors.add(cursor);
      searched = true;
      loading = false;
      notifyListeners();
    } catch (error) {
      if (_disposed || !_active || generation != _generation) return;
      // Do not keep stale eligibility visible after permission/provider errors.
      items = const [];
      nextCursor = '';
      loading = false;
      searched = true;
      message = error is ApiFailure
          ? error.message
          : 'People could not be loaded. Please retry.';
      notifyListeners();
    }
  }

  void suspend() {
    if (_disposed) return;
    _active = false;
    _generation++;
    items = const [];
    nextCursor = '';
    loading = false;
    message = null;
    notifyListeners();
  }

  Future<void> resume() async {
    if (_disposed) return;
    _active = true;
    await search();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    items = const [];
    query = '';
    nextCursor = '';
    super.dispose();
  }
}

bool _validQuery(String raw) {
  final q = raw.trim();
  if (q.length > 512 ||
      q.runes.any((c) => c < 32 || c == 127) ||
      q.contains(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2060-\u206F]'))) {
    return false;
  }
  if (q.startsWith('@')) return RegExp(r'^@[a-zA-Z0-9_]{3,30}$').hasMatch(q);
  return q.runes.length >= 3 &&
      q.runes.length <= 64 &&
      !q.contains('@') &&
      !RegExp(r'^[+0-9 ()-]{7,24}$').hasMatch(q) &&
      RegExp(r'[A-Za-z0-9\u0080-\uFFFF].*[A-Za-z0-9\u0080-\uFFFF]').hasMatch(q);
}

bool _validId(String s) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{0,159}$').hasMatch(s);
Map<String, Object?> _object(Object? v) {
  if (v is! Map<String, Object?>) {
    throw const FormatException('Invalid recipient response.');
  }
  return v;
}

String _text(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is! String ||
      v.trim().isEmpty ||
      v.runes.any((c) => c < 32 || c == 127)) {
    throw const FormatException('Invalid recipient field.');
  }
  return v;
}

String _id(Map<String, Object?> j, String k) {
  final v = _text(j, k);
  if (!_validId(v)) throw const FormatException('Invalid recipient identity.');
  return v;
}
