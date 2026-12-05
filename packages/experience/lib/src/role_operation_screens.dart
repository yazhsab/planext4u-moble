import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import 'account_privacy.dart';
import 'account_privacy_screen.dart';
import 'appearance_preferences.dart';
import 'appearance_preferences_screen.dart';
import 'catalog.dart';
import 'bank_verification.dart';
import 'vendor_bank_replacement_panel.dart';
import 'vendor_carrier_handoff_dialog.dart';
import 'vendor_money_input.dart';
import 'vendor_promotion_review_panel.dart';
import 'identity_profile.dart';
import 'identity_profile_screen.dart';
import 'notification_preferences.dart';
import 'notification_preferences_screen.dart';
import 'private_media_adapters.dart';
import 'onboarding_documents.dart';
import 'role_operations.dart';
import 'phase5.dart' show isEmergencyDescriptionValid;
import 'emergency_services_notice.dart';
import 'localization.dart';
import 'shipment_fulfillment_screens.dart';
import 'role_shell.dart';
import 'franchise_bank_screen.dart';
import 'session_management_screen.dart';
import 'support.dart';
import 'support_screen.dart';

typedef VendorServiceEvidenceCapture =
    Future<String?> Function(VendorWorkItem item);

typedef RiderEvidenceCapture = Future<String?> Function(RiderTask task);
typedef RiderSignatureEvidenceUpload =
    Future<String?> Function(RiderTask task, Uint8List pngBytes);
typedef RiderNavigationAction = Future<void> Function(RiderTask task);

enum _RiderTaskView { offers, active, history }

enum _VendorOrderKind { all, product, food }

String _operationStatus(String value) => value
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0]}${word.substring(1).toLowerCase()}')
    .join(' ');

String _operationReference(String value) =>
    '#${(value.length > 8 ? value.substring(0, 8) : value).toUpperCase()}';

final class VendorOperationsView extends StatefulWidget {
  const VendorOperationsView({
    required this.controller,
    required this.destination,
    this.onboardingProvider,
    this.bankVerificationController,
    this.serviceEvidenceCapture,
    this.zonePolicyVersion = 'zone-policy-v1',
    this.identityProfileController,
    this.sessionManagementController,
    this.notificationPreferencesController,
    this.supportController,
    this.appearancePreferencesController,
    this.accountPrivacyController,
    super.key,
  });
  final VendorOperationsController controller;
  final RoleDestination destination;
  final VendorOnboardingProvider? onboardingProvider;
  final BankVerificationController? bankVerificationController;
  final VendorServiceEvidenceCapture? serviceEvidenceCapture;
  final String zonePolicyVersion;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final AccountPrivacyController? accountPrivacyController;

  @override
  State<VendorOperationsView> createState() => _VendorOperationsViewState();
}

