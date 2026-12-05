import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'account_privacy.dart';
import 'account_exports_screen.dart';
import 'localization.dart';

const _deletionConfirmation = 'DELETE MY ACCOUNT';

final class AccountPrivacyEntry extends StatelessWidget {
  const AccountPrivacyEntry({required this.controller, super.key});

  final AccountPrivacyController controller;

  @override
  Widget build(BuildContext context) {
    final copy = Planext4uLocalizations.of(context).accountDeletion;
    return ListTile(
      leading: const Icon(Icons.privacy_tip_outlined),
      title: Text(copy(AccountDeletionText.title)),
      subtitle: Text(copy(AccountDeletionText.entry)),
      onTap: () {
        if (controller.isDisposed) return;
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => AccountPrivacyScreen(controller: controller),
          ),
        );
      },
    );
  }
}

final class AccountPrivacyScreen extends StatefulWidget {
  const AccountPrivacyScreen({
    required this.controller,
    this.onSignOut,
    this.privacyOnly = false,
    super.key,
  });

  final AccountPrivacyController controller;
  final Future<void> Function()? onSignOut;
  final bool privacyOnly;

  @override
  State<AccountPrivacyScreen> createState() => _AccountPrivacyScreenState();
}

class _AccountPrivacyScreenState extends State<AccountPrivacyScreen> {
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadDeletionStatus());
  }

  @override
  void didUpdateWidget(covariant AccountPrivacyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadDeletionStatus());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final controller = widget.controller;
    final message = controller.state.message;
    if (message == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(controller, widget.controller) &&
          controller.state.message == message &&
          _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  Future<void> _export() async {
    final controller = widget.controller;
    final value = await controller.exportAccountData();
    if (!mounted ||
        !identical(controller, widget.controller) ||
        value == null) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final copy = Planext4uLocalizations.of(context).accountPrivacy;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Planext4uSpacing.x5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  copy(AccountPrivacyText.summaryTitle),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                SelectableText(
                  copy(
                    AccountPrivacyText.accountReference,
                    value: value.identityId,
                  ),
                ),
                Text(
                  copy(
                    AccountPrivacyText.sessions,
                    value: '${value.sessionCount}',
                  ),
                ),
                Text(
                  copy(
                    AccountPrivacyText.consents,
                    value: '${value.consentCount}',
                  ),
                ),
                Text(
                  copy(
                    AccountPrivacyText.generated,
                    value: formatLocalInstant(context, value.generatedAt),
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Text(copy(AccountPrivacyText.summaryScope)),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _requestDeletion() async {
    final controller = widget.controller;
    final copy = Planext4uLocalizations.of(context).accountDeletion;
    var confirmation = '';
    var reason = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(copy(AccountDeletionText.prompt)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(copy(AccountDeletionText.warning)),
              const SizedBox(height: Planext4uSpacing.x3),
              Text(copy(AccountDeletionText.instructions)),
              const Text(_deletionConfirmation),
              const SizedBox(height: Planext4uSpacing.x3),
              TextField(
                key: const ValueKey('account-deletion-confirmation'),
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (value) =>
                    setDialogState(() => confirmation = value),
                decoration: InputDecoration(
                  labelText: copy(AccountDeletionText.confirmation),
                ),
              ),
              TextField(
                key: const ValueKey('account-deletion-reason'),
                onChanged: (value) => reason = value,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: copy(AccountDeletionText.reason),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('confirm-account-deletion'),
              onPressed: confirmation == _deletionConfirmation
                  ? () => Navigator.pop(context, true)
                  : null,
              child: Text(copy(AccountDeletionText.schedule)),
            ),
          ],
        ),
      ),
    );
    if (accepted != true ||
        !mounted ||
        !identical(controller, widget.controller)) {
      return;
    }
    await controller.requestAccountDeletion(reason);
  }

  Future<void> _cancelDeletion() async {
    final controller = widget.controller;
    final copy = Planext4uLocalizations.of(context).accountDeletion;
    final request = controller.state.deletionRequest;
    if (request == null || !controller.canCancelDeletion) {
      await controller.loadDeletionStatus();
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(copy(AccountDeletionText.keepTitle)),
        content: Text(copy(AccountDeletionText.keepBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(copy(AccountDeletionText.goBack)),
          ),
          FilledButton(
            key: const ValueKey('confirm-cancel-account-deletion'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(copy(AccountDeletionText.keep)),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        !identical(controller, widget.controller) ||
        controller.state.deletionRequest?.id != request.id) {
      return;
    }
    if (!controller.canCancelDeletion) {
      await controller.loadDeletionStatus();
      return;
    }
    await controller.cancelAccountDeletion(request.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final l10n = Planext4uLocalizations.of(context);
    final copy = l10n.accountDeletion;
    final privacy = l10n.accountPrivacy;
    final request = state.deletionRequest;
    final deadline = request == null
        ? ''
        : formatLocalInstant(context, request.effectiveAt);
    final notice = switch (state.deletionNotice) {
      AccountDeletionNotice.statusUnavailable => copy(
        AccountDeletionText.unavailable,
      ),
      AccountDeletionNotice.scheduleUnconfirmed => copy(
        AccountDeletionText.scheduleUnconfirmed,
      ),
      AccountDeletionNotice.cancellationUnconfirmed => copy(
        AccountDeletionText.cancellationUnconfirmed,
      ),
      AccountDeletionNotice.scheduled => copy(
        AccountDeletionText.scheduled,
        time: deadline,
      ),
      AccountDeletionNotice.cancelled => copy(AccountDeletionText.cancelled),
      null => switch (state.summaryNotice) {
        AccountSummaryNotice.generated => privacy(
          AccountPrivacyText.summaryGenerated,
        ),
        AccountSummaryNotice.unavailable => privacy(
          AccountPrivacyText.summaryUnavailable,
        ),
        AccountSummaryNotice.signInRequired => privacy(
          AccountPrivacyText.summarySignInRequired,
        ),
        null => state.message,
      },
    };
    final deletionStatus = !state.deletionStatusLoaded
        ? AccountDeletionText.check
        : switch (request?.status) {
            null => AccountDeletionText.noSchedule,
            'SCHEDULED' =>
              widget.controller.canCancelDeletion
                  ? AccountDeletionText.scheduledUntil
                  : AccountDeletionText.scheduled,
            'CANCELLED' => AccountDeletionText.cancelledStatus,
            'COMPLETED' => AccountDeletionText.completed,
            _ => AccountDeletionText.unavailable,
          };
    return Scaffold(
      appBar: AppBar(
        title: Text(copy(AccountDeletionText.title)),
        actions: [
          if (widget.onSignOut != null)
            IconButton(
              key: const ValueKey('account-privacy-sign-out'),
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout),
              tooltip: l10n.signOut,
            ),
        ],
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              if (notice != null) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                Card(
                  color: state.status == AccountPrivacyStatus.failure
                      ? Theme.of(context).colorScheme.errorContainer
                      : Theme.of(context).colorScheme.secondaryContainer,
                  child: ListTile(
                    leading: Icon(
                      state.status == AccountPrivacyStatus.failure
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                    ),
                    title: Semantics(liveRegion: true, child: Text(notice)),
                    trailing: IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      onPressed: widget.controller.clearMessage,
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ],
              Text(
                privacy(AccountPrivacyText.headline),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              if (widget.privacyOnly)
                Padding(
                  padding: const EdgeInsets.only(bottom: Planext4uSpacing.x3),
                  child: Text(privacy(AccountPrivacyText.privacyOnly)),
                ),
              Text(privacy(AccountPrivacyText.intro)),
              if (state.busy) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: Planext4uSpacing.x4),
              Planext4uSectionCard(
                title: privacy(AccountPrivacyText.summaryCard),
                subtitle: privacy(AccountPrivacyText.summaryDescription),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const ValueKey('export-account-data'),
                    onPressed: state.busy ? null : _export,
                    icon: const Icon(Icons.download_outlined),
                    label: Text(privacy(AccountPrivacyText.viewSummary)),
                  ),
                ),
              ),
              if (widget.controller.exports != null) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                Planext4uSectionCard(
                  title: privacy(AccountPrivacyText.exportCard),
                  subtitle: privacy(AccountPrivacyText.exportDescription),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const ValueKey('open-data-export-jobs'),
                      onPressed: () {
                        final exports = widget.controller.exports!;
                        if (exports.isDisposed ||
                            ModalRoute.of(context)?.isCurrent != true) {
                          return;
                        }
                        Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                AccountExportsScreen(controller: exports),
                          ),
                        );
                      },
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: Text(l10n.accountExport(AccountExportText.title)),
                    ),
                  ),
                ),
              ],
              if (widget.controller.supportsDeletionLifecycle) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                Planext4uSectionCard(
                  title: copy(AccountDeletionText.status),
                  subtitle: copy(deletionStatus, time: deadline),
                  child: Wrap(
                    spacing: Planext4uSpacing.x2,
                    runSpacing: Planext4uSpacing.x2,
                    children: [
                      TextButton.icon(
                        key: const ValueKey('refresh-account-deletion'),
                        onPressed: state.busy
                            ? null
                            : widget.controller.loadDeletionStatus,
                        icon: const Icon(Icons.refresh),
                        label: Text(copy(AccountDeletionText.refresh)),
                      ),
                      if (widget.controller.canCancelDeletion)
                        FilledButton.icon(
                          key: const ValueKey('cancel-account-deletion'),
                          onPressed: state.busy ? null : _cancelDeletion,
                          icon: const Icon(Icons.undo),
                          label: Text(copy(AccountDeletionText.keep)),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Planext4uSpacing.x4),
              Planext4uSectionCard(
                title: copy(AccountDeletionText.deleteAccount),
                subtitle: copy(AccountDeletionText.warning),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('request-account-deletion'),
                    onPressed: widget.controller.canRequestDeletion
                        ? _requestDeletion
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: Text(copy(AccountDeletionText.schedule)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
