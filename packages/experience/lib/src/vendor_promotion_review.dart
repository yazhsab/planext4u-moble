import 'dart:async';

import 'package:flutter/foundation.dart';

import 'localization.dart' show VendorPromotionText;
import 'vendor_boost_quote.dart';
import 'vendor_money_input.dart';

export 'vendor_boost_quote.dart'
    show VendorBoostPlacements, VendorBoostQuote, VendorBoostTerms;

final _promotionId = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

final class VendorSavedPromotion {
  const VendorSavedPromotion({
    required this.id,
    required this.title,
    required this.revision,
    required this.status,
    required this.amountMinor,
    required this.currency,
    required this.startsAt,
    required this.endsAt,
    this.kind,
    this.reviewReason,
  });

  factory VendorSavedPromotion.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['id'] is! String ||
        !_promotionId.hasMatch(value['id']! as String) ||
        value['title'] is! String ||
        value['revision'] is! int ||
        (value['revision']! as int) < 1 ||
        value['status'] is! String ||
        !const {
          'DRAFT',
          'PENDING_REVIEW',
          'REVIEW_APPROVED',
          'REVIEW_REJECTED',
        }.contains(value['status']) ||
        value['budget'] is! Map<String, Object?> ||
        value['starts_at'] is! String ||
        value['ends_at'] is! String ||
        (value['kind'] != null && value['kind'] is! String) ||
        (value['review_reason_code'] != null &&
            value['review_reason_code'] is! String)) {
      throw const FormatException('Saved promotion is invalid.');
    }
    final budget = value['budget']! as Map<String, Object?>;
    if (budget['amount_minor'] is! int ||
        (budget['amount_minor']! as int) < 0 ||
        (budget['amount_minor']! as int) > VendorMoneyInput.maximumMinor ||
        budget['currency'] is! String) {
      throw const FormatException('Saved promotion budget is invalid.');
    }
    final startsAt = DateTime.parse(value['starts_at']! as String);
    final endsAt = DateTime.parse(value['ends_at']! as String);
    if (!endsAt.isAfter(startsAt)) {
      throw const FormatException('Saved promotion dates are invalid.');
    }
    return VendorSavedPromotion(
      id: value['id']! as String,
      title: value['title']! as String,
      revision: value['revision']! as int,
      status: value['status']! as String,
      amountMinor: budget['amount_minor']! as int,
      currency: VendorMoneyInput.currency(budget['currency']! as String),
      startsAt: startsAt,
      endsAt: endsAt,
      kind: value['kind'] as String?,
      reviewReason: value['review_reason_code'] as String?,
    );
  }

  final String id, title, status, currency;
  final int revision, amountMinor;
  final DateTime startsAt, endsAt;
  final String? kind, reviewReason;

  bool get boostQuoteEligible =>
      kind == 'BOOST' &&
      status == 'REVIEW_APPROVED' &&
      validVendorBoostID(id) &&
      validVendorBoostRevision(revision);

  bool matchesBoostQuote(VendorBoostQuote quote, String placement) {
    final terms = quote.terms;
    return boostQuoteEligible &&
        quote.promotionId == id &&
        quote.promotionRevision == revision &&
        quote.placementCode == placement &&
        (terms == null ||
            (terms.currency == currency &&
                terms.amountMinor <= amountMinor &&
                terms.startsAt.isAtSameMomentAs(startsAt) &&
                terms.endsAt.isAtSameMomentAs(endsAt)));
  }
}

final class VendorPromotionPage {
  VendorPromotionPage(List<VendorSavedPromotion> items, this.nextCursor)
    : items = List.unmodifiable(items);

  factory VendorPromotionPage.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['items'] is! List<Object?> ||
        (value['items']! as List<Object?>).length > 100) {
      throw const FormatException('Saved promotion page is invalid.');
    }
    final items = (value['items']! as List<Object?>)
        .map(VendorSavedPromotion.fromJson)
        .toList();
    final cursor = value['next_cursor'];
    if (items.map((row) => row.id).toSet().length != items.length ||
        (cursor != null &&
            (cursor is! String ||
                !_promotionId.hasMatch(cursor) ||
                items.isEmpty ||
                items.last.id != cursor))) {
      throw const FormatException('Saved promotion page cursor is invalid.');
    }
    return VendorPromotionPage(items, cursor as String?);
  }

  final List<VendorSavedPromotion> items;
  final String? nextCursor;
}

abstract interface class VendorPromotionReviewRemote {
  Future<VendorPromotionPage> savedPromotions({String? after});
  Future<VendorSavedPromotion> savedPromotion(String id);
  Future<VendorSavedPromotion> submitSavedPromotion(
    VendorSavedPromotion draft, {
    required String idempotencyKey,
  });
}