class _VendorOperationsViewState extends State<VendorOperationsView> {
  final _catalogName = TextEditingController();
  final _catalogDescription = TextEditingController();
  final _catalogSku = TextEditingController();
  final _catalogAmount = TextEditingController();
  VendorCatalogDraft? _loadedCatalogDraft;
  final _promotionTitle = TextEditingController();
  final _promotionBudget = TextEditingController();
  VendorPromotionDraft? _loadedPromotionDraft;
  final _promotionDays = TextEditingController(text: '7');
  bool _promotionInvalid = false;
  String _catalogKind = 'SERVICE';
  bool _onboardingBusy = false;
  bool _editingVendorIdentity = false;
  Future<void>? _rejectedDocumentReset;
  String? _onboardingMessage;
  bool _queueActionBusy = false;
  _VendorOrderKind _orderKind = _VendorOrderKind.all;
  DialogRoute<void>? _carrierDialog;
  final Map<String, String> _serviceEvidence = {};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _restoreVendorDrafts();
    if (widget.controller.state.status == OperationsStatus.idle) {
      unawaited(widget.controller.loadAll());
    }
    if (widget.destination.id == 'earnings') {
      unawaited(widget.controller.loadSettlements());
    }
  }

  @override
  void didUpdateWidget(VendorOperationsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _dismissCarrierHandoff();
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _loadedCatalogDraft = null;
      _loadedPromotionDraft = null;
      _promotionInvalid = false;
      _restoreVendorDrafts();
    }
    if (oldWidget.destination.id != widget.destination.id &&
        widget.destination.id == 'earnings') {
      unawaited(widget.controller.loadSettlements());
    }
  }

  @override
  void dispose() {
    _dismissCarrierHandoff();
    widget.controller.removeListener(_changed);
    _catalogName.dispose();
    _catalogDescription.dispose();
    _catalogSku.dispose();
    _catalogAmount.dispose();
    _promotionTitle.dispose();
    _promotionBudget.dispose();
    _promotionDays.dispose();
    super.dispose();
  }

  void _restoreVendorDrafts() {
    final draft = widget.controller.state.catalogDraft;
    if (draft != null && !identical(draft, _loadedCatalogDraft)) {
      _loadedCatalogDraft = draft;
      _catalogKind = draft.kind;
      _catalogName.text = draft.name;
      _catalogDescription.text = draft.description;
      _catalogSku.text = draft.sku;
      _catalogAmount.text = VendorMoneyInput.format(draft.amountMinor);
    }
    final promotion = widget.controller.state.promotionDraft;
    if (promotion != null && !identical(promotion, _loadedPromotionDraft)) {
      _loadedPromotionDraft = promotion;
      _promotionTitle.text = promotion.title;
      _promotionBudget.text = VendorMoneyInput.format(promotion.budgetMinor);
      _promotionDays.text = '${promotion.durationDays}';
    }
  }

  void _changed() {
    if (mounted) {
      _restoreVendorDrafts();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final l10n = Planext4uLocalizations.of(context);
    final privacy = widget.accountPrivacyController;
    final privacyEntry = widget.destination.id == 'profile' && privacy != null
        ? AccountPrivacyEntry(
            key: const ValueKey('vendor-account-privacy'),
            controller: privacy,
          )
        : null;
    if (state.status == OperationsStatus.loading && state.application == null) {
      return _workspaceStateWithPrivacy(
        const Planext4uStatePanel(
          state: Planext4uViewState.loading,
          title: 'Loading vendor workspace',
          message: 'Restoring your verified business state.',
        ),
        privacyEntry,
      );
    }
    if (state.application == null && state.status == OperationsStatus.offline) {
      return _workspaceStateWithPrivacy(
        Planext4uStatePanel(
          state: Planext4uViewState.offline,
          title: 'Vendor workspace is offline',
          message: 'Reconnect to restore your verified business workspace.',
          actionLabel: 'Try again',
          onAction: widget.controller.loadAll,
        ),
        privacyEntry,
      );
    }
    if (state.application == null && state.status == OperationsStatus.failure) {
      return _workspaceStateWithPrivacy(
        Planext4uStatePanel(
          state: Planext4uViewState.error,
          title: 'Vendor workspace unavailable',
          message: 'We couldn’t load your workspace. Try again.',
          actionLabel: 'Try again',
          onAction: widget.controller.loadAll,
        ),
        privacyEntry,
      );
    }
    return RefreshIndicator(
      onRefresh: widget.destination.id == 'earnings'
          ? widget.controller.loadSettlements
          : const {'orders', 'bookings'}.contains(widget.destination.id)
          ? widget.controller.refreshQueue
          : widget.controller.loadAll,
      child: ListView(
        key: ValueKey('vendor-${widget.destination.id}-view'),
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [
          ?privacyEntry,
          if (state.promotionMessage case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: Planext4uSpacing.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(l10n.vendorPromotion(message)),
                  ),
                  TextButton(
                    onPressed: widget.controller.loadAll,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            )
          else if (state.message != null)
            _message(state.message!, state.status),
          switch (widget.destination.id) {
            'overview' => _overview(state),
            'orders' => _orders(state),
            'catalog' => _catalog(state),
            'bookings' => _bookings(state),
            'promotions' => _promotions(state),
            'earnings' => _earnings(state),
            'profile' => _profile(state),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }

  Widget _message(String message, OperationsStatus status) => MaterialBanner(
    content: Text(message),
    actions: [
      TextButton(
        onPressed: widget.controller.loadAll,
        child: const Text('Retry'),
      ),
    ],
  );

  Widget _overview(VendorOperationsState state) {
    final application = state.application;
    if (application == null) {
      return _VendorRegistrationCard(controller: widget.controller);
    }
    final sales = _dashboardSales(state.dashboard);
    final recommendations = switch (state.dashboard['recommendations']) {
      final List<Object?> values => values.whereType<String>().toList(),
      _ => const <String>[],
    };
    final lowStock = state.catalog
        .where((item) => item.stock < 5)
        .toList(growable: false);
    final theme = Theme.of(context);
    final activeQueueLoaded =
        state.queueView == VendorQueueView.active &&
        state.queueStatus == OperationsStatus.ready;
    final nextItem = application.verified && activeQueueLoaded
        ? state.work
              .where(
                (item) =>
                    item.allowedActions.isNotEmpty &&
                    RoleWorkspaceNavigation.action(
                          context,
                          _isBooking(item) ? 'bookings' : 'orders',
                        ) !=
                        null,
              )
              .firstOrNull
        : null;
    final shortcuts = <Widget>[
      if (application.verified) ...[
        ?_workspaceLink(
          id: 'orders',
          title: 'Product and food orders',
          description: activeQueueLoaded
              ? '${state.work.where((item) => !_isBooking(item)).length} active'
              : 'Review the order queue',
          icon: Icons.receipt_long_outlined,
        ),
        ?_workspaceLink(
          id: 'bookings',
          title: 'Service bookings',
          description: activeQueueLoaded
              ? '${state.work.where(_isBooking).length} active'
              : 'Review appointment requests',
          icon: Icons.event_available_outlined,
        ),
        ?_workspaceLink(
          id: 'catalog',
          title: 'Catalog and stock',
          description: 'Manage what customers can buy or book',
          icon: Icons.inventory_2_outlined,
        ),
        ?_workspaceLink(
          id: 'earnings',
          title: 'Earnings and settlements',
          description: 'Review earnings and payout status',
          icon: Icons.account_balance_wallet_outlined,
        ),
      ] else
        ?_workspaceLink(
          id: 'profile',
          title: 'Continue business verification',
          description: 'Check your documents, service zones and bank details',
          icon: Icons.fact_check_outlined,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nextItem != null) ...[
          Semantics(
            container: true,
            button: true,
            child: Material(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(Planext4uRadii.card),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('vendor-next-work'),
                onTap: () =>
                    _showWorkDetails(nextItem, owner: widget.controller),
                child: Padding(
                  padding: const EdgeInsets.all(Planext4uSpacing.x4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Next in queue',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              nextItem.title.isNotEmpty
                                  ? nextItem.title
                                  : (_isBooking(nextItem)
                                        ? 'Service booking'
                                        : 'Order'),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_operationStatus(nextItem.status)} · ${nextItem.total.display()}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Planext4uSpacing.x3),
                      Planext4uIconTile(
                        Icons.arrow_forward_rounded,
                        background: theme.colorScheme.onPrimary.withValues(
                          alpha: .16,
                        ),
                        foreground: theme.colorScheme.onPrimary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Planext4uSpacing.x3),
        ],
        if (!application.verified)
          _statusHeader(application.businessName, application.status, false)
        else
          Planext4uSectionCard(
            title: application.businessName,
            icon: Icons.storefront_outlined,
            trailing: Tooltip(
              message: 'Verified business',
              child: Icon(
                Icons.verified_rounded,
                color: theme.colorScheme.primary,
                size: 22,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stack =
                    constraints.maxWidth < 250 ||
                    MediaQuery.textScalerOf(context).scale(1) >= 1.5;
                final totals = [
                  _overviewTotal('Sales', sales?.display() ?? '—'),
                  _overviewTotal(
                    'Active work',
                    state.dashboard['open_work_items'] ??
                        (activeQueueLoaded ? state.work.length : '—'),
                  ),
                ];
                return Flex(
                  direction: stack ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: stack
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.start,
                  spacing: Planext4uSpacing.x2,
                  children: [
                    for (final total in totals)
                      if (stack) total else Expanded(child: total),
                  ],
                );
              },
            ),
          ),
        if (shortcuts.isNotEmpty) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          Planext4uDetailGroup(
            title: 'Business operations',
            children: shortcuts,
          ),
        ],
        const SizedBox(height: Planext4uSpacing.x4),
        const Planext4uSectionHeader(title: 'Business snapshot'),
        const SizedBox(height: Planext4uSpacing.x2),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stack =
                    constraints.maxWidth < 288 ||
                    MediaQuery.textScalerOf(context).scale(1) >= 1.5;
                final metrics = [
                  _overviewTotal(
                    'Low stock',
                    state.dashboard['low_stock_items'] ?? lowStock.length,
                  ),
                  _overviewTotal(
                    'Catalog',
                    state.dashboard['catalog_items'] ?? state.catalog.length,
                  ),
                  _overviewTotal('Points', state.dashboard['points'] ?? '—'),
                ];
                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: metrics,
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final metric in metrics) Expanded(child: metric),
                  ],
                );
              },
            ),
          ),
        ),
        if (recommendations.isNotEmpty) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          Planext4uSectionCard(
            title: 'Recommended next steps',
            subtitle: 'A few ways to keep your business moving.',
            child: Column(
              children: [
                for (final recommendation in recommendations)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tips_and_updates_outlined),
                    title: Text(recommendation),
                  ),
              ],
            ),
          ),
        ],
        if (lowStock.isNotEmpty) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          Planext4uSectionCard(
            title: 'Low-stock inventory',
            subtitle: 'Quantities below five need attention.',
            child: Column(
              children: [
                for (final item in lowStock)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.name),
                    subtitle: Text('SKU ${item.sku}'),
                    trailing: TextButton(
                      onPressed: item.allowedActions.contains('SET_INVENTORY')
                          ? () => _showInventoryDialog(item)
                          : null,
                      child: Text('Stock ${item.stock}'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _overviewTotal(String label, Object value) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '$value',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colors.primary,
              fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
            ),
          ),
        ],
      ),
    );
  }

  Widget? _workspaceLink({
    required String id,
    required String title,
    required String description,
    required IconData icon,
  }) {
    final open = RoleWorkspaceNavigation.action(context, id);
    if (open == null) return null;
    return ListTile(
      key: ValueKey('vendor-overview-$id'),
      contentPadding: EdgeInsets.zero,
      leading: Planext4uIconTile(icon, size: 34),
      title: Text(title),
      subtitle: Text(description),
      trailing: const ExcludeSemantics(
        child: Icon(Icons.chevron_right_rounded),
      ),
      onTap: open,
    );
  }

  CatalogMoney? _dashboardSales(Map<String, Object?> dashboard) {
    final value = dashboard['sales'];
    if (value == null) return null;
    try {
      return CatalogMoney.fromJson(value);
    } on FormatException {
      return null;
    }
  }

  Widget _orders(VendorOperationsState state) => _workQueue(
    state,
    title: 'Orders',
    emptyMessage: switch (_orderKind) {
      _VendorOrderKind.all => 'Product and food orders will appear here.',
      _VendorOrderKind.product => 'Product orders will appear here.',
      _VendorOrderKind.food => 'Food orders will appear here.',
    },
    include: (item) =>
        !_isBooking(item) &&
        switch (_orderKind) {
          _VendorOrderKind.all => true,
          _VendorOrderKind.product => item.referenceType != 'FOOD',
          _VendorOrderKind.food => item.referenceType == 'FOOD',
        },
    showOrderTypes: true,
  );

  Widget _bookings(VendorOperationsState state) => _workQueue(
    state,
    title: 'Service bookings',
    emptyMessage: 'Service requests and accepted bookings will appear here.',
    include: _isBooking,
  );

  bool _isBooking(VendorWorkItem item) =>
      item.referenceType.contains('BOOKING') ||
      item.referenceType.contains('SERVICE');

  Widget _workQueue(
    VendorOperationsState state, {
    required String title,
    required String emptyMessage,
    required bool Function(VendorWorkItem item) include,
    bool showOrderTypes = false,
  }) {
    if (state.application?.verified != true) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: 'Approval required',
        message:
            'Complete KYC, field verification, zones and bank review first.',
      );
    }
    final work = state.work.where(include).toList(growable: false);
    final history = state.queueView == VendorQueueView.history;
    final loading = state.queueStatus == OperationsStatus.loading;
    final failed =
        state.queueStatus == OperationsStatus.failure ||
        state.queueStatus == OperationsStatus.offline;
    final canAct = !history && !loading && !failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.controller.supportsQueueHistory) ...[
          Planext4uSectionPicker<VendorQueueView>(
            key: const ValueKey('vendor-queue-view'),
            choices: const [
              (
                value: VendorQueueView.active,
                label: 'Active',
                icon: Icons.pending_actions_outlined,
              ),
              (
                value: VendorQueueView.history,
                label: 'History',
                icon: Icons.history_rounded,
              ),
            ],
            selected: state.queueView,
            onChanged: _queueActionBusy || widget.controller.queueCommandBusy
                ? null
                : (view) => unawaited(widget.controller.selectQueueView(view)),
          ),
          const SizedBox(height: Planext4uSpacing.x3),
        ],
        if (showOrderTypes) ...[
          Wrap(
            key: const ValueKey('vendor-order-kinds'),
            spacing: Planext4uSpacing.x2,
            children: [
              for (final (kind, label) in const [
                (_VendorOrderKind.all, 'All orders'),
                (_VendorOrderKind.product, 'Products'),
                (_VendorOrderKind.food, 'Food'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _orderKind == kind,
                  onSelected: (_) => setState(() => _orderKind = kind),
                ),
            ],
          ),
          const SizedBox(height: Planext4uSpacing.x3),
        ],
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Planext4uSpacing.x3),
            child: LinearProgressIndicator(
              semanticsLabel: 'Loading vendor queue',
            ),
          ),
        if (failed)
          Planext4uStatePanel(
            state: state.queueStatus == OperationsStatus.offline
                ? Planext4uViewState.offline
                : Planext4uViewState.error,
            title: history ? 'History unavailable' : 'Active queue unavailable',
            message: state.queueMessage ?? 'Refresh this queue to try again.',
            actionLabel: 'Try again',
            onAction: widget.controller.refreshQueue,
          ),
        if (work.isEmpty && !loading && !failed)
          Planext4uStatePanel(
            state: Planext4uViewState.empty,
            title: history ? 'No $title history' : 'No active $title',
            message: history
                ? 'Completed, cancelled and declined work will appear here.'
                : emptyMessage,
          ),
        for (final item in work) ...[
          const SizedBox(height: 8),
          _queueCard(item, canAct: canAct),
        ],
      ],
    );
  }

  Widget _queueCard(VendorWorkItem item, {required bool canAct}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final booking = _isBooking(item);
    final title = item.title.isEmpty
        ? _operationStatus(item.referenceType)
        : item.title;
    final reference = _operationReference(
      item.referenceId.isEmpty ? item.id : item.referenceId,
    );
    final subtitle = item.customerLabel.isEmpty
        ? reference
        : '${item.customerLabel} · $reference';
    final tone = switch (item.status) {
      'COMPLETED' || 'DELIVERED' => Planext4uStatusTone.success,
      'NEW' ||
      'PLACED' ||
      'REQUESTED' ||
      'PENDING' => Planext4uStatusTone.warning,
      'CANCELLED' || 'REJECTED' || 'DECLINED' => Planext4uStatusTone.neutral,
      _ => Planext4uStatusTone.info,
    };
    final showActions = item.allowedActions.isNotEmpty && canAct;
    final awaitingDecision = showActions && tone == Planext4uStatusTone.warning;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _showWorkDetails(
              item,
              owner: widget.controller,
              readOnly: !canAct,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 13, 12, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Planext4uIconTile(
                    booking
                        ? Icons.event_outlined
                        : item.referenceType == 'FOOD'
                        ? Icons.restaurant_menu_outlined
                        : Icons.receipt_long_outlined,
                    size: 37,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const ExcludeSemantics(child: Icon(Icons.chevron_right)),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: awaitingDecision
                  ? colors.primaryContainer.withValues(alpha: .48)
                  : colors.surfaceContainerLow,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Planext4uStatusPill(
                          label: _operationStatus(item.status),
                          tone: tone,
                        ),
                        Text(
                          item.total.display(),
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontFeatures:
                                Planext4uTextStyles.identifier.fontFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showActions)
                    PopupMenuButton<String>(
                      tooltip: 'Order actions',
                      enabled:
                          !_queueActionBusy &&
                          !widget.controller.queueCommandBusy,
                      onSelected: (status) =>
                          unawaited(_transitionQueue(item, status)),
                      itemBuilder: (_) => [
                        for (final action in item.allowedActions)
                          PopupMenuItem(
                            value: action,
                            enabled:
                                action != 'COMPLETE_WITH_EVIDENCE' ||
                                widget.serviceEvidenceCapture != null,
                            child: Text(_queueLabel(item, action)),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _canShowCarrier(
    VendorWorkItem item,
    VendorOperationsController owner,
    bool readOnly,
  ) =>
      !readOnly &&
      identical(widget.controller, owner) &&
      item.carrierShipping &&
      item.referenceType == 'PRODUCT' &&
      item.status == 'READY_FOR_HANDOVER' &&
      owner.carrierHandoffAvailable;

  Future<void> _showCarrierHandoff(
    VendorWorkItem item,
    VendorOperationsController owner,
  ) async {
    if (!mounted ||
        _carrierDialog != null ||
        !_canShowCarrier(item, owner, false)) {
      return;
    }
    bool current() =>
        mounted &&
        identical(widget.controller, owner) &&
        owner.carrierHandoffAvailable;
    Future<T> scoped<T>(Future<T> Function() action) async {
      if (!current()) throw StateError('Carrier handoff authority changed.');
      final value = await action();
      if (!current()) throw StateError('Carrier handoff authority changed.');
      return value;
    }

    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (_) => VendorCarrierHandoffDialog(
        load: () => scoped(() => owner.carrierHandoff(item)),
        confirm: (handoff) =>
            scoped(() => owner.confirmCarrierHandoff(item, handoff)),
      ),
    );
    _carrierDialog = route;
    try {
      await navigator.push(route);
    } finally {
      if (identical(_carrierDialog, route)) _carrierDialog = null;
    }
  }

  void _dismissCarrierHandoff() {
    final route = _carrierDialog;
    if (route == null) return;
    _carrierDialog = null;
    // Owner replacement can occur during a build. Remove the exact dialog
    // after that frame so an unrelated route is never popped.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  Future<void> _showWorkDetails(
    VendorWorkItem item, {
    required VendorOperationsController owner,
    bool readOnly = false,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Planext4uSpacing.x4,
          0,
          Planext4uSpacing.x4,
          Planext4uSpacing.x4,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Planext4uSummaryHeader(
              title: item.title.isEmpty
                  ? _operationStatus(item.referenceType)
                  : item.title,
              icon: _isBooking(item)
                  ? Icons.event_outlined
                  : Icons.receipt_long_outlined,
              label: _operationStatus(item.status),
              description: item.total.display(),
            ),
            const SizedBox(height: Planext4uSpacing.x4),
            Planext4uDetailGroup(
              title: _isBooking(item) ? 'Booking details' : 'Order details',
              children: [
                _detailRow(
                  'Reference',
                  item.referenceId.isEmpty ? item.id : item.referenceId,
                ),
                if (item.customerLabel.isNotEmpty)
                  _detailRow('Customer', item.customerLabel),
                if (item.shipmentId.isNotEmpty)
                  _detailRow('Shipment', item.shipmentId),
                if (item.startsAt case final scheduled?)
                  _detailRow('Scheduled time', _displayMoment(scheduled)),
                if (item.serviceAddress case final address?)
                  _detailRow(
                    'Service address',
                    address.displayLines.join('\n'),
                  ),
                if (item.refundState.isNotEmpty)
                  _detailRow(
                    'Refund status',
                    _operationStatus(item.refundState),
                  ),
                if (item.updatedAt case final updated?)
                  _detailRow('Last updated', _displayMoment(updated)),
              ],
            ),
            const SizedBox(height: Planext4uSpacing.x4),
            if (item.referenceType == 'SERVICE' &&
                const {
                  'ACCEPTED',
                  'PROVIDER_EN_ROUTE',
                  'ARRIVED',
                  'START_OTP_REQUIRED',
                  'IN_PROGRESS',
                  'COMPLETION_EVIDENCE_REQUIRED',
                }.contains(item.status) &&
                item.serviceAddress == null)
              const Text(
                'The service destination is unavailable. Contact support before travelling.',
              ),
            if (item.lines.isNotEmpty) ...[
              Planext4uDetailGroup(
                title: 'Items',
                children: [
                  for (final line in item.lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: Planext4uSpacing.x3,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${line.quantity} × ${line.name}',
                            style: Theme.of(sheetContext).textTheme.titleSmall,
                          ),
                          if (line.variant.isNotEmpty) Text(line.variant),
                          if (line.options.isNotEmpty)
                            Text(line.options.join(', ')),
                          if (line.note.isNotEmpty)
                            Text('Preparation note: ${line.note}'),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x4),
            ],
            if (item.shipmentId.isNotEmpty && owner.shipmentChatAvailable)
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(
                  Planext4uLocalizations.of(
                    sheetContext,
                  ).shipmentChat(ShipmentChatText.entry),
                ),
                onPressed: () {
                  if (!mounted || !identical(widget.controller, owner)) return;
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ShipmentConversationScreen(
                          orderId: item.id,
                          shipmentId: item.shipmentId,
                          scope: owner,
                          isScopeActive: () =>
                              mounted &&
                              identical(widget.controller, owner) &&
                              owner.shipmentChatAvailable,
                          load: () => owner.shipmentConversation(item),
                          send: (conversationId, body, key) =>
                              owner.sendShipmentMessage(
                                conversationId,
                                body,
                                idempotencyKey: key,
                              ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: Planext4uSpacing.x3),
            if (item.allowedActions.contains('COMPLETE_WITH_EVIDENCE') &&
                widget.serviceEvidenceCapture == null)
              const Text(
                'Completion photos are unavailable right now. Try again later or contact support.',
              ),
            if (_canShowCarrier(item, owner, readOnly))
              OutlinedButton.icon(
                icon: const Icon(Icons.local_shipping_outlined),
                label: Text(
                  Planext4uLocalizations.of(
                    sheetContext,
                  ).vendorCarrier(VendorCarrierText.title),
                ),
                onPressed:
                    _queueActionBusy || widget.controller.queueCommandBusy
                    ? null
                    : () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_showCarrierHandoff(item, owner));
                      },
              ),
            if (readOnly ||
                (item.allowedActions.isEmpty &&
                    !_canShowCarrier(item, owner, readOnly)))
              const Text('No further actions are available for this work.')
            else if (item.allowedActions.isNotEmpty) ...[
              Text(
                'Available actions',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              Wrap(
                spacing: Planext4uSpacing.x2,
                runSpacing: Planext4uSpacing.x2,
                children: [
                  for (final action in item.allowedActions)
                    _workDetailAction(sheetContext, item, action),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _workDetailAction(
    BuildContext sheetContext,
    VendorWorkItem item,
    String action,
  ) {
    final available =
        !_queueActionBusy &&
        !widget.controller.queueCommandBusy &&
        (action != 'COMPLETE_WITH_EVIDENCE' ||
            widget.serviceEvidenceCapture != null);
    void submit() {
      Navigator.of(sheetContext).pop();
      unawaited(_transitionQueue(item, action));
    }

    final label = Text(_queueLabel(item, action));
    if (const {'REJECTED', 'DECLINED', 'CANCELLED'}.contains(action)) {
      final error = Theme.of(sheetContext).colorScheme.error;
      return OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: error),
        onPressed: available ? submit : null,
        child: label,
      );
    }
    return FilledButton(onPressed: available ? submit : null, child: label);
  }

  String _queueLabel(VendorWorkItem item, String action) =>
      !item.isAuthoritativeQueueItem
      ? action.replaceAll('_', ' ')
      : switch (action) {
          'ACCEPTED' => 'Accept',
          'REJECTED' => 'Reject',
          'DECLINED' => 'Decline',
          'PACKING' => 'Start packing',
          'READY_FOR_HANDOVER' => 'Ready for rider',
          'PREPARING' => 'Start preparing',
          'READY' => 'Ready for pickup',
          'PROVIDER_EN_ROUTE' => 'On the way',
          'ARRIVED' => 'Arrived',
          'START_OTP_REQUIRED' => 'Request start OTP',
          'START' => 'Start with OTP',
          'COMPLETION_EVIDENCE_REQUIRED' => 'Prepare completion evidence',
          'COMPLETE_WITH_EVIDENCE' => 'Upload completion photo',
          _ => action.replaceAll('_', ' '),
        };

  Future<void> _transitionQueue(VendorWorkItem item, String status) async {
    if (_queueActionBusy || widget.controller.queueCommandBusy) return;
    setState(() => _queueActionBusy = true);
    try {
      var reason = '', otp = '', photo = '';
      if (item.isAuthoritativeQueueItem &&
          const {'REJECTED', 'DECLINED'}.contains(status)) {
        final value = await _queueInput(
          title:
              'Reason for ${status == 'DECLINED' ? 'declining' : 'rejecting'}',
          label: 'Reason',
          isOtp: false,
          minimumReasonLength: item.referenceType == 'FOOD' ? 8 : 3,
        );
        if (value == null || !mounted) return;
        reason = value;
      }
      if (item.isAuthoritativeQueueItem && status == 'START') {
        final value = await _queueInput(
          title: 'Start service',
          label: 'Customer start OTP',
          isOtp: true,
        );
        if (value == null || !mounted) return;
        otp = value;
      }
      if (item.isAuthoritativeQueueItem && status == 'COMPLETE_WITH_EVIDENCE') {
        final capture = widget.serviceEvidenceCapture;
        if (capture == null) {
          throw StateError('Service evidence capture is unavailable.');
        }
        final key = '${item.id}:${item.revision}';
        photo = _serviceEvidence[key] ?? '';
        if (photo.isEmpty) {
          final captured = await capture(item);
          if (captured == null || !mounted) return;
          if (!RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(captured)) {
            throw const FormatException('The completion evidence is invalid.');
          }
          photo = captured;
          _serviceEvidence[key] = photo;
        }
      }
      await widget.controller.transitionWork(
        item,
        status,
        reason: reason,
        otp: otp,
        photoAssetId: photo,
      );
      if (widget.controller.state.status == OperationsStatus.ready) {
        _serviceEvidence.remove('${item.id}:${item.revision}');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The queue action could not be completed. Refresh and retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _queueActionBusy = false);
    }
  }

  Future<String?> _queueInput({
    required String title,
    required String label,
    required bool isOtp,
    int minimumReasonLength = 3,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _VendorQueueInputDialog(
      title: title,
      label: label,
      isOtp: isOtp,
      minimumReasonLength: minimumReasonLength,
    ),
  );

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: Planext4uSpacing.x1),
        SelectableText(value),
      ],
    ),
  );

  String _displayMoment(DateTime value) {
    final local = value.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$date, $time';
  }

  Widget _catalog(VendorOperationsState state) {
    if (state.application?.verified != true) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: 'Catalog locked',
        message: 'Admin approval is required before publishing supply.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Planext4uSectionCard(
          title: 'Catalog editor',
          subtitle:
              'Save a draft, then publish your changes when you’re ready.',
          trailing: _draftPill(state.catalogDraftStatus),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _catalogKind,
                decoration: const InputDecoration(labelText: 'Listing type'),
                items: const [
                  DropdownMenuItem(value: 'PRODUCT', child: Text('Product')),
                  DropdownMenuItem(value: 'SERVICE', child: Text('Service')),
                  DropdownMenuItem(value: 'FOOD', child: Text('Food')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _catalogKind = value);
                },
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uTextField(
                key: const ValueKey('vendor-catalog-name'),
                label: 'Name',
                hint: 'Product or service name',
                controller: _catalogName,
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              TextField(
                key: const ValueKey('vendor-catalog-description'),
                controller: _catalogDescription,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Describe what your customer will receive',
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uTextField(
                key: const ValueKey('vendor-catalog-sku'),
                label: 'SKU',
                hint: 'Your unique item code',
                helper: 'Letters, numbers, dot, underscore, colon or dash.',
                controller: _catalogSku,
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uTextField(
                key: const ValueKey('vendor-catalog-price'),
                label:
                    'Price (${_loadedCatalogDraft?.currency ?? widget.controller.catalogCurrency})',
                hint: '0.00',
                helper: 'Enter the full price with up to two decimal places.',
                controller: _catalogAmount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Wrap(
                spacing: Planext4uSpacing.x2,
                runSpacing: Planext4uSpacing.x2,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saveCatalogDraft,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save draft'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('vendor-create-catalog'),
                    onPressed:
                        state.catalogDraft == null ||
                            state.catalogDraftStatus ==
                                VendorDraftSyncStatus.syncing
                        ? null
                        : widget.controller.publishCatalogDraft,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Sync draft'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        for (final item in state.catalog)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.name),
                    subtitle: Text(
                      '${item.kind} • ${item.approvalStatus} • ${item.price.display()}\n'
                      'SKU ${item.sku} · Stock ${item.stock}',
                    ),
                    isThreeLine: true,
                    trailing: Icon(
                      item.active ? Icons.visibility : Icons.visibility_off,
                    ),
                  ),
                  if (item.description.isNotEmpty) ...[
                    Text(item.description),
                    const SizedBox(height: Planext4uSpacing.x2),
                  ],
                  Text(
                    item.schedules.isEmpty
                        ? 'No availability published'
                        : '${item.schedules.length} availability window${item.schedules.length == 1 ? '' : 's'} published',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  Wrap(
                    spacing: Planext4uSpacing.x2,
                    runSpacing: Planext4uSpacing.x2,
                    children: [
                      if (item.allowedActions.contains('EDIT'))
                        OutlinedButton.icon(
                          onPressed: () => _showCatalogEditDialog(item),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit listing'),
                        ),
                      if (item.allowedActions.contains('SET_INVENTORY'))
                        OutlinedButton.icon(
                          key: ValueKey('vendor-set-stock-${item.id}'),
                          onPressed: () => _showInventoryDialog(item),
                          icon: const Icon(Icons.inventory_outlined),
                          label: const Text('Set stock'),
                        ),
                      if (item.allowedActions.contains('SET_SCHEDULE'))
                        OutlinedButton.icon(
                          onPressed: () => _showScheduleDialog(item),
                          icon: const Icon(Icons.schedule_outlined),
                          label: const Text('Edit availability'),
                        ),
                      if (state.scheduleDraft?.itemId == item.id)
                        FilledButton(
                          onPressed:
                              state.scheduleDraftStatus ==
                                  VendorDraftSyncStatus.syncing
                              ? null
                              : widget.controller.publishScheduleDraft,
                          child: const Text('Sync availability'),
                        ),
                    ],
                  ),
                  if (state.scheduleDraft?.itemId == item.id) ...[
                    const SizedBox(height: Planext4uSpacing.x2),
                    _draftPill(state.scheduleDraftStatus),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _saveCatalogDraft() {
    try {
      final amount = VendorMoneyInput.parse(_catalogAmount.text);
      widget.controller.saveCatalogDraft(
        kind: _catalogKind,
        name: _catalogName.text,
        description: _catalogDescription.text,
        sku: _catalogSku.text,
        amountMinor: amount,
        currency: _loadedCatalogDraft?.currency,
      );
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid name, description, SKU and positive price.',
          ),
        ),
      );
    }
  }

  Future<void> _showCatalogEditDialog(VendorCatalogItem item) async {
    var name = item.name;
    var description = item.description;
    var sku = item.sku;
    var amount = VendorMoneyInput.format(item.price.amountMinor);
    var kind = item.kind;
    var submitting = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Edit catalog listing'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'PRODUCT', child: Text('Product')),
                    DropdownMenuItem(value: 'SERVICE', child: Text('Service')),
                    DropdownMenuItem(value: 'FOOD', child: Text('Food')),
                  ],
                  onChanged: submitting
                      ? null
                      : (value) {
                          if (value != null) {
                            setDialogState(() => kind = value);
                          }
                        },
                ),
                TextFormField(
                  initialValue: name,
                  onChanged: (value) => name = value,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextFormField(
                  initialValue: description,
                  onChanged: (value) => description = value,
                  decoration: const InputDecoration(labelText: 'Description'),
                  maxLines: 3,
                ),
                TextFormField(
                  initialValue: sku,
                  onChanged: (value) => sku = value,
                  decoration: const InputDecoration(labelText: 'SKU'),
                ),
                TextFormField(
                  key: const ValueKey('vendor-catalog-edit-price'),
                  initialValue: amount,
                  onChanged: (value) => amount = value,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Price (${item.price.currency})',
                    hintText: '0.00',
                    helperText: 'Use up to two decimal places.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('vendor-save-catalog-edit'),
              onPressed: submitting
                  ? null
                  : () async {
                      try {
                        setDialogState(() => submitting = true);
                        await widget.controller.updateCatalog(
                          item: item,
                          kind: kind,
                          name: name,
                          description: description,
                          sku: sku,
                          amountMinor: VendorMoneyInput.parse(
                            amount,
                            allowZero: true,
                          ),
                          currency: item.price.currency,
                        );
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      } on FormatException {
                        if (dialogContext.mounted) {
                          setDialogState(() => submitting = false);
                          _showVendorInputError(
                            'Enter a valid name, description, SKU and price.',
                          );
                        }
                      }
                    },
              child: Text(submitting ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showInventoryDialog(VendorCatalogItem item) async {
    var stock = '${item.stock}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Set stock for ${item.name}'),
        content: TextFormField(
          key: const ValueKey('vendor-stock-input'),
          initialValue: stock,
          onChanged: (value) => stock = value,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Available quantity',
            helperText: 'Enter a value from 0 to 1,000,000.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('vendor-save-stock'),
            onPressed: () {
              try {
                widget.controller.setInventory(
                  item,
                  int.tryParse(stock.trim()) ?? -1,
                );
                Navigator.of(dialogContext).pop();
              } on FormatException {
                _showVendorInputError(
                  'Enter an available quantity from 0 to 1,000,000.',
                );
              }
            },
            child: const Text('Save stock'),
          ),
        ],
      ),
    );
  }

  Future<void> _showScheduleDialog(VendorCatalogItem item) async {
    final existing = item.schedules.firstOrNull;
    final schedule = existing is Map<String, Object?>
        ? existing
        : const <String, Object?>{};
    var weekday = switch (schedule['weekday']) {
      final int value when value >= 1 && value <= 7 => value,
      _ => 1,
    };
    var starts = _clockText(schedule['starts_minute'] as int? ?? 540);
    var ends = _clockText(schedule['ends_minute'] as int? ?? 1020);
    var capacity = '${schedule['capacity'] as int? ?? 4}';
    var buffer = '${schedule['buffer_minutes'] as int? ?? 30}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Availability for ${item.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: weekday,
                  decoration: const InputDecoration(labelText: 'Weekday'),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('Monday')),
                    DropdownMenuItem(value: 2, child: Text('Tuesday')),
                    DropdownMenuItem(value: 3, child: Text('Wednesday')),
                    DropdownMenuItem(value: 4, child: Text('Thursday')),
                    DropdownMenuItem(value: 5, child: Text('Friday')),
                    DropdownMenuItem(value: 6, child: Text('Saturday')),
                    DropdownMenuItem(value: 7, child: Text('Sunday')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => weekday = value);
                    }
                  },
                ),
                TextFormField(
                  key: const ValueKey('vendor-schedule-start'),
                  initialValue: starts,
                  onChanged: (value) => starts = value,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'Start time',
                    hintText: '09:00',
                  ),
                ),
                TextFormField(
                  initialValue: ends,
                  onChanged: (value) => ends = value,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'End time',
                    hintText: '17:00',
                  ),
                ),
                TextFormField(
                  initialValue: capacity,
                  onChanged: (value) => capacity = value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Capacity'),
                ),
                TextFormField(
                  initialValue: buffer,
                  onChanged: (value) => buffer = value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Buffer minutes',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('vendor-save-schedule'),
              onPressed: () {
                try {
                  widget.controller.saveScheduleDraft(
                    item,
                    schedules: [
                      {
                        'weekday': weekday,
                        'starts_minute': _parseClockMinute(starts),
                        'ends_minute': _parseClockMinute(ends),
                        'time_zone': 'Asia/Kolkata',
                        'capacity': int.tryParse(capacity.trim()) ?? 0,
                        'buffer_minutes': int.tryParse(buffer.trim()) ?? -1,
                      },
                      ...item.schedules
                          .skip(1)
                          .whereType<Map<String, Object?>>(),
                    ],
                  );
                  Navigator.of(dialogContext).pop();
                } on FormatException {
                  _showVendorInputError(
                    'Enter a valid non-overlapping time, capacity and buffer.',
                  );
                }
              },
              child: const Text('Save draft'),
            ),
          ],
        ),
      ),
    );
  }

  int _parseClockMinute(String input) {
    final match = RegExp(r'^([0-9]{1,2}):([0-9]{2})$').firstMatch(input.trim());
    if (match == null) throw const FormatException('Time is invalid.');
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 24 || minute > 59 || (hour == 24 && minute != 0)) {
      throw const FormatException('Time is invalid.');
    }
    return hour * 60 + minute;
  }

  String _clockText(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}';

  void _showVendorInputError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _promotions(VendorOperationsState state) {
    final l10n = Planext4uLocalizations.of(context);
    final t = l10n.vendorPromotion;
    if (state.application?.verified != true) {
      return Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: t(VendorPromotionText.locked),
        message: t(VendorPromotionText.approvalRequired),
      );
    }
    final draftStatus = state.promotionReceipt == null
        ? _draftPill(
            state.promotionDraftStatus,
            labelOverride: switch (state.promotionDraftStatus) {
              VendorDraftSyncStatus.none => t(VendorPromotionText.noDraft),
              VendorDraftSyncStatus.draft => l10n.draftSaved,
              VendorDraftSyncStatus.syncing => t(VendorPromotionText.syncing),
              VendorDraftSyncStatus.synced => t(VendorPromotionText.synced),
              VendorDraftSyncStatus.offline => t(
                VendorPromotionText.savedOffline,
              ),
              VendorDraftSyncStatus.conflict => t(VendorPromotionText.conflict),
              VendorDraftSyncStatus.failure => t(
                VendorPromotionText.needsAttention,
              ),
            },
          )
        : Chip(
            label: Text(
              l10n.vendorPromotionStatus(state.promotionReceipt!.status),
            ),
          );
    final stackStatus =
        MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(1) >= 1.8;
    final editor = Planext4uSectionCard(
      title: t(VendorPromotionText.editorTitle),
      subtitle: t(VendorPromotionText.editorHelp),
      trailing: stackStatus ? null : draftStatus,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stackStatus) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: draftStatus,
            ),
            const SizedBox(height: Planext4uSpacing.x3),
          ],
          if (state.promotionReceipt case final receipt?) ...[
            Text(
              receipt.status == 'DRAFT'
                  ? l10n.draftSaved
                  : l10n.vendorPromotionStatus(receipt.status),
              key: const ValueKey('vendor-promotion-saved-status'),
            ),
            Text(l10n.draftReference),
            SelectableText(
              receipt.id,
              key: const ValueKey('vendor-promotion-saved-reference'),
            ),
            const SizedBox(height: Planext4uSpacing.x3),
          ],
          Planext4uTextField(
            key: const ValueKey('vendor-promotion-title'),
            label: t(VendorPromotionText.campaignTitle),
            hint: t(VendorPromotionText.campaignHint),
            controller: _promotionTitle,
            enabled: widget.controller.canPreparePromotion,
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Planext4uTextField(
            key: const ValueKey('vendor-promotion-budget'),
            label:
                '${l10n.proposedBudget} (${_loadedPromotionDraft?.currency ?? widget.controller.catalogCurrency})',
            hint: '0.00',
            controller: _promotionBudget,
            enabled: widget.controller.canPreparePromotion,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Planext4uSpacing.x4,
              top: Planext4uSpacing.x2,
              end: Planext4uSpacing.x4,
            ),
            child: Text(
              t(VendorPromotionText.budgetHelp),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Planext4uTextField(
            label: t(VendorPromotionText.duration),
            controller: _promotionDays,
            enabled: widget.controller.canPreparePromotion,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          if (state.promotionDraft case final draft?) ...[
            Text(
              t(
                VendorPromotionText.prepared,
                values: {
                  'title': draft.title,
                  'amount':
                      '${draft.currency} ${VendorMoneyInput.format(draft.budgetMinor)}',
                  'days': MaterialLocalizations.of(
                    context,
                  ).formatDecimal(draft.durationDays),
                },
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x2),
          ],
          if (_promotionInvalid) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                t(VendorPromotionText.invalidDraft),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x3),
          ],
          Wrap(
            spacing: Planext4uSpacing.x2,
            runSpacing: Planext4uSpacing.x2,
            children: [
              OutlinedButton.icon(
                onPressed: widget.controller.canPreparePromotion
                    ? _savePromotionDraft
                    : null,
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.prepareDraft),
              ),
              FilledButton.icon(
                key: const ValueKey('vendor-publish-promotion'),
                onPressed:
                    state.promotionDraft == null ||
                        state.promotionDraftStatus ==
                            VendorDraftSyncStatus.syncing
                    ? null
                    : widget.controller.publishPromotionDraft,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  widget.controller.promotionSaveOutcomeUnknown
                      ? t(VendorPromotionText.retryDraft)
                      : l10n.saveDraftToAccount,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final review = widget.controller.promotionReview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        editor,
        if (review != null) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          VendorPromotionReviewPanel(controller: review),
        ],
      ],
    );
  }

  void _savePromotionDraft() {
    final days = int.tryParse(_promotionDays.text.trim());
    try {
      widget.controller.savePromotionDraft(
        title: _promotionTitle.text,
        budgetMinor: VendorMoneyInput.parse(_promotionBudget.text),
        currency: _loadedPromotionDraft?.currency,
        durationDays: days ?? 0,
      );
      if (_promotionInvalid) setState(() => _promotionInvalid = false);
    } on FormatException {
      setState(() => _promotionInvalid = true);
    }
  }

  Widget _draftPill(VendorDraftSyncStatus status, {String? labelOverride}) {
    final (label, tone) = switch (status) {
      VendorDraftSyncStatus.none => ('No draft', Planext4uStatusTone.neutral),
      VendorDraftSyncStatus.draft => (
        'Draft saved',
        Planext4uStatusTone.warning,
      ),
      VendorDraftSyncStatus.syncing => ('Syncing', Planext4uStatusTone.info),
      VendorDraftSyncStatus.synced => ('Synced', Planext4uStatusTone.success),
      VendorDraftSyncStatus.offline => (
        'Saved offline',
        Planext4uStatusTone.warning,
      ),
      VendorDraftSyncStatus.conflict => (
        'Conflict',
        Planext4uStatusTone.danger,
      ),
      VendorDraftSyncStatus.failure => (
        'Needs attention',
        Planext4uStatusTone.danger,
      ),
    };
    return Planext4uStatusPill(label: labelOverride ?? label, tone: tone);
  }

  Widget _earnings(VendorOperationsState state) => _SettlementView(
    ledger: state.ledger,
    payouts: state.payouts,
    onRequestPayout: widget.controller.requestPayout,
  );

  Widget _profile(VendorOperationsState state) {
    final application = state.application;
    final replacement = widget.controller.bankReplacement;
    final bankVerification = widget.bankVerificationController;
    if (application == null) {
      return Column(
        children: [
          const FranchiseBankEntry(),
          _VendorRegistrationCard(controller: widget.controller),
        ],
      );
    }
    if (_editingVendorIdentity) {
      return _VendorRegistrationCard(
        controller: widget.controller,
        profile: application,
        onSaved: () async {
          final provider = widget.onboardingProvider;
          if (provider is OnboardingDocumentReset) {
            await (provider as OnboardingDocumentReset).resetDocuments();
          }
          if (mounted) {
            setState(() {
              _editingVendorIdentity = false;
              _rejectedDocumentReset = null;
            });
          }
        },
        onCancel: () => setState(() => _editingVendorIdentity = false),
      );
    }
    final reviewing = !application.verified;
    final documentsSaved = application.documents.isNotEmpty;
    final visitSaved =
        application.fieldVisit != null ||
        application.status.contains('FIELD_VISIT');
    final zonesSaved = application.zoneCount > 0;
    final bankSaved = application.bankStatus != 'NOT_CONFIGURED';
    final completedSteps = [
      documentsSaved,
      visitSaved,
      zonesSaved,
      bankSaved,
    ].where((value) => value).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusHeader(
          application.businessName,
          application.status,
          application.verified,
        ),
        if (reviewing) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          Semantics(
            label: '$completedSteps of 4 onboarding steps saved',
            child: LinearProgressIndicator(value: completedSteps / 4),
          ),
          const SizedBox(height: Planext4uSpacing.x2),
          Text(
            '$completedSteps of 4 steps saved. You can resume after sign-in.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (_onboardingBusy) ...[
          const SizedBox(height: Planext4uSpacing.x3),
          const LinearProgressIndicator(
            key: ValueKey('vendor-onboarding-progress'),
          ),
        ],
        if (_onboardingMessage != null) ...[
          const SizedBox(height: Planext4uSpacing.x3),
          Semantics(
            liveRegion: true,
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(_onboardingMessage!),
              ),
            ),
          ),
        ],
        const SizedBox(height: Planext4uSpacing.x4),
        Planext4uSectionCard(
          title: 'Business identity',
          subtitle: 'Business and legal contact details.',
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storefront_outlined),
                title: const Text('Business type'),
                subtitle: Text(
                  application.businessType.isEmpty
                      ? 'Not supplied'
                      : application.businessType,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: const Text('Primary contact'),
                subtitle: Text(
                  application.contactName.isEmpty
                      ? 'Not supplied'
                      : application.contactName,
                ),
              ),
              if (!application.verified)
                TextButton(
                  key: const ValueKey('vendor-correct-identity'),
                  onPressed: _onboardingBusy
                      ? null
                      : () => setState(() => _editingVendorIdentity = true),
                  child: const Text('Correct business identity'),
                ),
              if (application.updatedAt != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.update_outlined),
                  title: const Text('Application updated'),
                  subtitle: Text(_displayMoment(application.updatedAt!)),
                ),
            ],
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        if (reviewing ||
            documentsSaved ||
            application.allowedActions.contains('SUBMIT_DOCUMENTS'))
          _step(
            reviewing
                ? '1. Private documents and OCR review'
                : 'Private documents and OCR review',
            application.documents.isEmpty
                ? widget.onboardingProvider == null
                      ? 'Document upload is unavailable right now. Contact support for help completing your application.'
                      : 'Ready for secure document collection.'
                : '${application.documents.length} uploaded',
            completed: application.documents.isNotEmpty,
            action:
                application.allowedActions.contains('SUBMIT_DOCUMENTS') &&
                    widget.onboardingProvider != null &&
                    !_onboardingBusy
                ? _collectVendorDocuments
                : null,
            actionLabel: application.documents.isEmpty ? 'Verify' : 'Resubmit',
          ),
        if (application.allowedActions.contains('SUBMIT_DOCUMENTS') &&
            widget.onboardingProvider == null)
          const _OnboardingProviderUnavailable(
            key: ValueKey('vendor-document-provider-unavailable'),
            capability: 'Document and KYC verification',
          ),
        if (application.documentSummaries.isNotEmpty)
          for (final document in application.documentSummaries)
            Card(
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(document.kind.replaceAll('_', ' ')),
                subtitle: Text(
                  [
                    document.ocrStatus.replaceAll('_', ' '),
                    if (document.reviewReason != null) document.reviewReason!,
                  ].join(' • '),
                ),
              ),
            ),
        if (reviewing ||
            visitSaved ||
            application.allowedActions.contains('SCHEDULE_FIELD_VISIT'))
          _step(
            reviewing ? '2. Field visit' : 'Field visit',
            application.fieldVisit != null
                ? 'Scheduled ${_displayMoment(application.fieldVisit!.scheduledAt)}'
                : application.status.contains('FIELD_VISIT')
                ? application.status.replaceAll('_', ' ')
                : 'Scheduled only when policy requires it',
            completed:
                application.fieldVisit?.checkedInAt != null ||
                application.status.contains('FIELD_VISIT_PASSED') ||
                application.verified,
            action: application.allowedActions.contains('SCHEDULE_FIELD_VISIT')
                ? _scheduleVendorFieldVisit
                : null,
            actionLabel: application.fieldVisit == null
                ? 'Schedule'
                : 'Reschedule',
          ),
        if (reviewing ||
            zonesSaved ||
            application.allowedActions.contains('SET_ZONES'))
          _step(
            reviewing ? '3. Service zones' : 'Service zones',
            application.zoneCount == 0
                ? 'Add an operating area covered by the current zone policy.'
                : '${application.zoneCount} configured',
            completed: application.zoneCount > 0,
            action:
                application.allowedActions.contains('SET_ZONES') &&
                    !_onboardingBusy
                ? _configureVendorZones
                : null,
            actionLabel: application.zoneCount == 0 ? 'Add zone' : 'Update',
          ),
        if (application.serviceZones.isNotEmpty)
          for (final zone in application.serviceZones)
            Card(
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: Text(zone.id),
                subtitle: Text(
                  '${zone.postalCodes.join(', ')} • ${zone.radiusKm.toStringAsFixed(1)} km\n'
                  'Policy ${zone.policyVersion}',
                ),
                isThreeLine: true,
              ),
            ),
        if (reviewing ||
            bankSaved ||
            application.allowedActions.contains('SUBMIT_BANK'))
          _step(
            reviewing ? '4. Bank verification' : 'Bank verification',
            application.bankStatus == 'NOT_CONFIGURED' &&
                    !_bankProviderAvailable(widget.onboardingProvider)
                ? 'Bank verification is unavailable right now. Try again later or contact support.'
                : application.bankStatus.replaceAll('_', ' '),
            completed: application.bankStatus != 'NOT_CONFIGURED',
            action:
                application.allowedActions.contains('SUBMIT_BANK') &&
                    _bankProviderAvailable(widget.onboardingProvider) &&
                    !_onboardingBusy
                ? _tokenizeVendorBank
                : null,
            actionLabel: application.bankStatus == 'NOT_CONFIGURED'
                ? 'Add bank'
                : 'Resubmit',
          ),
        if (application.allowedActions.contains('SUBMIT_BANK') &&
            !_bankProviderAvailable(widget.onboardingProvider))
          const _OnboardingProviderUnavailable(
            key: ValueKey('vendor-bank-provider-unavailable'),
            capability: 'Bank verification',
          ),
        if (application.bank != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: Text(application.bank!.holderName),
              subtitle: Text(
                'Account ending ${application.bank!.last4} • ${application.bank!.ifsc}\n'
                '${application.bank!.status.replaceAll('_', ' ')}',
              ),
              isThreeLine: true,
            ),
          ),
        if (application.verified &&
            replacement != null &&
            bankVerification != null)
          VendorBankReplacementPanel(
            key: ObjectKey(replacement),
            controller: replacement,
            bankVerification: bankVerification,
            applicationRevision: application.revision,
            holderName: application.contactName,
            reloadApplication: widget.controller.loadAll,
          ),
        if (application.timeline.isNotEmpty) ...[
          const SizedBox(height: Planext4uSpacing.x3),
          Planext4uSectionCard(
            title: 'Application timeline',
            subtitle: 'Latest application updates.',
            child: Column(
              children: [
                for (final event in application.timeline.reversed.take(6))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history_outlined),
                    title: Text(event.status.replaceAll('_', ' ')),
                    subtitle: Text(
                      [
                        _displayMoment(event.createdAt),
                        if (event.reason != null) event.reason!,
                      ].join(' • '),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Planext4uSpacing.x3),
        const FranchiseBankEntry(),
        if (widget.identityProfileController != null)
          ListTile(
            key: const ValueKey('vendor-edit-identity-profile'),
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('Personal profile'),
            subtitle: const Text(
              'Edit your display name, language and time zone',
            ),
            onTap: () => _openIdentityProfile(
              context,
              widget.identityProfileController!,
            ),
          ),
        ListTile(
          key: const ValueKey('vendor-support'),
          leading: const Icon(Icons.support_agent),
          title: const Text('Vendor support'),
          subtitle: const Text('Catalogue, order, payment and payout help'),
          onTap: widget.supportController == null
              ? null
              : () => _openSupport(context, widget.supportController!),
        ),
        if (widget.notificationPreferencesController != null)
          ListTile(
            key: const ValueKey('vendor-notification-preferences'),
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notification preferences'),
            subtitle: const Text(
              'Choose channels for operations, payouts and offers',
            ),
            onTap: () => _openNotificationPreferences(
              context,
              widget.notificationPreferencesController!,
            ),
          ),
        if (widget.appearancePreferencesController != null)
          ListTile(
            key: const ValueKey('vendor-appearance-preferences'),
            leading: const Icon(Icons.contrast_outlined),
            title: const Text('Appearance and accessibility'),
            subtitle: const Text(
              'Language, theme, text size, motion and data usage',
            ),
            onTap: () => _openAppearancePreferences(
              context,
              widget.appearancePreferencesController!,
            ),
          ),
        if (widget.sessionManagementController != null)
          ListTile(
            key: const ValueKey('vendor-signed-in-devices'),
            leading: const Icon(Icons.devices_outlined),
            title: const Text('Signed-in devices'),
            subtitle: const Text(
              'Review account sessions and sign out another device',
            ),
            onTap: () => _openSessionManagement(
              context,
              widget.sessionManagementController!,
            ),
          ),
      ],
    );
  }

  Future<void> _collectVendorDocuments() async {
    final provider = widget.onboardingProvider;
    if (provider == null) return;
    await _runOnboarding(() async {
      if (widget.controller.state.application?.status == 'REJECTED' &&
          provider is OnboardingDocumentReset) {
        await (_rejectedDocumentReset ??= (provider as OnboardingDocumentReset)
            .resetDocuments(
              reviewKey:
                  'vendor:${widget.controller.state.application!.id}:${widget.controller.state.application!.revision}',
            ));
      }
      final documents = await provider.collectDocuments();
      await widget.controller.submitOnboardingDocuments(documents);
    }, 'Documents submitted for private OCR and KYC review.');
  }

  Future<void> _tokenizeVendorBank() async {
    final provider = widget.onboardingProvider;
    if (provider == null) return;
    await _runOnboarding(() async {
      final bank = await provider.tokenizeBankAccount();
      await widget.controller.configureOnboardingBank(bank);
    }, 'Verified bank account submitted for onboarding review.');
  }

  Future<void> _configureVendorZones() async {
    final zone = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) =>
          _VendorZoneDialog(policyVersion: widget.zonePolicyVersion),
    );
    if (zone == null || !mounted) return;
    await _runOnboarding(
      () => widget.controller.configureZones([zone]),
      'Service zone saved.',
    );
  }

  Future<void> _scheduleVendorFieldVisit() async {
    final visit = await showDialog<VendorFieldVisitDraft>(
      context: context,
      builder: (_) => const _VendorFieldVisitDialog(),
    );
    if (visit == null || !mounted) return;
    await _runOnboarding(
      () => widget.controller.scheduleFieldVisit(visit),
      'Field visit scheduled.',
    );
  }

  Future<void> _runOnboarding(
    Future<void> Function() action,
    String successMessage,
  ) async {
    setState(() {
      _onboardingBusy = true;
      _onboardingMessage = null;
    });
    try {
      await action();
      if (!mounted) return;
      if (widget.controller.state.status == OperationsStatus.ready) {
        _onboardingMessage = successMessage;
      }
    } catch (_) {
      if (!mounted) return;
      _onboardingMessage =
          'We couldn’t complete this verification step. Please try again.';
    } finally {
      if (mounted) setState(() => _onboardingBusy = false);
    }
  }

  Widget _statusHeader(String title, String status, bool verified) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusLabel = switch (status) {
      'APPROVED' => 'Your business is approved',
      'PENDING' || 'SUBMITTED' => 'Verification in progress',
      'REJECTED' => 'Application needs attention',
      'SUSPENDED' => 'Business access paused',
      _ => _operationStatus(status),
    };
    return Material(
      borderRadius: BorderRadius.circular(16),
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(Planext4uSpacing.x5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  Text(
                    statusLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Planext4uSpacing.x3),
            Planext4uIconTile(
              verified ? Icons.verified_outlined : Icons.pending_outlined,
              size: 42,
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(
    String title,
    String subtitle, {
    required bool completed,
    Future<void> Function()? action,
    String actionLabel = 'Continue',
  }) => Card(
    child: ListTile(
      leading: Icon(
        completed ? Icons.check_circle_outline : Icons.pending_outlined,
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: action == null
          ? null
          : TextButton(onPressed: action, child: Text(actionLabel)),
    ),
  );
}

final class _VendorQueueInputDialog extends StatefulWidget {
  const _VendorQueueInputDialog({
    required this.title,
    required this.label,
    required this.isOtp,
    this.minimumReasonLength = 3,
  });
  final int minimumReasonLength;
  final String title, label;
  final bool isOtp;
  @override
  State<_VendorQueueInputDialog> createState() =>
      _VendorQueueInputDialogState();
}

class _VendorQueueInputDialogState extends State<_VendorQueueInputDialog> {
  final _text = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _form,
      child: TextFormField(
        key: ValueKey(
          widget.isOtp ? 'vendor-service-start-otp' : 'vendor-queue-reason',
        ),
        controller: _text,
        autofocus: true,
        keyboardType: widget.isOtp
            ? TextInputType.number
            : TextInputType.multiline,
        maxLength: widget.isOtp ? 6 : 500,
        obscureText: widget.isOtp,
        enableSuggestions: !widget.isOtp,
        autocorrect: !widget.isOtp,
        decoration: InputDecoration(labelText: widget.label),
        validator: (value) => widget.isOtp
            ? (RegExp(r'^[0-9]{6}$').hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Enter the six-digit customer OTP.')
            : ((value?.trim().length ?? 0) >= widget.minimumReasonLength
                  ? null
                  : 'Enter a reason of at least ${widget.minimumReasonLength} characters.'),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('vendor-queue-confirm'),
        onPressed: () {
          if (_form.currentState?.validate() ?? false) {
            Navigator.pop(context, _text.text.trim());
          }
        },
        child: const Text('Continue'),
      ),
    ],
  );
}

final class _OnboardingProviderUnavailable extends StatelessWidget {
  const _OnboardingProviderUnavailable({required this.capability, super.key});

  final String capability;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.lock_outline),
        title: Text('$capability unavailable'),
        subtitle: const Text(
          'This step is unavailable right now. Contact support for help completing your application.',
        ),
      ),
    ),
  );
}

