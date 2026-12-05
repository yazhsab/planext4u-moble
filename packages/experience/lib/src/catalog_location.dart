import 'dart:async';

import 'package:flutter/foundation.dart';

import 'saved_discovery_location.dart';

abstract interface class CatalogLocationRemote {
  Future<SavedDiscoveryLocationPage> locations({String cursor = ''});
}

final class CatalogBrowseScope {
  const CatalogBrowseScope({
    this.revision = 0,
    this.requiresLocation = false,
    this.location,
    this.blocked = false,
  });

  final int revision;
  final bool requiresLocation;
  final SavedDiscoveryLocation? location;
  final bool blocked;
}

final class CatalogLocationController extends ChangeNotifier {
  CatalogLocationController({required CatalogLocationRemote remote})
    : _remote = remote;
  final CatalogLocationRemote _remote;
  CatalogBrowseScope _scope = const CatalogBrowseScope();
  CatalogBrowseScope get scope => _scope;
  List<SavedDiscoveryLocation> _items = const [];
  List<SavedDiscoveryLocation> get items => _items;
  bool _loaded = false;
  bool _failed = false;
  bool get failed => _failed;
  bool _disposed = false;
  bool get isDisposed => _disposed;
  Future<bool>? _pending;
  bool get busy => _pending != null;
  String _next = '';
  bool get hasMore => _next.isNotEmpty;
  final _cursors = <String>{};

  Future<bool> ensureLoaded() =>
      _loaded && !_failed ? Future.value(true) : load();

  Future<bool> load({bool more = false}) {
    if (_disposed) return Future.value(false);
    final pending = _pending;
    if (pending != null) return pending;
    if (more && _next.isEmpty) return Future.value(true);
    _failed = false;
    _pending = Future<bool>.microtask(() async {
      try {
        final cursor = more ? _next : '';
        final page = await _remote.locations(cursor: cursor);
        if (_disposed) return false;
        if (_scope.requiresLocation && !page.requiresLocation) {
          throw const FormatException(
            'Catalog location checks are unavailable.',
          );
        }
        final items = [
          ...(more ? _items : <SavedDiscoveryLocation>[]),
          ...page.items,
        ];
        final cursors = more ? {..._cursors} : <String>{};
        if (items.length > 500 ||
            items.map((v) => v.addressId).toSet().length != items.length ||
            page.nextCursor.isNotEmpty &&
                (page.nextCursor == cursor ||
                    cursors.contains(page.nextCursor))) {
          throw const FormatException('Saved locations changed. Refresh them.');
        }
        var selected = _scope.location;
        final refreshed = items
            .where((v) => v.addressId == selected?.addressId)
            .firstOrNull;
        if (refreshed != null) {
          selected = refreshed;
        } else if (!more || page.nextCursor.isEmpty) {
          selected = null;
        }
        _items = List.unmodifiable(items);
        _next = page.nextCursor;
        _cursors
          ..clear()
          ..addAll(cursors)
          ..add(cursor);
        _loaded = true;
        _replaceScope(
          requiresLocation: page.requiresLocation,
          location: selected,
          blocked: false,
          refresh: page.requiresLocation && !more,
        );
        return true;
      } catch (_) {
        if (!_disposed) {
          _failed = true;
          _replaceScope(
            requiresLocation: _scope.requiresLocation,
            location: _scope.location,
            blocked: true,
          );
        }
        return false;
      } finally {
        _pending = null;
        if (!_disposed) notifyListeners();
      }
    });
    notifyListeners();
    return _pending!;
  }

  void observeRequired() {
    if (_disposed || _scope.requiresLocation) return;
    _loaded = false;
    _replaceScope(requiresLocation: true, location: null, blocked: false);
    unawaited(load());
  }

  void select(String addressId) {
    if (_disposed || busy || _failed || !_loaded || !_scope.requiresLocation) {
      return;
    }
    final selected = _items.where((v) => v.addressId == addressId).firstOrNull;
    if (selected == null) return;
    _replaceScope(requiresLocation: true, location: selected, blocked: false);
  }

  void clear() {
    if (_disposed || _scope.location == null) return;
    _replaceScope(
      requiresLocation: _scope.requiresLocation,
      location: null,
      blocked: _scope.blocked,
    );
  }

  void _replaceScope({
    required bool requiresLocation,
    required SavedDiscoveryLocation? location,
    required bool blocked,
    bool refresh = false,
  }) {
    final old = _scope;
    if (!refresh &&
        old.requiresLocation == requiresLocation &&
        old.blocked == blocked &&
        old.location?.addressId == location?.addressId &&
        old.location?.displayLabel == location?.displayLabel) {
      return;
    }
    _scope = CatalogBrowseScope(
      revision: old.revision + 1,
      requiresLocation: requiresLocation,
      location: location,
      blocked: blocked,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