abstract interface class VendorPromotionBoostRemote {
  Future<VendorBoostPlacements> boostPlacements(
    VendorSavedPromotion row, {
    String? after,
  });
  Future<VendorBoostQuote> boostQuote(
    VendorSavedPromotion row,
    String placement,
  );
}

/// Lives with the signed-in Vendor controller. Reads never create or submit a
/// draft. Exact draft revision keys make an interrupted submit safe to retry.
final class VendorPromotionReviewController extends ChangeNotifier {
  VendorPromotionReviewController(this._remote, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final VendorPromotionReviewRemote _remote;
  final DateTime Function() _clock;
  List<VendorSavedPromotion> _items = const [];
  List<VendorSavedPromotion> get items => _items;
  String? _cursor;
  bool get hasMore => _cursor != null;
  bool _busy = false,
      _loaded = false,
      _disposed = false,
      _refreshPending = false;
  bool get busy => _busy;
  bool get loaded => _loaded;
  VendorPromotionText? _message;
  VendorPromotionText? get message => _message;
  bool _failed = false;
  bool get failed => _failed;

  VendorSavedPromotion? _boostRow;
  List<String> _boostPlacements = const [];
  List<String> get boostPlacements => _boostPlacements;
  String? _boostCursor, _selectedPlacement;
  VendorPromotionText? _boostMessage;
  String? get selectedPlacement => _selectedPlacement;
  VendorPromotionText? get boostMessage => _boostMessage;
  bool get hasMoreBoostPlacements => _boostCursor != null;
  bool _boostBusy = false;
  bool get boostBusy => _boostBusy;
  int _boostGeneration = 0;
  VendorBoostTerms? _boostTerms;
  Timer? _boostExpiry;

  VendorBoostTerms? get boostTerms {
    final terms = _boostTerms;
    return terms != null && terms.validUntil.isAfter(_clock()) ? terms : null;
  }

  bool canQuoteBoost(VendorSavedPromotion row) =>
      _remote is VendorPromotionBoostRemote && row.boostQuoteEligible;

  bool showsBoostFor(VendorSavedPromotion row) => identical(_boostRow, row);

  Future<void> discoverBoost(VendorSavedPromotion row) {
    if (!_currentBoostRow(row)) return Future.value();
    _clearBoost();
    _boostRow = row;
    return _loadBoostPlacements(row);
  }

  Future<void> loadMoreBoostPlacements(VendorSavedPromotion row) {
    final cursor = _boostCursor;
    return cursor == null || !showsBoostFor(row)
        ? Future.value()
        : _loadBoostPlacements(row, after: cursor);
  }

  Future<void> _loadBoostPlacements(
    VendorSavedPromotion row, {
    String? after,
  }) => _runBoost(row, (remote, generation) async {
    final page = await remote.boostPlacements(row, after: after);
    if (!_boostIsActive(row, generation)) return;
    if (!page.matches(row.id, row.revision, after: after)) {
      throw const FormatException('Boost placement scope changed.');
    }
    _boostPlacements = List.unmodifiable([
      if (after != null) ..._boostPlacements,
      ...page.placements,
    ]);
    _boostCursor = page.nextCursor;
    if (_boostPlacements.isEmpty) {
      _boostMessage = VendorPromotionText.boostEmpty;
    }
  });

  Future<void> selectBoostPlacement(
    VendorSavedPromotion row,
    String placement,
  ) {
    if (!showsBoostFor(row) || !_boostPlacements.contains(placement)) {
      return Future.value();
    }
    return _runBoost(row, (remote, generation) async {
      _selectedPlacement = placement;
      _boostExpiry?.cancel();
      _boostTerms = null;
      notifyListeners();
      if (!_boostIsActive(row, generation)) return;
      final quote = await remote.boostQuote(row, placement);
      if (!_boostIsActive(row, generation)) return;
      if (!row.matchesBoostQuote(quote, placement)) {
        throw const FormatException('Boost quote scope or terms changed.');
      }
      final terms = quote.terms;
      if (terms == null) {
        _boostMessage = VendorPromotionText.boostUnavailable;
        return;
      }
      final remaining = terms.validUntil.difference(_clock());
      if (remaining <= Duration.zero) {
        _boostMessage = VendorPromotionText.boostExpired;
        return;
      }
      _boostTerms = terms;
      _boostExpiry = Timer(remaining, () {
        if (!_boostIsActive(row, generation)) return;
        _boostTerms = null;
        _boostMessage = VendorPromotionText.boostExpired;
        notifyListeners();
      });
    });
  }

  void closeBoost(VendorSavedPromotion row) {
    if (!showsBoostFor(row)) return;
    _clearBoost();
    notifyListeners();
  }

  bool _currentBoostRow(VendorSavedPromotion row) =>
      !_disposed && !_busy && canQuoteBoost(row) && _items.contains(row);

  bool _boostIsActive(VendorSavedPromotion row, int generation) =>
      generation == _boostGeneration &&
      showsBoostFor(row) &&
      _currentBoostRow(row);

  Future<void> _runBoost(
    VendorSavedPromotion row,
    Future<void> Function(VendorPromotionBoostRemote, int) operation,
  ) async {
    final remote = _remote;
    if (_boostBusy ||
        !_currentBoostRow(row) ||
        remote is! VendorPromotionBoostRemote) {
      return;
    }
    final generation = _boostGeneration;
    _boostBusy = true;
    _boostMessage = null;
    notifyListeners();
    if (!_boostIsActive(row, generation)) return;
    try {
      await operation(remote as VendorPromotionBoostRemote, generation);
    } catch (_) {
      if (_boostIsActive(row, generation)) {
        _boostExpiry?.cancel();
        _boostTerms = null;
        _boostPlacements = const [];
        _boostCursor = null;
        _selectedPlacement = null;
        _boostMessage = VendorPromotionText.boostFailed;
      }
    } finally {
      if (_boostIsActive(row, generation)) {
        _boostBusy = false;
        notifyListeners();
      }
    }
  }

  void _clearBoost() {
    _boostGeneration++;
    _boostExpiry?.cancel();
    _boostExpiry = null;
    _boostRow = null;
    _boostPlacements = const [];
    _boostCursor = null;
    _selectedPlacement = null;
    _boostMessage = null;
    _boostTerms = null;
    _boostBusy = false;
  }

  Future<void> refresh() => _list();
  Future<void> loadMore() =>
      _cursor == null ? Future.value() : _list(after: _cursor);

  void draftSaved() {
    if (_disposed || (!_loaded && !_busy)) return;
    if (_busy) {
      _refreshPending = true;
    } else {
      // Keep the freshly acknowledged save independent from list availability.
      unawaited(refresh());
    }
  }

  Future<void> _list({String? after}) => _run(() async {
    final page = await _remote.savedPromotions(after: after);
    if (_disposed) return;
    if (after != null && page.nextCursor == after) {
      throw const FormatException(
        'Saved promotion pagination did not advance.',
      );
    }
    final byId = <String, VendorSavedPromotion>{
      if (after != null)
        for (final row in _items) row.id: row,
      for (final row in page.items) row.id: row,
    };
    _items = List.unmodifiable(byId.values);
    _cursor = page.nextCursor;
    _loaded = true;
  });

  Future<void> check(VendorSavedPromotion row) => _run(() async {
    final current = await _remote.savedPromotion(row.id);
    if (!_disposed) _replace(current, row.id);
  });

  Future<void> submit(VendorSavedPromotion row) {
    if (row.status != 'DRAFT' ||
        !_items.any(
          (it) =>
              it.id == row.id &&
              it.revision == row.revision &&
              it.status == 'DRAFT',
        )) {
      return Future.value();
    }
    return _run(() async {
      try {
        final receipt = await _remote.submitSavedPromotion(
          row,
          idempotencyKey: 'promotion-submit-${row.id}-${row.revision}',
        );
        if (_disposed) return;
        if (receipt.revision <= row.revision ||
            receipt.status != 'PENDING_REVIEW') {
          throw const FormatException('Review submission receipt is invalid.');
        }
        _replace(receipt, row.id);
        _message = VendorPromotionText.reviewSubmitted;
      } catch (_) {
        if (_disposed) return;
        // A response may have been lost, or another session may have acted.
        // Refresh authoritative state before offering another exact retry.
        try {
          final current = await _remote.savedPromotion(row.id);
          if (_disposed) return;
          _replace(current, row.id);
          if (current.revision > row.revision || current.status != 'DRAFT') {
            _message = VendorPromotionText.reviewChanged;
            return;
          }
        } catch (_) {
          if (_disposed) return;
        }
        _failed = true;
        _message = VendorPromotionText.reviewUnconfirmed;
      }
    });
  }

  void _replace(VendorSavedPromotion current, String expectedId) {
    if (current.id != expectedId) {
      throw const FormatException('Saved promotion identity changed.');
    }
    _items = List.unmodifiable([
      for (final row in _items)
        if (row.id == expectedId && current.revision >= row.revision)
          current
        else
          row,
    ]);
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_disposed || _busy) return;
    _clearBoost();
    _busy = true;
    _failed = false;
    _message = null;
    notifyListeners();
    try {
      await operation();
    } catch (_) {
      if (!_disposed) {
        _failed = true;
        _message = VendorPromotionText.reviewFailed;
      }
    } finally {
      _busy = false;
      if (!_disposed) {
        notifyListeners();
        if (_refreshPending) {
          _refreshPending = false;
          unawaited(refresh());
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clearBoost();
    _items = const [];
    super.dispose();
  }
}