final class _VendorZoneDialog extends StatefulWidget {
  const _VendorZoneDialog({required this.policyVersion});

  final String policyVersion;

  @override
  State<_VendorZoneDialog> createState() => _VendorZoneDialogState();
}

class _VendorZoneDialogState extends State<_VendorZoneDialog> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _postalCodes = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _radius = TextEditingController(text: '10');

  @override
  void dispose() {
    _id.dispose();
    _postalCodes.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _radius.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add service zone'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const ValueKey('vendor-zone-id'),
              controller: _id,
              decoration: const InputDecoration(labelText: 'Zone name'),
              validator: _required,
            ),
            TextFormField(
              key: const ValueKey('vendor-zone-postal-codes'),
              controller: _postalCodes,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Postal codes',
                helperText: 'Comma-separated, 4–10 digits each.',
              ),
              validator: (value) {
                final codes = _codes(value);
                return codes.isEmpty ||
                        codes.any(
                          (code) => !RegExp(r'^[0-9]{4,10}$').hasMatch(code),
                        )
                    ? 'Enter valid postal codes.'
                    : null;
              },
            ),
            TextFormField(
              key: const ValueKey('vendor-zone-latitude'),
              controller: _latitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Latitude'),
              validator: (value) => _coordinate(value, 90),
            ),
            TextFormField(
              key: const ValueKey('vendor-zone-longitude'),
              controller: _longitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Longitude'),
              validator: (value) => _coordinate(value, 180),
            ),
            TextFormField(
              key: const ValueKey('vendor-zone-radius'),
              controller: _radius,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Radius (km)'),
              validator: (value) {
                final radius = double.tryParse(value?.trim() ?? '');
                return radius == null || radius <= 0 || radius > 250
                    ? 'Enter a radius from 0 to 250 km.'
                    : null;
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('vendor-save-zone'),
        onPressed: _save,
        child: const Text('Save zone'),
      ),
    ],
  );

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(<String, Object?>{
      'id': _id.text.trim(),
      'postal_codes': _codes(_postalCodes.text),
      'latitude': double.parse(_latitude.text.trim()),
      'longitude': double.parse(_longitude.text.trim()),
      'radius_km': double.parse(_radius.text.trim()),
      'policy_version': widget.policyVersion,
    });
  }

  static String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  static List<String> _codes(String? value) => (value ?? '')
      .split(',')
      .map((code) => code.trim())
      .where((code) => code.isNotEmpty)
      .toSet()
      .toList(growable: false);

  static String? _coordinate(String? value, double limit) {
    final coordinate = double.tryParse(value?.trim() ?? '');
    return coordinate == null ||
            !coordinate.isFinite ||
            coordinate.abs() > limit
        ? 'Enter a valid coordinate.'
        : null;
  }
}

