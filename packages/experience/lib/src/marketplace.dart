import 'dart:async';

import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'catalog_location.dart';

enum MarketplaceStatus { idle, loading, ready, empty, failure }

final class MarketplaceState {
  const MarketplaceState({
    required this.status,
    this.query = '',
    this.results = const [],
    this.categories = const [],
    this.selectedCategoryId,
    this.selectedItem,
    this.nextCursor,
    this.hasMore = false,
    this.loadingMore = false,
    this.suggestions = const [],
    this.suggesting = false,
  });

  final MarketplaceStatus status;
  final String query;
  final List<CatalogItem> results;
  final List<CatalogCategory> categories;
  final String? selectedCategoryId;
  final CatalogItem? selectedItem;
  final String? nextCursor;
  final bool hasMore;
  final bool loadingMore;
  final List<DiscoverySuggestion> suggestions;
  final bool suggesting;
}

final class MarketplaceController extends ChangeNotifier {
  MarketplaceController({required CatalogRemote remote, this.locations})
    : _remote = remote {
    _locationRevision = locations?.scope.revision ?? 0;
    locations?.addListener(_locationChanged);
  }

  final CatalogRemote _remote;
  final CatalogLocationController? locations;
  int get locationRevision => locations?.scope.revision ?? 0;
  int _locationRevision = 0;
  int _browseEpoch = 0;
  int _itemEpoch = 0;
  int _suggestionEpoch = 0;
  bool _disposed = false;
  MarketplaceState _state = const MarketplaceState(
    status: MarketplaceStatus.idle,
  );
  MarketplaceState get state => _state;
  final List<String> _recentQueries = [];
  List<String> get recentQueries => List.unmodifiable(_recentQueries);

  void _locationChanged() {
    if (_disposed || _locationRevision == locationRevision) return;
    _locationRevision = locationRevision;
    ++_browseEpoch;
    ++_itemEpoch;
    ++_suggestionEpoch;
    _set(
      MarketplaceState(
        status: MarketplaceStatus.loading,
        query: _state.query,
        categories: _state.categories,
        selectedCategoryId: _state.selectedCategoryId,
      ),
    );
    unawaited(discover(_state.query));
  }

  Future<bool> _prepare() async =>
      !_disposed && (locations == null || await locations!.ensureLoaded());
  bool _current(int revision) => !_disposed && revision == locationRevision;

  Future<void> discover([String query = '']) async {
    if (_disposed) return;
    final epoch = ++_browseEpoch;
    ++_itemEpoch;
    ++_suggestionEpoch;
    final normalized = query.trim();
    final categoryId = _state.selectedCategoryId;
    _set(
      MarketplaceState(
        status: MarketplaceStatus.loading,
        query: normalized,
        categories: _state.categories,
        selectedCategoryId: categoryId,
      ),
    );
    try {
      if (!await _prepare()) {
        throw StateError('Saved locations are unavailable.');
      }
      if (_disposed || epoch != _browseEpoch) return;
      final revision = locationRevision;
      final values = await Future.wait<Object>([
        _state.categories.isEmpty
            ? _remote.categories()
            : Future.value(
                CatalogPage(
                  items: _state.categories,
                  hasMore: false,
                  projectionStatus: ProjectionStatus.fresh,
                  generatedAt: DateTime.now().toUtc(),
                ),
              ),
        normalized.isEmpty
            ? _remote.items(categoryId: categoryId)
            : _remote.search(query: normalized, categoryId: categoryId),
      ]);
      if (!_current(revision) || epoch != _browseEpoch) return;
      final categories = values[0] as CatalogPage<CatalogCategory>;
      final page = values[1] as CatalogPage<CatalogItem>;
      if (page.discoveryLocationRequired &&
          locations?.scope.requiresLocation == false) {
        locations!.observeRequired();
        return;
      }
      _set(
        MarketplaceState(
          status: page.items.isEmpty
              ? MarketplaceStatus.empty
              : MarketplaceStatus.ready,
          query: normalized,
          categories: categories.items,
          results: page.items,
          selectedItem: _state.selectedItem,
          selectedCategoryId: categoryId,
          nextCursor: page.nextCursor,
          hasMore: page.hasMore,
        ),
      );
      if (normalized.isNotEmpty) {
        _recentQueries.remove(normalized);
        _recentQueries.insert(0, normalized);
        if (_recentQueries.length > 5) _recentQueries.removeLast();
      }
    } catch (_) {
      if (!_disposed && epoch == _browseEpoch) {
        _set(
          MarketplaceState(
            status: MarketplaceStatus.failure,
            query: normalized,
            categories: _state.categories,
            selectedCategoryId: categoryId,
          ),
        );
      }
    }
  }

