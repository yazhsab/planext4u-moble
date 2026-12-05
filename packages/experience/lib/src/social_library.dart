import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'social.dart';
import 'social_visual.dart';

final class SocialCollection {
  const SocialCollection({required this.id, required this.name});
  factory SocialCollection.fromJson(Object? value) {
    final json = _object(value);
    final name = _text(json, 'name');
    if (name.runes.length < 2 || name.runes.length > 80) {
      throw const FormatException('Invalid collection name.');
    }
    return SocialCollection(id: _identifier(json, 'id'), name: name);
  }
  final String id, name;
}

final class SocialFollowRequest {
  const SocialFollowRequest({
    required this.id,
    required this.followerId,
    required this.handle,
    required this.displayName,
    required this.verified,
  });
  factory SocialFollowRequest.fromJson(Object? value) {
    final json = _object(value);
    if (json['verified'] is! bool) {
      throw const FormatException('Invalid follow request.');
    }
    return SocialFollowRequest(
      id: _identifier(json, 'id'),
      followerId: _identifier(json, 'follower_id'),
      handle: _text(json, 'handle'),
      displayName: _text(json, 'display_name'),
      verified: json['verified']! as bool,
    );
  }
  final String id, followerId, handle, displayName;
  final bool verified;
}

final class SocialLibraryPage<T> {
  const SocialLibraryPage({
    required this.items,
    this.nextCursor = '',
    this.collection,
  });
  final List<T> items;
  final String nextCursor;
  final SocialCollection? collection;
}

abstract interface class SocialLibraryProvider {
  SocialLibraryRemote get socialLibrary;
}

abstract interface class SocialLibraryRemote {
  Future<SocialLibraryPage<SocialCollection>> collections({String cursor = ''});
  Future<SocialLibraryPage<SocialPost>> collection(
    String id, {
    String cursor = '',
  });
  Future<SocialLibraryPage<SocialFollowRequest>> followRequests({
    String cursor = '',
  });
  Future<void> acceptFollow(SocialFollowRequest request, String key);
  Future<SocialCollection> createCollection(String name, String key);
  Future<void> setCollectionPost(
    String collectionId,
    String postId,
    bool active,
    String key,
  );
}

final class SocialLibraryApi
    implements SocialLibraryRemote, SocialVisualProvider {
  const SocialLibraryApi(this.client);
  final ApiClient client;
  @override
  SocialVisualRemote get visualMedia => SocialVisualApi(client);
  Future<SocialLibraryPage<T>> _page<T>(
    String operation,
    String path,
    String cursor,
    T Function(Object?) decode, {
    String? collectionId,
  }) async => (await client.send(
    ApiRequest.get(
      operation: operation,
      path: path,
      query: {
        'limit': ['20'],
        if (cursor.isNotEmpty) 'cursor': [cursor],
      },
    ),
    (value) {
      final json = _object(value);
      final raw = json['items'];
      if (raw is! List || raw.length > 50) {
        throw const FormatException('Invalid community page.');
      }
      final collection = collectionId == null
          ? null
          : SocialCollection.fromJson(json['collection']);
      if (collectionId != null && collection!.id != collectionId) {
        throw const FormatException('Mismatched collection.');
      }
      final next = json['next_cursor'];
      if (next != null && (next is! String || next.length > 1024)) {
        throw const FormatException('Invalid community cursor.');
      }
      return SocialLibraryPage<T>(
        items: List.unmodifiable(raw.map(decode)),
        nextCursor: next as String? ?? '',
        collection: collection,
      );
    },
  )).value;
  @override
  Future<SocialLibraryPage<SocialCollection>> collections({
    String cursor = '',
  }) => _page(
    'social.collections',
    '/v1/social/collections',
    cursor,
    SocialCollection.fromJson,
  );
  @override
  Future<SocialLibraryPage<SocialPost>> collection(
    String id, {
    String cursor = '',
  }) => _page(
    'social.collection_content',
    '/v1/social/collections/${Uri.encodeComponent(id)}',
    cursor,
    SocialPost.fromJson,
    collectionId: id,
  );
  @override
  Future<SocialLibraryPage<SocialFollowRequest>> followRequests({
    String cursor = '',
  }) => _page(
    'social.follow_requests',
    '/v1/social/follow-requests',
    cursor,
    SocialFollowRequest.fromJson,
  );
  @override
  Future<void> acceptFollow(SocialFollowRequest request, String key) async {
    await client.send(
      ApiRequest.command(
        operation: 'social.accept_follow_request',
        method: 'POST',
        path:
            '/v1/social/follow-requests/${Uri.encodeComponent(request.followerId)}/accept',
        idempotencyKey: key,
        headers: {'If-Match': '"${request.id}"'},
        body: null,
      ),
      (value) {
        final json = _object(value);
        if (_text(json, 'id') != request.id ||
            _text(json, 'follower_id') != request.followerId ||
            _text(json, 'status') != 'ACCEPTED') {
          throw const FormatException('Mismatched follow acceptance.');
        }
      },
    );
  }

  @override
  Future<SocialCollection> createCollection(String name, String key) async =>
      (await client.send(
        ApiRequest.command(
          operation: 'social.create_collection',
          method: 'POST',
          path: '/v1/social/collections',
          idempotencyKey: key,
          body: {'name': name.trim()},
        ),
        SocialCollection.fromJson,
      )).value;
  @override
  Future<void> setCollectionPost(
    String collectionId,
    String postId,
    bool active,
    String key,
  ) async {
    await client.send(
      ApiRequest.command(
        operation: 'social.collection_post',
        method: 'PUT',
        path:
            '/v1/social/collections/${Uri.encodeComponent(collectionId)}/posts',
        idempotencyKey: key,
        body: {'post_id': postId, 'active': active},
      ),
      (value) {
        if (SocialCollection.fromJson(value).id != collectionId) {
          throw const FormatException('Mismatched collection update.');
        }
      },
    );
  }
}