final class _VendorFieldVisitDialog extends StatefulWidget {
  const _VendorFieldVisitDialog();

  @override
  State<_VendorFieldVisitDialog> createState() =>
      _VendorFieldVisitDialogState();
}

class _VendorFieldVisitDialogState extends State<_VendorFieldVisitDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _scheduledAt;
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _radius = TextEditingController(text: '200');

  @override
  void initState() {
    super.initState();
    _scheduledAt = TextEditingController(
      text: DateTime.now()
          .toUtc()
          .add(const Duration(days: 1))
          .toIso8601String(),
    );
  }

  @override
  void dispose() {
    _scheduledAt.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _radius.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Schedule field visit'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const ValueKey('vendor-visit-time'),
              controller: _scheduledAt,
              decoration: const InputDecoration(
                labelText: 'Scheduled time (ISO 8601)',
              ),
              validator: (value) =>
                  DateTime.tryParse(value?.trim() ?? '') == null
                  ? 'Enter a valid date and time.'
                  : null,
            ),
            TextFormField(
              key: const ValueKey('vendor-visit-latitude'),
              controller: _latitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Business latitude'),
              validator: (value) =>
                  _VendorZoneDialogState._coordinate(value, 90),
            ),
            TextFormField(
              key: const ValueKey('vendor-visit-longitude'),
              controller: _longitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Business longitude',
              ),
              validator: (value) =>
                  _VendorZoneDialogState._coordinate(value, 180),
            ),
            TextFormField(
              key: const ValueKey('vendor-visit-radius'),
              controller: _radius,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Check-in radius (metres)',
              ),
              validator: (value) {
                final radius = int.tryParse(value?.trim() ?? '');
                return radius == null || radius < 25 || radius > 1000
                    ? 'Enter a radius from 25 to 1000 metres.'
                    : null;
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('vendor-schedule-visit'),
        onPressed: _save,
        child: const Text('Schedule'),
      ),
    ],
  );

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      VendorFieldVisitDraft(
        scheduledAt: DateTime.parse(_scheduledAt.text.trim()).toUtc(),
        latitude: double.parse(_latitude.text.trim()),
        longitude: double.parse(_longitude.text.trim()),
        allowedRadiusMeters: int.parse(_radius.text.trim()),
      ),
    );
  }
}