  MarketplaceState _retaining({
    MarketplaceStatus? status,
    List<CatalogItem>? results,
    CatalogItem? item,
    bool clearItem = false,
    String? cursor,
    bool? hasMore,
    bool loadingMore = false,
    List<DiscoverySuggestion> suggestions = const [],
    bool suggesting = false,
  }) => MarketplaceState(
    status: status ?? _state.status,
    query: _state.query,
    categories: _state.categories,
    selectedCategoryId: _state.selectedCategoryId,
    results: results ?? _state.results,
    selectedItem: clearItem ? null : item ?? _state.selectedItem,
    nextCursor: cursor ?? _state.nextCursor,
    hasMore: hasMore ?? _state.hasMore,
    loadingMore: loadingMore,
    suggestions: suggestions,
    suggesting: suggesting,
  );

  Future<void> suggest(String query) async {
    final remote = _remote;
    if (_disposed || remote is! DiscoverySuggestionRemote) return;
    final epoch = ++_suggestionEpoch;
    _set(_retaining(suggesting: true));
    try {
      if (!await _prepare()) {
        throw StateError('Saved locations are unavailable.');
      }
      if (_disposed || epoch != _suggestionEpoch) return;
      final revision = locationRevision;
      final values = await (remote as DiscoverySuggestionRemote).suggestions(
        query.trim(),
      );
      if (!_current(revision) || epoch != _suggestionEpoch) return;
      _set(_retaining(suggestions: values));
    } catch (_) {
      if (!_disposed && epoch == _suggestionEpoch) _set(_retaining());
    }
  }

  void clearRecentQueries() {
    if (_disposed) return;
    _recentQueries.clear();
    notifyListeners();
  }

  Future<void> selectCategory(String? categoryId, {String? query}) async {
    if (_disposed) return;
    _set(
      MarketplaceState(
        status: _state.status,
        query: _state.query,
        categories: _state.categories,
        selectedCategoryId: categoryId,
      ),
    );
    await discover(query ?? _state.query);
  }

  Future<void> openItem(String id) async {
    if (_disposed) return;
    final epoch = ++_itemEpoch;
    _set(_retaining(status: MarketplaceStatus.loading, clearItem: true));
    try {
      if (!await _prepare()) {
        throw StateError('Saved locations are unavailable.');
      }
      if (_disposed || epoch != _itemEpoch) return;
      final revision = locationRevision;
      final item = await _remote.item(id);
      if (!_current(revision) || epoch != _itemEpoch) return;
      if (item.id != id) {
        throw const FormatException('The requested item changed.');
      }
      _set(_retaining(status: MarketplaceStatus.ready, item: item));
    } catch (_) {
      if (!_disposed && epoch == _itemEpoch) {
        _set(_retaining(status: MarketplaceStatus.failure, clearItem: true));
      }
    }
  }

  Future<void> askQuestion(
    String itemId,
    String question, {
    int? expectedLocationRevision,
  }) async {
    final remote = _remote;
    if (remote is! CatalogQuestionRemote) {
      throw UnsupportedError('Customer questions are unavailable.');
    }
    final revision = locationRevision;
    if (!_current(revision) ||
        locations?.scope.blocked == true ||
        expectedLocationRevision != null &&
            expectedLocationRevision != revision ||
        locations != null && _state.selectedItem?.id != itemId) {
      throw StateError('The selected product location changed.');
    }
    await (remote as CatalogQuestionRemote).askQuestion(
      itemId: itemId,
      question: question.trim(),
    );
    if (_current(revision) &&
        (locations == null || _state.selectedItem?.id == itemId)) {
      await openItem(itemId);
    }
  }

  Future<void> loadMore() async {
    if (_disposed ||
        !_state.hasMore ||
        _state.nextCursor == null ||
        _state.loadingMore) {
      return;
    }
    final epoch = _browseEpoch;
    final revision = locationRevision;
    final query = _state.query;
    final category = _state.selectedCategoryId;
    final cursor = _state.nextCursor;
    _set(_retaining(loadingMore: true));
    try {
      final page = query.isEmpty
          ? await _remote.items(categoryId: category, cursor: cursor)
          : await _remote.search(
              query: query,
              categoryId: category,
              cursor: cursor,
            );
      if (!_current(revision) || epoch != _browseEpoch) return;
      if (page.discoveryLocationRequired &&
          locations?.scope.requiresLocation == false) {
        locations!.observeRequired();
        return;
      }
      final merged = <String, CatalogItem>{
        for (final v in _state.results) v.id: v,
        for (final v in page.items) v.id: v,
      }.values.toList(growable: false);
      _set(
        _retaining(
          status: merged.isEmpty
              ? MarketplaceStatus.empty
              : MarketplaceStatus.ready,
          results: merged,
          cursor: page.nextCursor,
          hasMore: page.hasMore,
        ),
      );
    } catch (_) {
      if (_current(revision) && epoch == _browseEpoch) {
        _set(_retaining(status: MarketplaceStatus.failure));
      }
    }
  }

  void _set(MarketplaceState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    locations?.removeListener(_locationChanged);
    super.dispose();
  }
}