enum SocialLibraryKind { collections, collection, requests }

final class SocialLibraryController extends ChangeNotifier {
  SocialLibraryController({
    required this.remote,
    required this.kind,
    this.collectionId,
  });
  final SocialLibraryRemote remote;
  final SocialLibraryKind kind;
  final String? collectionId;
  final Map<String, String> _keys = {};
  List<SocialCollection> collections = const [];
  List<SocialFollowRequest> requests = const [];
  List<SocialPost> posts = const [];
  SocialCollection? collection;
  String nextCursor = '';
  String? message;
  bool loading = false,
      submitting = false,
      _disposed = false,
      _suspended = false;
  int _generation = 0;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void clear() {
    _generation++;
    collections = const [];
    requests = const [];
    posts = const [];
    collection = null;
    nextCursor = '';
    loading = false;
    message = null;
    _changed();
  }

  void suspend() {
    _suspended = true;
    clear();
  }

  Future<void> resume() {
    _suspended = false;
    return load();
  }

  Future<void> load({bool refresh = true}) async {
    if (_disposed ||
        _suspended ||
        !refresh && (loading || nextCursor.isEmpty)) {
      return;
    }
    final generation = ++_generation;
    final cursor = refresh ? '' : nextCursor;
    if (refresh) {
      collections = const [];
      requests = const [];
      posts = const [];
      collection = null;
    }
    loading = true;
    message = null;
    _changed();
    try {
      switch (kind) {
        case SocialLibraryKind.collections:
          final page = await remote.collections(cursor: cursor);
          if (_disposed || generation != _generation) return;
          collections = _unique([
            ...collections,
            ...page.items,
          ], (item) => item.id);
          nextCursor = page.nextCursor;
        case SocialLibraryKind.requests:
          final page = await remote.followRequests(cursor: cursor);
          if (_disposed || generation != _generation) return;
          requests = _unique([...requests, ...page.items], (item) => item.id);
          nextCursor = page.nextCursor;
        case SocialLibraryKind.collection:
          final page = await remote.collection(collectionId!, cursor: cursor);
          if (_disposed || generation != _generation) return;
          if (page.collection?.id != collectionId) {
            throw const FormatException('Mismatched collection.');
          }
          collection = page.collection;
          posts = _unique([...posts, ...page.items], (item) => item.id);
          nextCursor = page.nextCursor;
      }
    } catch (_) {
      if (_disposed || generation != _generation) return;
      collections = const [];
      requests = const [];
      posts = const [];
      collection = null;
      nextCursor = '';
      message = 'This community content could not be refreshed. Try again.';
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        _changed();
      }
    }
  }

  Future<bool> _command(
    String fingerprint,
    Future<void> Function(String) action, {
    bool refresh = true,
  }) async {
    if (_disposed || submitting) return false;
    submitting = true;
    message = null;
    _changed();
    try {
      await action(_keys.putIfAbsent(fingerprint, IdempotencyKey.generate));
      _keys.remove(fingerprint);
      if (_disposed) return false;
      if (refresh) await load();
      return true;
    } catch (_) {
      if (!_disposed) {
        // Clear stale private content even when acceptance/update lost its ACK.
        clear();
        message = 'The update could not be confirmed. Retry the same action.';
      }
      return false;
    } finally {
      submitting = false;
      _changed();
    }
  }

  Future<bool> accept(SocialFollowRequest request) => _command(
    'accept:${request.id}',
    (key) => remote.acceptFollow(request, key),
  );
  Future<bool> create(String name) =>
      _command('create:${name.trim()}', (key) async {
        await remote.createCollection(name.trim(), key);
      });
  Future<bool> setPost(String id, String postId, bool active) => _command(
    'post:$id:$postId:$active',
    (key) => remote.setCollectionPost(id, postId, active, key),
    refresh: kind == SocialLibraryKind.collection,
  );
  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _keys.clear();
    super.dispose();
  }
}

List<T> _unique<T>(List<T> items, String Function(T) id) {
  final values = <String, T>{};
  for (final item in items) {
    values[id(item)] = item;
  }
  return List.unmodifiable(values.values);
}

Map<String, Object?> _object(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('Invalid community response.');
}

String _text(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty && value.length <= 1024) return value;
  throw const FormatException('Invalid community field.');
}

String _identifier(Map<String, Object?> json, String key) {
  final value = _text(json, key);
  if (!RegExp(r'^[A-Za-z0-9._:-]{1,128}$').hasMatch(value)) {
    throw const FormatException('Invalid community identifier.');
  }
  return value;
}