final class _VendorRegistrationCard extends StatefulWidget {
  const _VendorRegistrationCard({
    required this.controller,
    this.profile,
    this.onSaved,
    this.onCancel,
  });
  final VendorApplication? profile;
  final Future<void> Function()? onSaved;
  final VoidCallback? onCancel;
  final VendorOperationsController controller;
  @override
  State<_VendorRegistrationCard> createState() =>
      _VendorRegistrationCardState();
}

class _VendorRegistrationCardState extends State<_VendorRegistrationCard> {
  final _business = TextEditingController();
  final _contact = TextEditingController();
  final _businessType = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    _business.text = widget.profile?.businessName ?? '';
    _contact.text = widget.profile?.contactName ?? '';
    _businessType.text = widget.profile?.businessType ?? '';
  }

  @override
  void dispose() {
    _business.dispose();
    _contact.dispose();
    _businessType.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final registering = widget.profile == null;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Planext4uPageLead(
            title: registering
                ? 'Register your business'
                : 'Correct business identity',
            description: registering
                ? 'Use your registered business details and the legal name held by your bank.'
                : 'Saving restarts document, field visit, service zone and bank verification.',
            icon: Icons.storefront_outlined,
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Planext4uSectionCard(
            title: 'Business identity',
            child: Column(
              children: [
                TextFormField(
                  key: const ValueKey('vendor-business-name'),
                  controller: _business,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Business name'),
                  validator: _requiredName,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextFormField(
                  key: const ValueKey('vendor-contact-name'),
                  controller: _contact,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: _requiredName,
                  decoration: const InputDecoration(
                    labelText: 'Legal contact name (as held by bank)',
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextFormField(
                  key: const ValueKey('vendor-business-type'),
                  controller: _businessType,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Business type'),
                  validator: _requiredName,
                ),
              ],
            ),
          ),
          const SizedBox(height: Planext4uSpacing.x4),
          FilledButton(
            key: const ValueKey('vendor-register'),
            onPressed: _saving ? null : _save,
            child: Text(
              registering
                  ? 'Start verified onboarding'
                  : 'Save and restart verification',
            ),
          ),
          if (widget.onCancel != null)
            TextButton(
              onPressed: _saving ? null : widget.onCancel,
              child: const Text('Cancel'),
            ),
        ],
      ),
    );
  }

  String? _requiredName(String? value) =>
      (value?.trim().length ?? 0) < 3 || (value?.length ?? 0) > 120
      ? 'Enter 3–120 characters.'
      : null;
  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      if (widget.profile == null) {
        await widget.controller.register(
          businessName: _business.text.trim(),
          businessType: _businessType.text.trim(),
          contactName: _contact.text.trim(),
        );
      } else {
        await widget.controller.correctProfile(
          businessName: _business.text.trim(),
          businessType: _businessType.text.trim(),
          contactName: _contact.text.trim(),
        );
      }
      if (widget.controller.state.status == OperationsStatus.ready) {
        await widget.onSaved?.call();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

final class _RiderRegistrationCard extends StatefulWidget {
  const _RiderRegistrationCard({
    required this.controller,
    required this.provider,
    this.profile,
    this.onSubmitted,
  });

  final RiderOperationsController controller;
  final RiderOnboardingProvider? provider;
  final RiderProfile? profile;
  final VoidCallback? onSubmitted;

  @override
  State<_RiderRegistrationCard> createState() => _RiderRegistrationCardState();
}

class _RiderRegistrationCardState extends State<_RiderRegistrationCard> {
  final _form = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _vehicleNumber = TextEditingController();
  final _zones = TextEditingController();
  String _vehicleType = 'MOTORBIKE';
  bool _dutyLocationConsent = false;
  bool _busy = false;
  String? _message;
  int _uploadedDocuments = 0;

  Future<void>? _documentReset;
  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    if (profile != null) {
      _fullName.text = profile.fullName;
      _vehicleNumber.text = profile.vehicleNumber;
      _zones.text = profile.zones.join(', ');
      _vehicleType =
          const {
            'BICYCLE',
            'MOTORBIKE',
            'CAR',
            'VAN',
          }.contains(profile.vehicleType)
          ? profile.vehicleType
          : 'MOTORBIKE';
    }
  }

  Future<void> _prepareDocuments() {
    final provider = widget.provider;
    if (widget.profile == null || provider is! OnboardingDocumentReset) {
      return Future.value();
    }
    return _documentReset ??= (provider as OnboardingDocumentReset)
        .resetDocuments(
          reviewKey: 'rider:${widget.profile!.id}:${widget.profile!.revision}',
        );
  }

  @override
  void dispose() {
    _fullName.dispose();
    _vehicleNumber.dispose();
    _zones.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Planext4uPageLead(
          title: 'Rider onboarding',
          description:
              'Add your delivery details, then verify your documents and bank account.',
          icon: Icons.two_wheeler_outlined,
        ),
        const SizedBox(height: Planext4uSpacing.x4),
        if (widget.profile?.reviewReason.isNotEmpty == true)
          Text('Review feedback: ${widget.profile!.reviewReason}'),
        if (!_bankProviderAvailable(widget.provider))
          const _OnboardingProviderUnavailable(
            key: ValueKey('rider-register-provider-unavailable'),
            capability: 'Bank verification',
          ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(_message!),
              ),
            ),
          ),
        Planext4uSectionCard(
          title: 'Delivery details',
          child: Column(
            children: [
              TextFormField(
                key: const ValueKey('rider-registration-name'),
                controller: _fullName,
                enabled: !_busy,
                maxLength: 120,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (value) {
                  final length = value?.trim().length ?? 0;
                  return length < 2 ? 'Enter your full name.' : null;
                },
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              DropdownButtonFormField<String>(
                key: const ValueKey('rider-registration-vehicle-type'),
                initialValue: _vehicleType,
                decoration: const InputDecoration(labelText: 'Vehicle type'),
                items: const [
                  DropdownMenuItem(value: 'BICYCLE', child: Text('Bicycle')),
                  DropdownMenuItem(
                    value: 'MOTORBIKE',
                    child: Text('Motorbike'),
                  ),
                  DropdownMenuItem(value: 'CAR', child: Text('Car')),
                  DropdownMenuItem(value: 'VAN', child: Text('Van')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _vehicleType = value);
                      },
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              TextFormField(
                key: const ValueKey('rider-registration-vehicle-number'),
                controller: _vehicleNumber,
                enabled: !_busy,
                maxLength: 20,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Vehicle number'),
                validator: (value) =>
                    !RegExp(
                      r'^[A-Za-z0-9 -]{4,20}$',
                    ).hasMatch(value?.trim() ?? '')
                    ? 'Enter a valid vehicle number.'
                    : null,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              TextFormField(
                key: const ValueKey('rider-registration-zones'),
                controller: _zones,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Service postal codes',
                  helperText: 'Comma-separated, 4–10 digits each.',
                ),
                validator: (value) {
                  final zones = _normalizedZones(value);
                  return zones.isEmpty ||
                          zones.any(
                            (zone) => !RegExp(r'^[0-9]{4,10}$').hasMatch(zone),
                          )
                      ? 'Enter valid service postal codes.'
                      : null;
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x4),
        Planext4uSectionCard(
          title: 'Location during duty',
          child: CheckboxListTile(
            key: const ValueKey('rider-duty-location-consent'),
            contentPadding: EdgeInsets.zero,
            value: _dutyLocationConsent,
            onChanged: _busy
                ? null
                : (value) =>
                      setState(() => _dutyLocationConsent = value ?? false),
            title: const Text(
              'I agree to share location only while I am on duty.',
            ),
            subtitle: const Text(
              'Duty cannot start without this consent. Location stops when duty ends.',
            ),
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x4),
        if (widget.provider is RiderDocumentCollectionProvider)
          OutlinedButton.icon(
            key: const ValueKey('rider-upload-documents'),
            onPressed: _busy ? null : _collectDocuments,
            icon: const Icon(Icons.upload_file),
            label: Text(
              _uploadedDocuments == 0
                  ? 'Upload private KYC documents'
                  : '$_uploadedDocuments documents uploaded',
            ),
          ),
        FilledButton.icon(
          key: const ValueKey('rider-submit-registration'),
          onPressed: !_bankProviderAvailable(widget.provider) || _busy
              ? null
              : _submit,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.verified_user_outlined),
          label: const Text('Verify and submit'),
        ),
      ],
    ),
  );

  Future<void> _collectDocuments() async {
    final provider = widget.provider;
    if (provider is! RiderDocumentCollectionProvider || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _prepareDocuments();
      final documents = await (provider as RiderDocumentCollectionProvider)
          .collectDocuments(vehicleType: _vehicleType);
      if (mounted) {
        setState(() {
          _uploadedDocuments = documents.length;
          _message =
              'Private documents uploaded. Bank verification is still required before registration.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Private document upload was not completed. Retry to resume.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (!_dutyLocationConsent) {
      setState(() {
        _message = 'Duty-location consent is required before registration.';
      });
      return;
    }
    final provider = widget.provider;
    if (provider == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _prepareDocuments();
      final evidence = provider is NamedRiderOnboardingProvider
          ? await (provider as NamedRiderOnboardingProvider)
                .collectEvidenceForPerson(
                  vehicleType: _vehicleType,
                  holderName: _fullName.text.trim(),
                )
          : await provider.collectEvidence(vehicleType: _vehicleType);
      final draft = RiderRegistrationDraft(
        fullName: _fullName.text,
        vehicleType: _vehicleType,
        vehicleNumber: _vehicleNumber.text,
        documents: evidence.documents,
        bankReference: evidence.bankReference,
        zones: _normalizedZones(_zones.text),
        dutyLocationConsent: _dutyLocationConsent,
      );
      if (widget.profile == null) {
        await widget.controller.register(draft);
      } else {
        await widget.controller.resubmit(draft);
      }
      if (mounted &&
          widget.controller.state.status != OperationsStatus.failure &&
          widget.controller.state.status != OperationsStatus.offline) {
        widget.onSubmitted?.call();
      }
      if (!mounted) return;
      if (widget.controller.state.status != OperationsStatus.ready) {
        _message = 'Registration was not accepted. Review and try again.';
      }
    } catch (_) {
      if (!mounted) return;
      _message =
          'We couldn’t complete this verification step. Please try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static List<String> _normalizedZones(String? value) => (value ?? '')
      .split(',')
      .map((zone) => zone.trim())
      .where((zone) => zone.isNotEmpty)
      .toSet()
      .toList(growable: false);
}

final class RiderOperationsView extends StatefulWidget {
  const RiderOperationsView({
    required this.controller,
    required this.destination,
    this.onboardingProvider,
    this.onNavigate,
    this.onCapturePhoto,
    this.onCaptureSignature,
    this.identityProfileController,
    this.sessionManagementController,
    this.notificationPreferencesController,
    this.supportController,
    this.appearancePreferencesController,
    this.accountPrivacyController,
    super.key,
  });
  final RiderOperationsController controller;
  final RoleDestination destination;
  final RiderOnboardingProvider? onboardingProvider;
  final RiderNavigationAction? onNavigate;
  final RiderEvidenceCapture? onCapturePhoto;
  final RiderSignatureEvidenceUpload? onCaptureSignature;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final AccountPrivacyController? accountPrivacyController;

  @override
  State<RiderOperationsView> createState() => _RiderOperationsViewState();
}

class _RiderOperationsViewState extends State<RiderOperationsView> {
  bool _editingOnboarding = false;
  _RiderTaskView? _taskView;
  Timer? _offerTimer;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.state.status == OperationsStatus.idle) {
      unawaited(widget.controller.load());
    }
    _loadDestination();
    _scheduleOfferTick();
  }

  @override
  void didUpdateWidget(RiderOperationsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _taskView = null;
      if (widget.controller.state.status == OperationsStatus.idle) {
        unawaited(widget.controller.load());
      }
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.destination.id != widget.destination.id) {
      _loadDestination();
      _scheduleOfferTick();
    }
  }

  void _loadDestination() {
    if (widget.destination.id == 'assignments') {
      unawaited(widget.controller.refreshTasks());
    } else if (widget.destination.id == 'earnings') {
      unawaited(widget.controller.loadSettlements());
    }
  }

  @override
  void dispose() {
    _offerTimer?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _scheduleOfferTick();
  }

  _RiderTaskView _selectedTaskView(RiderOperationsState state) {
    if (_taskView case final selected?) return selected;
    if (state.offers.isNotEmpty) return _RiderTaskView.offers;
    if (state.tasks.any((task) => !task.isTerminal)) {
      return _RiderTaskView.active;
    }
    return state.tasks.isEmpty ? _RiderTaskView.offers : _RiderTaskView.history;
  }

  void _scheduleOfferTick() {
    _offerTimer?.cancel();
    final controller = widget.controller;
    final state = controller.state;
    if (widget.destination.id != 'assignments' ||
        _selectedTaskView(state) != _RiderTaskView.offers) {
      return;
    }
    Duration? next;
    for (final offer in state.offers) {
      final remaining = controller.offerRemaining(offer);
      if (remaining == Duration.zero) continue;
      final partialSecond =
          remaining.inMicroseconds % Duration.microsecondsPerSecond;
      final tick = partialSecond == 0
          ? const Duration(seconds: 1)
          : Duration(microseconds: partialSecond);
      if (next == null || tick < next) next = tick;
    }
    if (next != null) _offerTimer = Timer(next, _changed);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final privacy = widget.accountPrivacyController;
    final privacyEntry = widget.destination.id == 'profile' && privacy != null
        ? AccountPrivacyEntry(
            key: const ValueKey('rider-account-privacy'),
            controller: privacy,
          )
        : null;
    if (widget.destination.id != 'emergency' &&
        state.status == OperationsStatus.loading &&
        state.profile == null) {
      return _workspaceStateWithPrivacy(
        const Planext4uStatePanel(
          state: Planext4uViewState.loading,
          title: 'Loading rider workspace',
          message: 'Restoring your duty and delivery tasks.',
        ),
        privacyEntry,
      );
    }
    if (widget.destination.id != 'emergency' &&
        state.profile == null &&
        state.status == OperationsStatus.offline) {
      return _workspaceStateWithPrivacy(
        Planext4uStatePanel(
          state: Planext4uViewState.offline,
          title: 'Rider workspace is offline',
          message: 'Reconnect before starting a new duty session.',
          actionLabel: 'Try again',
          onAction: widget.controller.load,
        ),
        privacyEntry,
      );
    }
    if (widget.destination.id != 'emergency' &&
        state.profile == null &&
        state.status == OperationsStatus.failure) {
      return _workspaceStateWithPrivacy(
        Planext4uStatePanel(
          state: Planext4uViewState.error,
          title: 'Rider workspace unavailable',
          message:
              'We couldn’t confirm your duty status. Refresh before continuing.',
          actionLabel: 'Try again',
          onAction: widget.controller.load,
        ),
        privacyEntry,
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        key: ValueKey('rider-${widget.destination.id}-view'),
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        physics: widget.destination.id == 'assignments'
            ? const AlwaysScrollableScrollPhysics()
            : null,
        children: [
          ?privacyEntry,
          if (state.message != null)
            MaterialBanner(
              content: Text(state.message!),
              actions: [
                TextButton(
                  onPressed: widget.controller.clearMessage,
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          switch (widget.destination.id) {
            'duty' => _duty(state),
            'assignments' => _assignments(state),
            'earnings' => _SettlementView(
              ledger: state.ledger,
              payouts: state.payouts,
              onRequestPayout: widget.controller.requestPayout,
            ),
            'emergency' => _emergency(state),
            'profile' => _profile(state),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }

  Future<void> _refresh() => switch (widget.destination.id) {
    'assignments' => widget.controller.refreshTasks(),
    'earnings' => widget.controller.loadSettlements(),
    'emergency' when widget.controller.state.emergencyIncident != null =>
      widget.controller.refreshEmergencyIncident(),
    _ => widget.controller.load(),
  };

  Widget _duty(RiderOperationsState state) {
    final profile = state.profile;
    if (profile == null ||
        _editingOnboarding ||
        profile.status == 'SUSPENDED') {
      return _RiderRegistrationCard(
        controller: widget.controller,
        provider: widget.onboardingProvider,
        profile: profile,
        onSubmitted: () => setState(() => _editingOnboarding = false),
      );
    }
    if (profile.status != 'APPROVED') {
      return Column(
        children: [
          Planext4uStatePanel(
            state: Planext4uViewState.empty,
            title: 'Verification in progress',
            message:
                '${profile.status.replaceAll('_', ' ')} • ${profile.vehicleNumber}\n'
                'You can start duty after KYC and bank approval.',
            actionLabel: 'Refresh',
            onAction: widget.controller.load,
          ),
          OutlinedButton(
            onPressed: () => setState(() => _editingOnboarding = true),
            child: const Text('Update application'),
          ),
        ],
      );
    }
    final active = {'ACTIVE', 'ONLINE'}.contains(state.duty?.status);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final background = active ? colors.primary : colors.surface;
    final foreground = active ? colors.onPrimary : colors.onSurface;
    final indicator = active
        ? foreground.withValues(alpha: .15)
        : colors.primaryContainer;
    final openTasks = RoleWorkspaceNavigation.action(context, 'assignments');
    final activeJobs = state.tasks.where((task) => !task.isTerminal).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Planext4uRadii.hero),
            side: BorderSide(
              color: active ? background : colors.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Planext4uSpacing.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          active ? 'You’re on duty' : 'You’re off duty',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Planext4uSpacing.x3),
                    Planext4uIconTile(
                      active
                          ? Icons.sensors_rounded
                          : Icons.two_wheeler_rounded,
                      size: 52,
                      background: indicator,
                      foreground: active
                          ? foreground
                          : colors.onPrimaryContainer,
                    ),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Text(
                  active
                      ? 'Zone ${state.duty!.zoneId} • ${state.duty!.activeTasks} active tasks'
                      : 'Go online to receive delivery requests.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: active ? foreground : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Divider(color: foreground.withValues(alpha: .16)),
                const SizedBox(height: Planext4uSpacing.x3),
                FilledButton.icon(
                  key: const ValueKey('rider-duty-toggle'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 54),
                    backgroundColor: active ? foreground : colors.primary,
                    foregroundColor: active ? background : colors.onPrimary,
                    disabledBackgroundColor: active
                        ? indicator
                        : colors.surfaceContainerLow,
                    disabledForegroundColor: active
                        ? foreground
                        : colors.onSurfaceVariant,
                  ),
                  onPressed: state.status == OperationsStatus.submitting
                      ? null
                      : active
                      ? widget.controller.endDuty
                      : widget.controller.startDuty,
                  icon: Icon(
                    active ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(active ? 'End duty' : 'Start duty'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x4),
        Semantics(liveRegion: true, child: _locationReadiness(state, active)),
        const SizedBox(height: Planext4uSpacing.x5),
        const Planext4uSectionHeader(title: 'Shift tools'),
        const SizedBox(height: Planext4uSpacing.x2),
        if (openTasks != null) ...[
          Planext4uActionTile(
            key: const ValueKey('rider-duty-tasks'),
            icon: Icons.route_outlined,
            title: 'Delivery tasks',
            detail: activeJobs > 0
                ? '$activeJobs active ${activeJobs == 1 ? 'delivery' : 'deliveries'}'
                : 'Review offers, active jobs and history',
            prominent: activeJobs > 0,
            onTap: () {
              if (activeJobs > 0) {
                setState(() => _taskView = _RiderTaskView.active);
              }
              openTasks();
            },
          ),
        ],
      ],
    );
  }

  Widget _locationReadiness(RiderOperationsState state, bool active) {
    final checkStatus = TextButton(
      onPressed:
          state.status == OperationsStatus.loading ||
              state.status == OperationsStatus.submitting
          ? null
          : widget.controller.load,
      child: Text(Planext4uLocalizations.of(context).checkStatus),
    );
    final issue = switch (state.locationStatus) {
      RiderLocationStatus.serviceDisabled => (
        'Location services are off',
        'Enable device location services to share location during duty.',
      ),
      RiderLocationStatus.permissionDenied => (
        'Location permission denied',
        'Allow location while on duty, then try again.',
      ),
      RiderLocationStatus.permissionPermanentlyDenied => (
        'Location permission blocked',
        'Open app settings and allow location for duty.',
      ),
      RiderLocationStatus.unavailable => (
        'Location tracking unavailable',
        active
            ? 'Location is not being shared. Check your status to try again, or end duty.'
            : 'Location tracking is unavailable on this device. Contact support before starting duty.',
      ),
      _ => null,
    };
    if (issue != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(Planext4uSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_off_outlined),
                  const SizedBox(width: Planext4uSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          issue.$1,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: Planext4uSpacing.x2),
                        Text(issue.$2),
                      ],
                    ),
                  ),
                ],
              ),
              if (active ||
                  state.locationStatus != RiderLocationStatus.unavailable) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                Wrap(
                  spacing: Planext4uSpacing.x2,
                  runSpacing: Planext4uSpacing.x2,
                  children: [
                    if (state.locationStatus != RiderLocationStatus.unavailable)
                      OutlinedButton(
                        onPressed: widget.controller.openLocationSettings,
                        child: const Text('Open settings'),
                      ),
                    if (active) checkStatus,
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }
    final tracking = state.locationStatus == RiderLocationStatus.tracking;
    if (active && !tracking) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(Planext4uSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Location sharing is paused',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              const Text('Check your duty status before sharing again.'),
              checkStatus,
            ],
          ),
        ),
      );
    }
    return Planext4uSectionCard(
      icon: tracking ? Icons.location_searching : Icons.location_on_outlined,
      title: tracking ? 'Location tracking active' : 'Location sharing is off',
      child: Text(
        tracking
            ? 'Updates stop automatically when duty ends.'
            : 'Location is shared only while you’re on duty.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }

  Widget _assignments(RiderOperationsState state) {
    final strings = Planext4uLocalizations.of(context);
    final pickupBusy =
        state.status == OperationsStatus.loading ||
        state.status == OperationsStatus.submitting;
    final activeTasks = state.tasks
        .where((task) => !task.isTerminal)
        .toList(growable: false);
    final history = state.tasks
        .where((task) => task.isTerminal)
        .toList(growable: false);
    final effectiveView = _selectedTaskView(state);
    final tasks = switch (effectiveView) {
      _RiderTaskView.offers => state.offers,
      _RiderTaskView.active => activeTasks,
      _RiderTaskView.history => history,
    };
    final onDuty = {'ACTIVE', 'ONLINE'}.contains(state.duty?.status);
    final openDuty = effectiveView == _RiderTaskView.offers && !onDuty
        ? RoleWorkspaceNavigation.action(context, 'duty')
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.profile?.status == 'APPROVED' && state.duty != null) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              liveRegion: true,
              child: Planext4uStatusPill(
                label: onDuty ? 'On duty' : 'Off duty',
                tone: onDuty
                    ? Planext4uStatusTone.success
                    : Planext4uStatusTone.neutral,
              ),
            ),
          ),
          const SizedBox(height: Planext4uSpacing.x2),
        ],
        Planext4uSectionPicker<_RiderTaskView>(
          choices: const [
            (
              value: _RiderTaskView.offers,
              label: 'Offers',
              icon: Icons.sensors_outlined,
            ),
            (
              value: _RiderTaskView.active,
              label: 'Active jobs',
              icon: Icons.route_outlined,
            ),
            (
              value: _RiderTaskView.history,
              label: 'History',
              icon: Icons.history_rounded,
            ),
          ],
          selected: effectiveView,
          onChanged: (value) {
            setState(() => _taskView = value);
            _scheduleOfferTick();
          },
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        if (state.pendingCommands > 0)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      strings.riderPickupRecoveryTitle(state.pendingCommands),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Text(strings.riderPickupRecoveryHint),
                  TextButton.icon(
                    key: const ValueKey('retry-rider-pickup'),
                    onPressed: pickupBusy
                        ? null
                        : widget.controller.recoverOffline,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      strings.retryRiderPickup(state.pendingCommands),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!state.completionRecoveryReady ||
            state.pendingCompletionTaskIds.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      state.completionRecoveryReady
                          ? 'Delivery confirmation pending'
                          : pickupBusy
                          ? 'Checking saved delivery confirmations'
                          : 'Saved delivery confirmations unavailable',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const Text(
                    'Check the result before submitting evidence again.',
                  ),
                  TextButton.icon(
                    key: const ValueKey('check-delivery-confirmation'),
                    onPressed: pickupBusy
                        ? null
                        : widget.controller.recoverCompletions,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Check delivery status'),
                  ),
                ],
              ),
            ),
          ),
        if (tasks.isEmpty)
          Planext4uStatePanel(
            state: state.status == OperationsStatus.loading
                ? Planext4uViewState.loading
                : Planext4uViewState.empty,
            emptyIcon: switch (effectiveView) {
              _RiderTaskView.offers => Icons.sensors_outlined,
              _RiderTaskView.active => Icons.route_outlined,
              _RiderTaskView.history => Icons.history_rounded,
            },
            title: state.status == OperationsStatus.loading
                ? 'Checking delivery tasks'
                : switch (effectiveView) {
                    _RiderTaskView.offers => 'No delivery offers',
                    _RiderTaskView.active => 'No active jobs',
                    _RiderTaskView.history => 'No delivery history',
                  },
            message: switch (effectiveView) {
              _RiderTaskView.offers =>
                onDuty
                    ? 'Keep location sharing on to receive nearby offers.'
                    : 'New offers appear here while you’re on duty.',
              _RiderTaskView.active =>
                'Accepted jobs show your pickup and drop-off stops.',
              _RiderTaskView.history =>
                'Completed and closed assignments will appear here.',
            },
            actionLabel: openDuty == null ? null : 'Go to duty',
            onAction: openDuty,
          )
        else
          for (final task in tasks)
            _RiderTaskCard(
              key: effectiveView == _RiderTaskView.offers
                  ? ValueKey((widget.controller, task.id, task.revision))
                  : null,
              controller: widget.controller,
              task: task,
              offer: effectiveView == _RiderTaskView.offers,
              historical: effectiveView == _RiderTaskView.history,
              pickupPending: state.pendingPickupTaskIds.contains(task.id),
              completionPending: state.pendingCompletionTaskIds.contains(
                task.id,
              ),
              completionRetryable: state.retryableCompletionTaskIds.contains(
                task.id,
              ),
              completionRecoveryReady: state.completionRecoveryReady,
              onNavigate: widget.onNavigate,
              onCapturePhoto: widget.onCapturePhoto,
              onCaptureSignature: widget.onCaptureSignature,
            ),
      ],
    );
  }

  Widget _emergency(RiderOperationsState state) {
    final colors = Theme.of(context).colorScheme;
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.emergency;
    final submitting = state.status == OperationsStatus.submitting;
    final activeTask = state.tasks
        .where((task) => !task.isTerminal)
        .firstOrNull;
    final incident = state.emergencyIncident;
    final onDuty =
        state.profile?.status == 'APPROVED' &&
        state.duty != null &&
        const {'ACTIVE', 'ONLINE'}.contains(state.duty!.status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Planext4uPageLead(
          title: copy(EmergencyText.safetyCentre),
          icon: Icons.health_and_safety_outlined,
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        const EmergencyServicesNotice(),
        const SizedBox(height: Planext4uSpacing.x3),
        if (incident == null && !onDuty)
          Planext4uStatePanel(
            state: Planext4uViewState.permissionDenied,
            title: copy(EmergencyText.dutyNeeded),
            message: copy(EmergencyText.dutyRequired),
            actionLabel: state.profile == null
                ? copy(EmergencyText.refresh)
                : null,
            onAction:
                state.profile == null &&
                    !submitting &&
                    state.status != OperationsStatus.loading
                ? widget.controller.load
                : null,
          )
        else if (incident == null) ...[
          FilledButton.icon(
            key: const ValueKey('create-rider-emergency'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: state.status == OperationsStatus.submitting
                ? null
                : _openEmergencyDialog,
            icon: const Icon(Icons.sos),
            label: Text(copy(EmergencyText.request)),
          ),
          const SizedBox(height: Planext4uSpacing.x2),
          Text(
            copy(EmergencyText.riderRequirements),
            textAlign: TextAlign.center,
          ),
        ] else
          Card(
            key: ValueKey('rider-emergency-${incident.id}'),
            child: Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.emergency_outlined),
                      const SizedBox(width: Planext4uSpacing.x2),
                      Expanded(
                        child: Text(
                          copy(
                            incident.status == 'RESOLVED'
                                ? EmergencyText.resolved
                                : EmergencyText.incidentActive,
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Planext4uStatusPill(
                        label: strings.emergencyStatus(incident.status),
                        tone: incident.status == 'RESOLVED'
                            ? Planext4uStatusTone.neutral
                            : Planext4uStatusTone.danger,
                      ),
                    ],
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  Text('Reference ${incident.id}'),
                  if (incident.escalationLevel > 0)
                    Text(
                      copy(
                        EmergencyText.escalation,
                        value: '${incident.escalationLevel}',
                      ),
                    ),
                  Text(
                    copy(
                      EmergencyText.responseTarget,
                      value: formatIndiaTime(context, incident.slaDeadline),
                    ),
                  ),
                  Text(
                    copy(
                      incident.assignedResponder.isEmpty
                          ? EmergencyText.waitingResponder
                          : EmergencyText.assignedResponder,
                    ),
                  ),
                  const SizedBox(height: Planext4uSpacing.x3),
                  Wrap(
                    spacing: Planext4uSpacing.x2,
                    runSpacing: Planext4uSpacing.x2,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('refresh-rider-emergency'),
                        onPressed: submitting
                            ? null
                            : widget.controller.refreshEmergencyIncident,
                        icon: const Icon(Icons.refresh),
                        label: Text(copy(EmergencyText.refresh)),
                      ),
                      if (incident.status != 'RESOLVED')
                        OutlinedButton.icon(
                          key: const ValueKey(
                            'toggle-rider-emergency-location',
                          ),
                          onPressed: submitting
                              ? null
                              : () => widget.controller
                                    .setEmergencyLocationConsent(
                                      !incident.locationConsent,
                                    ),
                          icon: Icon(
                            incident.locationConsent
                                ? Icons.location_off_outlined
                                : Icons.my_location,
                          ),
                          label: Text(
                            copy(
                              incident.locationConsent
                                  ? EmergencyText.stopSharing
                                  : EmergencyText.consent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (activeTask != null) ...[
          const SizedBox(height: Planext4uSpacing.x3),
          OutlinedButton.icon(
            key: const ValueKey('rider-active-task-chat'),
            onPressed: () => _openTaskChat(activeTask),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Open delivery chat'),
          ),
        ],
        const ListTile(
          leading: Icon(Icons.shield_outlined),
          title: Text('Privacy protected'),
          subtitle: Text(
            'Delivery chat helps you contact the customer while protecting personal contact details.',
          ),
        ),
      ],
    );
  }

  Future<void> _openEmergencyDialog() async {
    final owner = widget.controller;
    final dutyId = owner.state.duty?.id;
    if (dutyId == null) return;
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.emergency;
    var description = copy(EmergencyText.riderDefault);
    var category = 'SAFETY';
    var consent = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(copy(EmergencyText.confirmTitle)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(copy(EmergencyText.publicGuidance)),
                const SizedBox(height: Planext4uSpacing.x3),
                DropdownButtonFormField<String>(
                  key: const ValueKey('rider-emergency-category'),
                  initialValue: category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: copy(EmergencyText.assistanceType),
                  ),
                  items: [
                    for (final category in [
                      'SAFETY',
                      'ACCIDENT',
                      'MEDICAL',
                      'FIRE',
                      'OTHER',
                    ])
                      DropdownMenuItem(
                        value: category,
                        child: Text(strings.emergencyCategory(category)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => category = value);
                  },
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextFormField(
                  key: const ValueKey('rider-emergency-description'),
                  initialValue: description,
                  maxLength: 2000,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: copy(EmergencyText.description),
                    errorText: isEmergencyDescriptionValid(description)
                        ? null
                        : copy(EmergencyText.descriptionInvalid),
                    errorMaxLines: 5,
                  ),
                  onChanged: (value) =>
                      setDialogState(() => description = value),
                ),
                CheckboxListTile(
                  key: const ValueKey('rider-emergency-consent'),
                  contentPadding: EdgeInsets.zero,
                  value: consent,
                  onChanged: (value) =>
                      setDialogState(() => consent = value ?? false),
                  title: Text(copy(EmergencyText.consent)),
                  subtitle: Text(copy(EmergencyText.locationUse)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('confirm-rider-emergency'),
              onPressed: consent && isEmergencyDescriptionValid(description)
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: Text(copy(EmergencyText.confirmAction)),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true &&
        mounted &&
        identical(widget.controller, owner) &&
        widget.destination.id == 'emergency' &&
        owner.state.duty?.id == dutyId &&
        ModalRoute.of(context)?.isCurrent != false) {
      await owner.createEmergencyIncident(
        category: category,
        description: description,
        locationConsent: consent,
      );
    }
  }

  Future<void> _openTaskChat(RiderTask task) async {
    final owner = widget.controller;
    if (task.shipmentId.isNotEmpty) {
      await _showRiderShipmentChat(
        context,
        task,
        owner,
        () => mounted && identical(widget.controller, owner),
      );
      return;
    }
    await owner.openChat(task.orderId);
    if (!mounted || !identical(widget.controller, owner)) return;
    if (owner.state.conversation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Safe chat is unavailable for this task.'),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderChatScreen(controller: owner),
      ),
    );
  }

  Widget _profile(RiderOperationsState state) {
    final profile = state.profile;
    if (profile == null) {
      return Column(children: [const FranchiseBankEntry(), _duty(state)]);
    }
    final completed = state.tasks.where((task) => task.isTerminal).length;
    final active = state.tasks.length - completed;
    final availableEarnings = state.ledger.fold<int>(
      0,
      (total, entry) => total + entry.net.amountMinor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FranchiseBankEntry(),
        Align(
          child: CircleAvatar(
            radius: 36,
            child: Text(profile.fullName[0].toUpperCase()),
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        Text(
          profile.fullName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          '${profile.status} • ${profile.vehicleNumber}',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Planext4uSpacing.x4),
        Planext4uSectionCard(
          title: 'Performance snapshot',
          subtitle: 'Calculated from the assignments available to this app.',
          child: Wrap(
            spacing: Planext4uSpacing.x4,
            runSpacing: Planext4uSpacing.x3,
            children: [
              _RiderMetric(label: 'Active', value: '$active'),
              _RiderMetric(label: 'Completed', value: '$completed'),
              _RiderMetric(
                label: 'Ledger net',
                value: CatalogMoney(
                  amountMinor: availableEarnings,
                  currency: state.ledger.firstOrNull?.net.currency ?? 'INR',
                ).display(),
              ),
            ],
          ),
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        ListTile(
          leading: const Icon(Icons.account_balance_outlined),
          title: const Text('Bank verification'),
          subtitle: Text(profile.bankStatus),
        ),
        ListTile(
          leading: const Icon(Icons.map_outlined),
          title: const Text('Service zones'),
          subtitle: Text(profile.zones.join(', ')),
        ),
        ListTile(
          leading: const Icon(Icons.fact_check_outlined),
          title: const Text('Attendance'),
          subtitle: Text(
            state.duty == null
                ? 'No active session'
                : 'Duty ${state.duty!.status} • last seen ${state.duty!.lastSeenAt.toLocal()}',
          ),
        ),
        if (widget.identityProfileController != null)
          ListTile(
            key: const ValueKey('rider-edit-identity-profile'),
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('Personal profile'),
            subtitle: const Text(
              'Edit your display name, language and time zone',
            ),
            onTap: () => _openIdentityProfile(
              context,
              widget.identityProfileController!,
            ),
          ),
        ListTile(
          key: const ValueKey('rider-support'),
          leading: const Icon(Icons.support_agent),
          title: const Text('Rider support'),
          subtitle: const Text(
            'Deliveries, proof of delivery, attendance, safety and payout help',
          ),
          onTap: widget.supportController == null
              ? null
              : () => _openSupport(context, widget.supportController!),
        ),
        if (widget.notificationPreferencesController != null)
          ListTile(
            key: const ValueKey('rider-notification-preferences'),
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notification preferences'),
            subtitle: const Text(
              'Choose channels for assignments, payouts and offers',
            ),
            onTap: () => _openNotificationPreferences(
              context,
              widget.notificationPreferencesController!,
            ),
          ),
        if (widget.appearancePreferencesController != null)
          ListTile(
            key: const ValueKey('rider-appearance-preferences'),
            leading: const Icon(Icons.contrast_outlined),
            title: const Text('Appearance and accessibility'),
            subtitle: const Text(
              'Language, theme, text size, motion and data usage',
            ),
            onTap: () => _openAppearancePreferences(
              context,
              widget.appearancePreferencesController!,
            ),
          ),
        if (widget.sessionManagementController != null)
          ListTile(
            key: const ValueKey('rider-signed-in-devices'),
            leading: const Icon(Icons.devices_outlined),
            title: const Text('Signed-in devices'),
            subtitle: const Text(
              'Review account sessions and sign out another device',
            ),
            onTap: () => _openSessionManagement(
              context,
              widget.sessionManagementController!,
            ),
          ),
      ],
    );
  }
}

Future<void> _openSessionManagement(
  BuildContext context,
  IdentitySessionManagementController controller,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => IdentitySessionManagementScreen(controller: controller),
  ),
);

Future<void> _openIdentityProfile(
  BuildContext context,
  IdentityProfileController controller,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => IdentityProfileScreen(controller: controller),
  ),
);

Future<void> _openNotificationPreferences(
  BuildContext context,
  NotificationPreferencesController controller,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => NotificationPreferencesScreen(controller: controller),
  ),
);

Future<void> _openSupport(BuildContext context, SupportController controller) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SupportScreen(controller: controller),
      ),
    );

Future<void> _openAppearancePreferences(
  BuildContext context,
  AppearancePreferencesController controller,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => AppearancePreferencesScreen(controller: controller),
  ),
);

Widget _workspaceStateWithPrivacy(Widget panel, AccountPrivacyEntry? entry) =>
    entry == null
    ? panel
    : ListView(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [entry, panel],
      );

final class _RiderTaskCard extends StatelessWidget {
  const _RiderTaskCard({
    required this.controller,
    required this.task,
    this.offer = false,
    this.historical = false,
    this.pickupPending = false,
    this.completionPending = false,
    this.completionRetryable = false,
    this.completionRecoveryReady = true,
    this.onNavigate,
    this.onCapturePhoto,
    this.onCaptureSignature,
    super.key,
  });
  final RiderOperationsController controller;
  final RiderTask task;
  final bool offer;
  final bool historical;
  final bool pickupPending;
  final bool completionPending;
  final bool completionRetryable;
  final bool completionRecoveryReady;
  final RiderNavigationAction? onNavigate;
  final RiderEvidenceCapture? onCapturePhoto;
  final RiderSignatureEvidenceUpload? onCaptureSignature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = controller.offerRemaining(task);
    final seconds = (duration.inMicroseconds / Duration.microsecondsPerSecond)
        .ceil();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Planext4uIconTile(
                offer ? Icons.timer_outlined : Icons.route_outlined,
                size: 36,
              ),
              title: Text(
                '${_operationStatus(task.orderType)} · ${_operationStatus(task.status)}',
              ),
              subtitle: Wrap(
                spacing: Planext4uSpacing.x2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    task.earning.display(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.primary,
                      fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
                    ),
                  ),
                  Text('${(task.distanceMeters / 1000).toStringAsFixed(1)} km'),
                ],
              ),
              trailing: offer && seconds > 0
                  ? Semantics(
                      label: seconds == 1
                          ? '1 second remaining'
                          : '$seconds seconds remaining',
                      excludeSemantics: true,
                      child: Planext4uStatusPill(
                        label: '${seconds}s',
                        tone: seconds <= 10
                            ? Planext4uStatusTone.warning
                            : Planext4uStatusTone.info,
                      ),
                    )
                  : null,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(Planext4uRadii.control),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Planext4uSpacing.x3,
                  vertical: Planext4uSpacing.x1,
                ),
                child: Column(
                  children: [
                    _RiderRouteStop(
                      icon: Icons.storefront_outlined,
                      label: 'Pickup',
                      value: task.pickupLabel,
                      active:
                          !offer &&
                          task.allowedActions.contains('NAVIGATE_PICKUP'),
                    ),
                    const Divider(height: 1),
                    _RiderRouteStop(
                      icon: Icons.location_on_outlined,
                      label: 'Drop-off',
                      value: task.dropoffLabel,
                      active:
                          !offer &&
                          task.allowedActions.contains('NAVIGATE_DROPOFF'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x2),
            if (offer && seconds == 0)
              const Padding(
                padding: EdgeInsets.only(bottom: Planext4uSpacing.x2),
                child: Text('Offer expired'),
              ),
            if (pickupPending && !offer && !historical)
              Padding(
                padding: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
                child: Semantics(
                  container: true,
                  child: Text(
                    Planext4uLocalizations.of(context).riderPickupPending,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              ),
            if (completionPending && !historical)
              Padding(
                padding: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
                child: Text(
                  completionRetryable
                      ? 'Evidence can be re-entered for this delivery.'
                      : 'Awaiting confirmation for this delivery.',
                ),
              ),
            if ((task.codAmount?.amountMinor ?? 0) > 0 &&
                !historical &&
                !completionPending)
              Padding(
                padding: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Planext4uRadii.control),
                  ),
                  tileColor: Theme.of(context).colorScheme.tertiaryContainer,
                  leading: const Icon(Icons.payments_outlined),
                  title: Text('Cash to collect: ${task.codAmount!.display()}'),
                ),
              ),
            if (offer)
              Wrap(
                spacing: Planext4uSpacing.x2,
                runSpacing: Planext4uSpacing.x2,
                children: [
                  if (task.allowedActions.contains('ACCEPT'))
                    FilledButton(
                      key: ValueKey('accept-${task.id}'),
                      onPressed: controller.canRespondToOffer(task, 'ACCEPT')
                          ? () => controller.accept(task)
                          : null,
                      child: const Text('Accept delivery'),
                    ),
                  if (task.allowedActions.contains('DECLINE'))
                    OutlinedButton(
                      key: ValueKey('decline-${task.id}'),
                      onPressed: controller.canRespondToOffer(task, 'DECLINE')
                          ? () => _decline(context)
                          : null,
                      child: const Text('Decline'),
                    ),
                ],
              )
            else if (!historical) ...[
              Wrap(
                spacing: Planext4uSpacing.x2,
                children: [
                  if (task.allowedActions.contains('NAVIGATE_PICKUP') ||
                      task.allowedActions.contains('NAVIGATE_DROPOFF'))
                    OutlinedButton.icon(
                      onPressed: () => _navigate(context),
                      icon: const Icon(Icons.navigation_outlined),
                      label: const Text('Navigate'),
                    ),
                  if (task.allowedActions.contains('MARK_PICKED_UP') &&
                      !pickupPending)
                    FilledButton(
                      key: ValueKey('pickup-${task.id}'),
                      onPressed: () => controller.pickup(task),
                      child: const Text('Picked up'),
                    ),
                  if (task.canCompleteDelivery &&
                      !pickupPending &&
                      completionRecoveryReady &&
                      (!completionPending || completionRetryable))
                    FilledButton(
                      key: ValueKey('complete-${task.id}'),
                      onPressed: () => _complete(context),
                      child: Text(
                        completionPending ? 'Re-enter evidence' : 'Capture POD',
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _chat(context),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Safe chat'),
                  ),
                ],
              ),
              if (task.podAssetId.isNotEmpty)
                const ListTile(
                  leading: Icon(Icons.verified_outlined),
                  title: Text('Delivery evidence verified'),
                  subtitle: Text(
                    'Blurred photo reference stored; raw image is not displayed.',
                  ),
                ),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  task.status == 'DELIVERED'
                      ? Icons.check_circle_outline
                      : Icons.history,
                ),
                title: Text(
                  task.status == 'DELIVERED'
                      ? 'Delivery completed'
                      : 'Assignment closed',
                ),
                subtitle: Text(
                  task.podAssetId.isEmpty
                      ? 'No proof reference is exposed on this record.'
                      : 'Delivery evidence verified',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _navigate(BuildContext context) async {
    if (onNavigate != null) {
      try {
        await onNavigate!(task);
        return;
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Navigation is unavailable right now. Your delivery details are still available.',
              ),
            ),
          );
        }
      }
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RiderNavigationView(task: task)),
    );
  }

  Future<void> _decline(BuildContext context) async {
    if (!controller.canRespondToOffer(task, 'DECLINE')) return;
    final note = TextEditingController();
    var reason = RiderOfferDeclineReason.tooFar;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final noteRequired = reason == RiderOfferDeclineReason.other;
          final ready = !noteRequired || note.text.trim().length >= 3;
          return AlertDialog(
            title: const Text('Decline delivery offer?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'This hides the offer for you. Other eligible riders can still accept it.',
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                DropdownButtonFormField<RiderOfferDeclineReason>(
                  key: const ValueKey('offer-decline-reason'),
                  initialValue: reason,
                  decoration: const InputDecoration(labelText: 'Reason'),
                  items: [
                    for (final value in RiderOfferDeclineReason.values)
                      DropdownMenuItem(value: value, child: Text(value.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => reason = value);
                  },
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextField(
                  key: const ValueKey('offer-decline-note'),
                  controller: note,
                  maxLength: 240,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: noteRequired
                        ? 'Note (required)'
                        : 'Note (optional)',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep offer'),
              ),
              FilledButton(
                key: const ValueKey('confirm-offer-decline'),
                onPressed: ready ? () => Navigator.pop(context, true) : null,
                child: const Text('Decline offer'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed == true &&
        context.mounted &&
        controller.canRespondToOffer(task, 'DECLINE')) {
      await controller.decline(task, reason: reason, note: note.text);
    }
    note.dispose();
  }

  Future<void> _complete(BuildContext context) async {
    final otp = TextEditingController();
    final signatureBoundary = GlobalKey();
    final signatureStrokes = <List<Offset>>[];
    String photoAssetId = '';
    String signatureAssetId = '';
    String? captureMessage;
    bool photoChecking = false;
    bool photoPending = false;
    bool attemptedPhoto = false;
    bool signatureUploading = false;
    bool cashCollected = false;
    final cashRequired = (task.codAmount?.amountMinor ?? 0) > 0;
    final requiresOtp = task.requiredEvidence.contains('OTP');
    final requiresPhoto = task.requiredEvidence.contains('PHOTO');
    final requiresSignature = task.requiredEvidence.contains('SIGNATURE');
    final savedPhoto = requiresPhoto
        ? controller.photoJournal?.read(task.id)
        : null;
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final otpValid =
              !requiresOtp || RegExp(r'^\d{4,8}$').hasMatch(otp.text);
          final ready =
              !photoChecking &&
              !photoPending &&
              (!cashRequired || cashCollected) &&
              otpValid &&
              (!requiresPhoto || photoAssetId.isNotEmpty) &&
              (!requiresSignature || signatureAssetId.isNotEmpty);
          return AlertDialog(
            title: const Text('Proof of delivery'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Required for this delivery: ${task.requiredEvidence.join(', ')}',
                  ),
                  if (cashRequired) ...[
                    const SizedBox(height: Planext4uSpacing.x3),
                    Text(
                      completionPending
                          ? 'Cash for this shipment: ${task.codAmount!.display()}'
                          : 'Cash to collect: ${task.codAmount!.display()}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (completionPending)
                      const Text(
                        'If you already received the cash, confirm it below without collecting it again.',
                      ),
                    CheckboxListTile(
                      key: const ValueKey('delivery-cash-collected'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'I received ${task.codAmount!.display()} in cash for this shipment.',
                      ),
                      value: cashCollected,
                      onChanged: (value) =>
                          setDialogState(() => cashCollected = value == true),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                  if (requiresOtp) ...[
                    const SizedBox(height: Planext4uSpacing.x3),
                    TextField(
                      key: const ValueKey('delivery-otp'),
                      controller: otp,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 8,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Customer delivery code',
                        helperText:
                            'Enter the customer’s 4–8 digit delivery code.',
                      ),
                    ),
                  ],
                  if (requiresPhoto) ...[
                    const SizedBox(height: Planext4uSpacing.x3),
                    OutlinedButton.icon(
                      key: const ValueKey('capture-pod-photo'),
                      onPressed: onCapturePhoto == null || photoChecking
                          ? null
                          : () async {
                              setDialogState(() {
                                photoChecking = true;
                                attemptedPhoto = true;
                              });
                              try {
                                final value = await onCapturePhoto!(task);
                                if (!context.mounted) return;
                                setDialogState(() {
                                  photoPending = false;
                                  if (value?.isNotEmpty == true) {
                                    photoAssetId = value!;
                                    captureMessage =
                                        'Privacy-processed photo uploaded.';
                                  } else {
                                    captureMessage = 'Photo capture cancelled.';
                                  }
                                });
                              } on PrivateMediaProcessingPending {
                                if (!context.mounted) return;
                                setDialogState(() {
                                  photoPending = true;
                                  captureMessage =
                                      'Your photo is being checked. Check its status before submitting.';
                                });
                              } on PrivateMediaUnavailable {
                                if (!context.mounted) return;
                                setDialogState(() {
                                  photoPending = false;
                                  photoAssetId = '';
                                  captureMessage =
                                      'The photo was rejected or expired. Capture a new photo.';
                                });
                              } catch (_) {
                                if (!context.mounted) return;
                                setDialogState(() {
                                  captureMessage =
                                      'Photo capture is unavailable right now. Please try again later.';
                                });
                              } finally {
                                if (context.mounted) {
                                  setDialogState(() => photoChecking = false);
                                }
                              }
                            },
                      icon: photoChecking
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              photoAssetId.isEmpty
                                  ? Icons.add_a_photo_outlined
                                  : Icons.check_circle_outline,
                            ),
                      label: FutureBuilder<String?>(
                        future: savedPhoto,
                        builder: (context, snapshot) => Text(
                          photoPending || (!attemptedPhoto && snapshot.hasData)
                              ? 'Check photo status'
                              : photoAssetId.isEmpty
                              ? 'Capture private photo'
                              : 'Photo captured',
                        ),
                      ),
                    ),
                    if (onCapturePhoto == null)
                      const Text(
                        'Photo capture is unavailable right now. Contact support if you need help completing this delivery.',
                      ),
                  ],
                  if (requiresSignature) ...[
                    const SizedBox(height: Planext4uSpacing.x3),
                    Semantics(
                      label: 'Recipient signature drawing area',
                      child: RepaintBoundary(
                        key: signatureBoundary,
                        child: Container(
                          key: const ValueKey('pod-signature-pad'),
                          height: 160,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                            borderRadius: BorderRadius.circular(
                              Planext4uRadii.control,
                            ),
                          ),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: signatureUploading
                                ? null
                                : (details) => setDialogState(
                                    () => signatureStrokes.add([
                                      details.localPosition,
                                    ]),
                                  ),
                            onPanUpdate: signatureUploading
                                ? null
                                : (details) => setDialogState(
                                    () => signatureStrokes.last.add(
                                      details.localPosition,
                                    ),
                                  ),
                            child: CustomPaint(
                              painter: _PodSignaturePainter(signatureStrokes),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          key: const ValueKey('clear-pod-signature'),
                          onPressed:
                              signatureStrokes.isEmpty || signatureUploading
                              ? null
                              : () => setDialogState(() {
                                  signatureStrokes.clear();
                                  signatureAssetId = '';
                                }),
                          child: const Text('Clear'),
                        ),
                        const Spacer(),
                        Text(
                          signatureAssetId.isEmpty
                              ? 'Not uploaded'
                              : 'Signature uploaded',
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('capture-pod-signature'),
                      onPressed:
                          onCaptureSignature == null ||
                              signatureStrokes.isEmpty ||
                              signatureUploading
                          ? null
                          : () async {
                              setDialogState(() => signatureUploading = true);
                              try {
                                final pngBytes = await _signaturePng(
                                  signatureBoundary,
                                  signatureStrokes,
                                );
                                if (!context.mounted) return;
                                final value = await onCaptureSignature!(
                                  task,
                                  pngBytes,
                                );
                                if (!context.mounted) return;
                                setDialogState(() {
                                  if (value?.isNotEmpty == true) {
                                    signatureAssetId = value!;
                                    captureMessage =
                                        'Recipient signature uploaded.';
                                  } else {
                                    captureMessage =
                                        'Signature upload cancelled.';
                                  }
                                });
                              } catch (error) {
                                assert(() {
                                  debugPrint(
                                    'POD signature encoding failed: $error',
                                  );
                                  return true;
                                }());
                                if (!context.mounted) return;
                                setDialogState(() {
                                  captureMessage =
                                      'Signature capture is unavailable right now. Please try again later.';
                                });
                              } finally {
                                if (context.mounted) {
                                  setDialogState(
                                    () => signatureUploading = false,
                                  );
                                }
                              }
                            },
                      icon: signatureUploading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              signatureAssetId.isEmpty
                                  ? Icons.draw_outlined
                                  : Icons.check_circle_outline,
                            ),
                      label: Text(
                        signatureAssetId.isEmpty
                            ? 'Upload recipient signature'
                            : 'Signature captured',
                      ),
                    ),
                    if (onCaptureSignature == null)
                      const Text(
                        'Signature capture is unavailable right now. Contact support if you need help completing this delivery.',
                      ),
                  ],
                  if (captureMessage != null) ...[
                    const SizedBox(height: Planext4uSpacing.x2),
                    Semantics(liveRegion: true, child: Text(captureMessage!)),
                  ],
                  const SizedBox(height: Planext4uSpacing.x3),
                  const Text(
                    'Delivery evidence stays private and cannot be changed once submitted.',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const ValueKey('submit-pod'),
                onPressed: ready ? () => Navigator.pop(context, true) : null,
                child: const Text('Submit securely'),
              ),
            ],
          );
        },
      ),
    );
    final accepted = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<bool>(dialog);
    try {
      if (accepted == true) {
        await controller.complete(
          task,
          otp: otp.text,
          blurredPhotoAssetId: photoAssetId,
          signatureAssetId: signatureAssetId,
          cashCollected: cashCollected,
        );
      }
    } finally {
      // A popped dialog can still rebuild its text field during the exit
      // animation. Keep its controller alive until the route is removed.
      await dialog.completed;
      otp.dispose();
    }
  }

  Future<Uint8List> _signaturePng(
    GlobalKey boundaryKey,
    List<List<Offset>> strokes,
  ) async {
    final surface =
        boundaryKey.currentContext?.findRenderObject() as RenderBox?;
    if (surface == null || !surface.hasSize || surface.size.isEmpty) {
      throw StateError('Signature surface is unavailable.');
    }
    const pixelRatio = 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    canvas.drawRect(Offset.zero & surface.size, Paint()..color = Colors.white);
    _PodSignaturePainter([
      for (final stroke in strokes) List<Offset>.of(stroke),
    ]).paint(canvas, surface.size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (surface.size.width * pixelRatio).ceil(),
      (surface.size.height * pixelRatio).ceil(),
    );
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw StateError('Signature could not be encoded.');
    return data.buffer.asUint8List();
  }

  Future<void> _chat(BuildContext context) async {
    if (task.shipmentId.isNotEmpty) {
      await _showRiderShipmentChat(
        context,
        task,
        controller,
        () => context.mounted,
      );
      return;
    }
    await controller.openChat(task.orderId);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderChatScreen(controller: controller),
      ),
    );
  }
}

