import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'localization.dart';
import 'vendor_money_input.dart';
import 'vendor_promotion_review.dart';

final class VendorPromotionReviewPanel extends StatefulWidget {
  const VendorPromotionReviewPanel({required this.controller, super.key});

  final VendorPromotionReviewController controller;

  @override
  State<VendorPromotionReviewPanel> createState() =>
      _VendorPromotionReviewPanelState();
}

class _VendorPromotionReviewPanelState
    extends State<VendorPromotionReviewPanel> {
  @override
  void initState() {
    super.initState();
    _refreshAfterBuild();
  }

  @override
  void didUpdateWidget(VendorPromotionReviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) _refreshAfterBuild();
  }

  void _refreshAfterBuild() {
    final original = widget.controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(original, widget.controller)) {
        unawaited(original.refresh());
      }
    });
  }

  Future<void> _confirm(VendorSavedPromotion draft) async {
    final original = widget.controller;
    final t = Planext4uLocalizations.of(context).vendorPromotion;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(t(VendorPromotionText.submitQuestion)),
        content: Text(
          t(VendorPromotionText.confirmReview, values: {'title': draft.title}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t(VendorPromotionText.submitReview)),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        mounted &&
        identical(original, widget.controller)) {
      await original.submit(draft);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final l10n = Planext4uLocalizations.of(context);
    final t = l10n.vendorPromotion;
    final dates = MaterialLocalizations.of(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Planext4uSectionCard(
        title: t(VendorPromotionText.savedTitle),
        subtitle: t(VendorPromotionText.savedDescription),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('vendor-promotions-refresh'),
                onPressed: c.busy ? null : c.refresh,
                icon: const Icon(Icons.refresh),
                label: Text(t(VendorPromotionText.savedRefresh)),
              ),
            ),
            if (c.busy)
              LinearProgressIndicator(
                semanticsLabel: t(VendorPromotionText.savedChecking),
              ),
            if (c.message case final message?)
              Semantics(liveRegion: true, child: Text(t(message))),
            if (c.loaded && c.items.isEmpty && !c.failed)
              Text(t(VendorPromotionText.savedEmpty)),
            for (final row in c.items) ...[
              const Divider(),
              Text(row.title, style: Theme.of(context).textTheme.titleMedium),
              Text(l10n.vendorPromotionStatus(row.status)),
              Text(
                '${l10n.proposedBudget}: ${row.currency} '
                '${VendorMoneyInput.format(row.amountMinor)}',
              ),
              Text(
                '${t(VendorPromotionText.proposalDates)}: ${dates.formatMediumDate(row.startsAt.toLocal())}'
                ' – ${dates.formatMediumDate(row.endsAt.toLocal())}',
              ),
              if (row.reviewReason case final reason?)
                Text(l10n.vendorPromotionReviewReason(reason)),
              Wrap(
                spacing: Planext4uSpacing.x2,
                runSpacing: Planext4uSpacing.x2,
                children: [
                  TextButton(
                    key: ValueKey('vendor-promotion-check-${row.id}'),
                    onPressed: c.busy ? null : () => c.check(row),
                    child: Text(l10n.checkStatus),
                  ),
                  if (row.status == 'DRAFT')
                    OutlinedButton(
                      key: ValueKey('vendor-promotion-submit-${row.id}'),
                      onPressed: c.busy ? null : () => _confirm(row),
                      child: Text(t(VendorPromotionText.submitReview)),
                    ),
                  if (c.canQuoteBoost(row))
                    OutlinedButton.icon(
                      key: ValueKey('vendor-boost-placements-${row.id}'),
                      onPressed: c.busy
                          ? null
                          : () {
                              if (c.showsBoostFor(row)) {
                                c.closeBoost(row);
                              } else {
                                unawaited(c.discoverBoost(row));
                              }
                            },
                      icon: const Icon(Icons.price_check_outlined),
                      label: Text(
                        t(
                          c.showsBoostFor(row)
                              ? VendorPromotionText.closeBoost
                              : VendorPromotionText.openBoost,
                        ),
                      ),
                    ),
                ],
              ),
              if (c.showsBoostFor(row)) _BoostPricing(controller: c, row: row),
            ],
            if (c.hasMore)
              TextButton(
                onPressed: c.busy ? null : c.loadMore,
                child: Text(t(VendorPromotionText.loadPromotions)),
              ),
          ],
        ),
      ),
    );
  }
}

class _BoostPricing extends StatelessWidget {
  const _BoostPricing({required this.controller, required this.row});

  final VendorPromotionReviewController controller;
  final VendorSavedPromotion row;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final text = Theme.of(context).textTheme;
    final t = Planext4uLocalizations.of(context).vendorPromotion;
    String instant(VendorPromotionText key, DateTime value) => t(
      key,
      values: {
        'value': formatLocalInstant(context, value, includeSubseconds: true),
      },
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t(VendorPromotionText.quoteTitle), style: text.titleSmall),
          Text(t(VendorPromotionText.quotePlanning)),
          if (c.boostPlacements.isNotEmpty)
            Text(t(VendorPromotionText.selectPlacement)),
          for (final code in c.boostPlacements)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                selected: c.selectedPlacement == code,
                child: TextButton(
                  key: ValueKey('vendor-boost-placement-$code'),
                  onPressed: c.boostBusy
                      ? null
                      : () => c.selectBoostPlacement(row, code),
                  child: Text(
                    code.replaceAll('_', ' '),
                    textAlign: TextAlign.start,
                  ),
                ),
              ),
            ),
          if (c.hasMoreBoostPlacements)
            TextButton(
              onPressed: c.boostBusy
                  ? null
                  : () => c.loadMoreBoostPlacements(row),
              child: Text(t(VendorPromotionText.morePlacements)),
            ),
          if (c.boostBusy)
            LinearProgressIndicator(
              semanticsLabel: t(VendorPromotionText.checkingBoost),
            ),
          if (c.boostMessage case final message?)
            Semantics(liveRegion: true, child: Text(t(message))),
          if (!c.boostBusy && c.boostPlacements.isEmpty)
            TextButton(
              onPressed: () => c.discoverBoost(row),
              child: Text(t(VendorPromotionText.retryPlacements)),
            ),
          if (c.boostTerms case final terms?)
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(
                      VendorPromotionText.quotePrice,
                      values: {
                        'value':
                            '${terms.currency} ${VendorMoneyInput.format(terms.amountMinor)}',
                      },
                    ),
                    style: text.titleSmall,
                  ),
                  Text(instant(VendorPromotionText.starts, terms.startsAt)),
                  Text(instant(VendorPromotionText.ends, terms.endsAt)),
                  Text(
                    instant(VendorPromotionText.validUntil, terms.validUntil),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