Future<void> _showRiderShipmentChat(
  BuildContext context,
  RiderTask task,
  RiderOperationsController owner,
  bool Function() routeActive,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => ShipmentConversationScreen(
      orderId: task.orderId,
      shipmentId: task.shipmentId,
      scope: owner,
      isScopeActive: () => routeActive() && owner.shipmentChatAvailable,
      messageFieldKey: const ValueKey('chat-message'),
      load: () => owner.shipmentConversation(task.orderId, task.shipmentId),
      send: (conversation, body, key) =>
          owner.sendShipmentMessage(conversation, body, idempotencyKey: key),
    ),
  ),
);

final class _PodSignaturePainter extends CustomPainter {
  const _PodSignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
          stroke.single,
          1.5,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PodSignaturePainter oldDelegate) => true;
}

final class RiderNavigationView extends StatelessWidget {
  const RiderNavigationView({required this.task, super.key});

  final RiderTask task;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Task navigation')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [
          _RiderRouteOverview(task: task),
          const SizedBox(height: Planext4uSpacing.x4),
          const Planext4uStatePanel(
            state: Planext4uViewState.empty,
            title: 'Turn-by-turn directions unavailable',
            message:
                'You can still review your delivery details. Turn-by-turn directions are unavailable right now.',
          ),
          const SizedBox(height: Planext4uSpacing.x4),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to active task'),
          ),
        ],
      ),
    ),
  );
}

final class _RiderRouteOverview extends StatelessWidget {
  const _RiderRouteOverview({required this.task});

  final RiderTask task;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Route from ${task.pickupLabel} to ${task.dropoffLabel}, ${(task.distanceMeters / 1000).toStringAsFixed(1)} kilometres',
    child: Planext4uSectionCard(
      title: 'Route overview',
      child: Column(
        children: [
          _RiderRouteStop(
            icon: Icons.store_mall_directory_outlined,
            label: 'Pickup',
            value: task.pickupLabel,
            active: task.allowedActions.contains('NAVIGATE_PICKUP'),
          ),
          Container(
            width: 2,
            height: 36,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          _RiderRouteStop(
            icon: Icons.location_on_outlined,
            label: 'Drop-off',
            value: task.dropoffLabel,
            active: !task.allowedActions.contains('NAVIGATE_PICKUP'),
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Planext4uStatusPill(
            label:
                '${(task.distanceMeters / 1000).toStringAsFixed(1)} km total',
            tone: Planext4uStatusTone.info,
          ),
        ],
      ),
    ),
  );
}

final class _RiderRouteStop extends StatelessWidget {
  const _RiderRouteStop({
    required this.icon,
    required this.label,
    required this.value,
    required this.active,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Planext4uIconTile(
      icon,
      size: 36,
      background: active
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerLow,
    ),
    title: Text(label),
    subtitle: Text(value),
    trailing: active
        ? const Planext4uStatusPill(
            label: 'Next',
            tone: Planext4uStatusTone.success,
          )
        : null,
  );
}

final class _RiderMetric extends StatelessWidget {
  const _RiderMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    child: SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

final class OrderChatScreen extends StatefulWidget {
  const OrderChatScreen({required this.controller, super.key});
  final RiderOperationsController controller;
  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  final _message = TextEditingController();
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _message.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final conversation = widget.controller.state.conversation;
    final available = conversation?.availableAt(DateTime.now()) ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Order chat')),
      body: SafeArea(
        child: Column(
          children: [
            MaterialBanner(
              content: Text(
                available
                    ? 'Chat is available until ${conversation!.expiresAt.toLocal()}. Contact details are automatically redacted.'
                    : 'This order chat has expired or was blocked.',
              ),
              actions: const [],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(Planext4uSpacing.x4),
                children: [
                  for (final message
                      in conversation?.messages ?? const <ChatMessageRecord>[])
                    ListTile(
                      leading: Icon(
                        message.redacted
                            ? Icons.privacy_tip_outlined
                            : Icons.chat_outlined,
                      ),
                      title: Text(message.body),
                      subtitle: Text(message.createdAt.toLocal().toString()),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x3),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('chat-message'),
                      controller: _message,
                      enabled: available,
                      decoration: const InputDecoration(labelText: 'Message'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send message',
                    onPressed: available
                        ? () async {
                            final body = _message.text;
                            final sent = await widget.controller.sendMessage(
                              body,
                            );
                            if (sent && mounted && _message.text == body) {
                              _message.clear();
                            }
                          }
                        : null,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _SettlementView extends StatelessWidget {
  const _SettlementView({
    required this.ledger,
    required this.payouts,
    required this.onRequestPayout,
  });
  final List<SettlementEntry> ledger;
  final List<PayoutRecord> payouts;
  final Future<void> Function() onRequestPayout;

  @override
  Widget build(BuildContext context) {
    final available = availablePayoutEntries(ledger, payouts);
    final net = ledger.fold<int>(
      0,
      (total, entry) => total + entry.net.amountMinor,
    );
    final currency = ledger.isEmpty ? 'INR' : ledger.first.net.currency;
    final display = CatalogMoney(
      amountMinor: net,
      currency: currency,
    ).display();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ledger.isNotEmpty) ...[
          Planext4uSummaryHeader(
            title: display,
            label: 'Total recorded earnings',
            icon: Icons.account_balance_wallet_outlined,
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          FilledButton(
            key: const ValueKey('request-payout'),
            onPressed: available.isEmpty ? null : onRequestPayout,
            child: const Text('Request available payout'),
          ),
          const SizedBox(height: Planext4uSpacing.x5),
          const Planext4uSectionHeader(title: 'Earnings history'),
        ],
        for (final entry in ledger)
          ExpansionTile(
            title: Text('${entry.kind} • ${entry.net.display()}'),
            subtitle: Text(
              '${entry.referenceId} • ${_settlementAvailability(entry.payoutState)}',
            ),
            children: [
              ListTile(
                title: const Text('Gross'),
                trailing: Text(entry.gross.display()),
              ),
              ListTile(
                title: const Text('Commission'),
                trailing: Text(entry.commission.display()),
              ),
              ListTile(
                title: const Text('Tax'),
                trailing: Text(entry.tax.display()),
              ),
              ListTile(
                title: const Text('Available'),
                trailing: Text(entry.availableAt.toLocal().toString()),
              ),
            ],
          ),
        if (payouts.isNotEmpty) ...[
          const SizedBox(height: Planext4uSpacing.x4),
          const Planext4uSectionHeader(title: 'Payout status'),
        ],
        for (final payout in payouts)
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: Text(payout.amount.display()),
            subtitle: Text(
              payout.requiresReconciliation
                  ? '${payout.displayStatus.replaceAll('_', ' ')} • Bank confirmation needs review'
                  : payout.isVerifiedPaid
                  ? 'Paid • Confirmed by the bank'
                  : payout.displayStatus == 'UNKNOWN' ||
                        payout.displayStatus == 'DISPATCHING'
                  ? 'Awaiting bank confirmation'
                  : payout.displayStatus.replaceAll('_', ' '),
            ),
          ),
        if (ledger.isEmpty && payouts.isEmpty)
          const Planext4uStatePanel(
            state: Planext4uViewState.empty,
            title: 'No earnings yet',
            message:
                'Completed work will appear with gross, commission, tax and calculation version.',
          ),
      ],
    );
  }
}

String _settlementAvailability(String state) => switch (state) {
  'AVAILABLE' => 'Available to request',
  'COOLING' => 'Available after the cooling period',
  'RESERVED' => 'Included in a payout request',
  'PAID' => 'Included in a payout',
  'ACCOUNT_NOT_VERIFIED' => 'Verify your payout account',
  'UNAVAILABLE' => 'Payouts temporarily unavailable',
  _ => 'Earnings verification required',
};

bool _bankProviderAvailable(Object? provider) =>
    provider != null &&
    (provider is! OnboardingBankCapability || provider.bankProviderAvailable);
