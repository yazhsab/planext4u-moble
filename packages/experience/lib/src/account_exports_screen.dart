import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'account_exports.dart';
import 'account_exports_api.dart';
import 'localization.dart';

final class AccountExportsScreen extends StatefulWidget {
  const AccountExportsScreen({required this.controller, super.key});
  final AccountExportController controller;
  @override
  State<AccountExportsScreen> createState() => _AccountExportsScreenState();
}

class _AccountExportsScreenState extends State<AccountExportsScreen>
    with _ExportFeedbackScroll {
  int _epoch = 0;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadJobs());
  }

  @override
  void didUpdateWidget(covariant AccountExportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.controller, widget.controller)) return;
    ++_epoch;
    _resetFeedback();
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadJobs());
  }

  @override
  void dispose() {
    ++_epoch;
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final controller = widget.controller, epoch = _epoch;
    _exportChanged(
      controller,
      () => epoch == _epoch && identical(widget.controller, controller),
    );
  }

  bool _current(AccountExportController controller, int epoch) =>
      mounted &&
      epoch == _epoch &&
      identical(widget.controller, controller) &&
      !controller.isDisposed &&
      ModalRoute.of(context)?.isCurrent == true;
  Future<void> _request({bool recover = false}) async {
    final controller = widget.controller, epoch = _epoch;
    if (!_current(controller, epoch)) return;
    final job = recover
        ? await controller.recoverRequest()
        : await controller.create();
    if (!_current(controller, epoch) || job == null) return;
    await _open(job.id);
  }

  Future<void> _open(String id) async {
    final controller = widget.controller, epoch = _epoch;
    if (!_current(controller, epoch)) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            AccountExportJobScreen(controller: controller, jobId: id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final l10n = Planext4uLocalizations.of(context);
    final copy = l10n.accountExport;
    return Scaffold(
      appBar: AppBar(title: Text(copy(AccountExportText.title))),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            controller: _feedbackScroll,
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              _ExportFeedback(controller: c),
              Text(
                copy(AccountExportText.headline),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              Text(
                copy(
                  AccountExportText.countryScope,
                  value: _country(l10n, c.country),
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              Text(copy(AccountExportText.description)),
              const SizedBox(height: Planext4uSpacing.x4),
              if (c.hasPendingRequest)
                Planext4uSectionCard(
                  title: copy(AccountExportText.recoveryTitle),
                  subtitle: copy(AccountExportText.recoveryDescription),
                  child: FilledButton.icon(
                    key: const ValueKey('recover-export-request'),
                    onPressed: c.busy ? null : () => _request(recover: true),
                    icon: const Icon(Icons.restore),
                    label: Text(copy(AccountExportText.recover)),
                  ),
                )
              else
                FilledButton.icon(
                  key: const ValueKey('create-data-export'),
                  onPressed: c.canCreate ? _request : null,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(copy(AccountExportText.request)),
                ),
              const SizedBox(height: Planext4uSpacing.x4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      copy(AccountExportText.history),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: copy(AccountExportText.refresh),
                    onPressed: c.busy ? null : c.loadJobs,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (c.loaded && c.jobs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Planext4uSpacing.x4,
                  ),
                  child: Text(copy(AccountExportText.empty)),
                ),
              for (final job in c.jobs)
                Card(
                  child: ListTile(
                    key: ValueKey('account-export-job-${job.id}'),
                    leading: Icon(_icon(_status(c, job))),
                    title: Text(
                      '${copy(AccountExportText.item)} · ${_date(context, job.createdAt)}',
                    ),
                    subtitle: Text(
                      '${_statusLabel(l10n, _status(c, job))}\n${_coverage(l10n, job)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    isThreeLine: true,
                    onTap: c.busy ? null : () => _open(job.id),
                  ),
                ),
              if (c.hasMore)
                OutlinedButton(
                  onPressed: c.busy ? null : () => c.loadJobs(more: true),
                  child: Text(copy(AccountExportText.more)),
                ),
              if (!c.loaded && !c.busy)
                OutlinedButton.icon(
                  onPressed: c.loadJobs,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.retry),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class AccountExportJobScreen extends StatefulWidget {
  const AccountExportJobScreen({
    required this.controller,
    required this.jobId,
    super.key,
  });
  final AccountExportController controller;
  final String jobId;
  @override
  State<AccountExportJobScreen> createState() => _AccountExportJobScreenState();
}

class _AccountExportJobScreenState extends State<AccountExportJobScreen>
    with _ExportFeedbackScroll {
  int _epoch = 0;
  bool _sectionsExpanded = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadJob(widget.jobId));
  }

  @override
  void didUpdateWidget(covariant AccountExportJobScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.controller, widget.controller) &&
        oldWidget.jobId == widget.jobId) {
      return;
    }
    ++_epoch;
    _resetFeedback();
    _sectionsExpanded = false;
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadJob(widget.jobId));
  }

  @override
  void dispose() {
    ++_epoch;
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final controller = widget.controller, epoch = _epoch;
    _exportChanged(
      controller,
      () => epoch == _epoch && identical(widget.controller, controller),
    );
  }

  Future<void> _checkStatus() async {
    final controller = widget.controller, id = widget.jobId, epoch = _epoch;
    if (!mounted ||
        epoch != _epoch ||
        !identical(widget.controller, controller) ||
        widget.jobId != id ||
        controller.isDisposed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await controller.loadJob(id);
  }

  Future<void> _save() async {
    final controller = widget.controller, id = widget.jobId, epoch = _epoch;
    bool current() =>
        mounted &&
        epoch == _epoch &&
        identical(widget.controller, controller) &&
        widget.jobId == id &&
        !controller.isDisposed &&
        ModalRoute.of(context)?.isCurrent == true;
    if (!current()) return;
    await controller.saveZip(id, isInteractionCurrent: current);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, job = c.jobFor(widget.jobId);
    final l10n = Planext4uLocalizations.of(context);
    final copy = l10n.accountExport;
    final status = job == null ? null : _status(c, job);
    return Scaffold(
      appBar: AppBar(
        title: Text(copy(AccountExportText.item)),
        actions: [
          IconButton(
            key: const ValueKey('check-export-status-appbar'),
            tooltip: l10n.checkStatus,
            onPressed: c.busy ? null : _checkStatus,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            controller: _feedbackScroll,
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              OutlinedButton.icon(
                key: const ValueKey('check-export-status'),
                onPressed: c.busy ? null : _checkStatus,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.checkStatus),
              ),
              if (job != null) ...[
                const SizedBox(height: Planext4uSpacing.x2),
                Text(
                  l10n.sectionsComplete(
                    job.datasets.where((d) => d.status == 'COMPLETE').length,
                    job.datasets.length,
                  ),
                  key: const ValueKey('export-overall-coverage'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
              ],
              _ExportFeedback(controller: c),
              if (job == null && !c.busy)
                Planext4uStatePanel(
                  state: Planext4uViewState.error,
                  title: copy(AccountExportText.exportUnavailable),
                  message: copy(AccountExportText.statusUnavailable),
                  actionLabel: l10n.checkStatus,
                  onAction: () => c.loadJob(widget.jobId),
                ),
              if (job != null && status != null) ...[
                Wrap(
                  spacing: Planext4uSpacing.x2,
                  runSpacing: Planext4uSpacing.x2,
                  children: [
                    Chip(
                      avatar: Icon(_icon(status), size: 18),
                      label: Text(_statusLabel(l10n, status)),
                    ),
                    Chip(label: Text(_country(l10n, c.country))),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Text(
                  copy(
                    AccountExportText.requested,
                    value: _date(context, job.createdAt),
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  copy(
                    status == AccountExportJobStatus.expired
                        ? AccountExportText.originalExpiry
                        : AccountExportText.availableUntil,
                    value: formatLocalInstant(context, c.expiryOf(job)),
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Text(copy(AccountExportText.description)),
                const SizedBox(height: Planext4uSpacing.x4),
                if (status == AccountExportJobStatus.authRequired)
                  _Notice(copy(AccountExportText.resumeWarning)),
                if (status == AccountExportJobStatus.expired)
                  _Notice(copy(AccountExportText.expiredNotice)),
                if (status == AccountExportJobStatus.failed)
                  _Notice(
                    copy(
                      job.errorCode == 'EXPORT_TOO_LARGE'
                          ? AccountExportText.limitNotice
                          : AccountExportText.failedNotice,
                    ),
                    error: true,
                  ),
                if (job.canResume &&
                    status == AccountExportJobStatus.authRequired)
                  FilledButton.icon(
                    key: const ValueKey('resume-data-export'),
                    onPressed: c.busy || c.hasPendingRequest
                        ? null
                        : () => c.resume(job.id),
                    icon: const Icon(Icons.play_arrow),
                    label: Text(copy(AccountExportText.resume)),
                  ),
                if (c.canSave(job))
                  Planext4uSectionCard(
                    title: copy(AccountExportText.saveTitle),
                    subtitle: copy(AccountExportText.savePrivacy),
                    child: FilledButton.icon(
                      key: const ValueKey('save-data-export'),
                      onPressed: c.busy ? null : _save,
                      icon: const Icon(Icons.save_alt),
                      label: Text(
                        copy(
                          AccountExportText.saveZip,
                          value: _size(job.artifact!.byteLength),
                        ),
                      ),
                    ),
                  ),
                if (c.hasPendingRequest)
                  OutlinedButton.icon(
                    onPressed: c.busy ? null : c.recoverRequest,
                    icon: const Icon(Icons.restore),
                    label: Text(copy(AccountExportText.recoveryTitle)),
                  ),
                const SizedBox(height: Planext4uSpacing.x4),
                ExpansionTile(
                  key: ValueKey('export-data-sections-${widget.jobId}-$_epoch'),
                  initiallyExpanded: _sectionsExpanded,
                  onExpansionChanged: (value) =>
                      setState(() => _sectionsExpanded = value),
                  title: Text(
                    _sectionsExpanded
                        ? l10n.hideDataSections
                        : l10n.showDataSections,
                  ),
                  children: [
                    for (final (index, section) in job.datasets.indexed)
                      ListTile(
                        key: ValueKey(('account-export-section', section.id)),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          section.status == 'COMPLETE'
                              ? Icons.check_circle_outline
                              : Icons.pending_outlined,
                        ),
                        title: Text(
                          l10n.accountExportDatasetLabel(
                            section.id,
                            sectionNumber: index + 1,
                          ),
                        ),
                        subtitle: Text(
                          section.status == 'COMPLETE'
                              ? copy(
                                  AccountExportText.records,
                                  value: '${section.recordCount}',
                                )
                              : section.status == 'COLLECTING'
                              ? copy(AccountExportText.running)
                              : copy(AccountExportText.waiting),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Keep this child in the list even when empty. Inserting feedback before lazy
// children can otherwise restore their old scroll anchor after returning to top.
class _ExportFeedback extends StatelessWidget {
  const _ExportFeedback({required this.controller});
  final AccountExportController controller;

  @override
  Widget build(BuildContext context) {
    final message = _exportMessage(
      Planext4uLocalizations.of(context),
      controller,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.busy) _Progress(controller.progress),
        if (message != null) _Notice(message, error: controller.hasError),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.message);
  final AccountExportProgress? message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LinearProgressIndicator(),
        const SizedBox(height: Planext4uSpacing.x2),
        Semantics(
          liveRegion: true,
          child: Text(
            Planext4uLocalizations.of(context).accountExport(switch (message) {
              AccountExportProgress.loadMore =>
                AccountExportText.progressLoadMore,
              AccountExportProgress.load => AccountExportText.progressLoad,
              AccountExportProgress.request =>
                AccountExportText.progressRequest,
              AccountExportProgress.resume => AccountExportText.progressResume,
              AccountExportProgress.recover =>
                AccountExportText.progressRecover,
              AccountExportProgress.checkSave =>
                AccountExportText.progressCheckSave,
              AccountExportProgress.download =>
                AccountExportText.progressDownload,
              AccountExportProgress.chooseFolder =>
                AccountExportText.progressChooseFolder,
              AccountExportProgress.checkStatus ||
              null => AccountExportText.progressCheckStatus,
            }),
          ),
        ),
      ],
    ),
  );
}

mixin _ExportFeedbackScroll<T extends StatefulWidget> on State<T> {
  final _feedbackScroll = ScrollController();
  AccountExportNotice? _lastNotice;
  AccountExportSaveNotice? _lastSaveNotice;
  int _feedbackEpoch = 0;

  void _exportChanged(
    AccountExportController controller,
    bool Function() isCurrent,
  ) {
    void update() {
      if (!mounted || !isCurrent()) return;
      _revealFeedback(controller);
      setState(() {});
    }

    // The detail route shares this controller. Its initial read can notify the
    // covered history route while the new route is still being built.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => update());
    } else {
      update();
    }
  }

  void _revealFeedback(AccountExportController controller) {
    final changed =
        controller.notice != null && controller.notice != _lastNotice ||
        controller.saveNotice != null &&
            controller.saveNotice != _lastSaveNotice;
    _lastNotice = controller.notice;
    _lastSaveNotice = controller.saveNotice;
    if (changed) _scrollToFeedback(beforeRebuild: true);
  }

  void _resetFeedback() {
    _lastNotice = null;
    _lastSaveNotice = null;
    _scrollToFeedback();
  }

  void _scrollToFeedback({bool beforeRebuild = false}) {
    // Stop the old list's scroll activity before its children change. Otherwise
    // lazy layout can preserve an off-screen anchor over the new feedback.
    if (beforeRebuild && _feedbackScroll.hasClients) {
      _feedbackScroll.jumpTo(0);
    }
    final epoch = ++_feedbackEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && epoch == _feedbackEpoch && _feedbackScroll.hasClients) {
        _feedbackScroll.jumpTo(0);
      }
    });
  }

  @override
  void dispose() {
    ++_feedbackEpoch;
    _feedbackScroll.dispose();
    super.dispose();
  }
}

String? _exportMessage(
  Planext4uLocalizations l10n,
  AccountExportController controller,
) {
  final key = switch (controller.saveNotice) {
    AccountExportSaveNotice.unavailable => AccountExportText.saveUnavailable,
    AccountExportSaveNotice.verificationFailed =>
      AccountExportText.verificationFailed,
    AccountExportSaveNotice.reauthRequired => AccountExportText.reauthRequired,
    AccountExportSaveNotice.saved => AccountExportText.saved,
    AccountExportSaveNotice.cancelled => AccountExportText.cancelled,
    null => switch (controller.notice) {
      AccountExportNotice.integrityFailed => AccountExportText.integrityFailed,
      AccountExportNotice.storageUnavailable =>
        AccountExportText.storageUnavailable,
      AccountExportNotice.reauthRequired => AccountExportText.reauthRequired,
      AccountExportNotice.loadFailed => AccountExportText.loadFailed,
      AccountExportNotice.detailFailed => AccountExportText.detailFailed,
      AccountExportNotice.requestUnconfirmed =>
        AccountExportText.requestUnconfirmed,
      AccountExportNotice.resumeUnavailable =>
        AccountExportText.resumeUnavailable,
      AccountExportNotice.resumeUnconfirmed =>
        AccountExportText.resumeUnconfirmed,
      AccountExportNotice.noPendingRequest =>
        AccountExportText.noPendingRequest,
      AccountExportNotice.recoveryUnconfirmed =>
        AccountExportText.recoveryUnconfirmed,
      AccountExportNotice.expired => AccountExportText.expiredNotice,
      AccountExportNotice.failed => AccountExportText.failedNotice,
      AccountExportNotice.ready => AccountExportText.readyNotice,
      AccountExportNotice.checkSignIn => AccountExportText.checkSignIn,
      AccountExportNotice.requested => AccountExportText.requestedNotice,
      AccountExportNotice.acknowledged => AccountExportText.acknowledgedNotice,
      AccountExportNotice.verificationFailed =>
        AccountExportText.verificationFailed,
      AccountExportNotice.saveUnconfirmed => AccountExportText.saveUnconfirmed,
      null => null,
    },
  };
  return key == null ? null : l10n.accountExport(key);
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('account-export-notice'),
    color: error
        ? Theme.of(context).colorScheme.errorContainer
        : Theme.of(context).colorScheme.secondaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(Planext4uSpacing.x3),
      child: Semantics(liveRegion: true, child: Text(text)),
    ),
  );
}

String _country(Planext4uLocalizations l10n, String code) => switch (code) {
  'IN' => l10n.accountExport(AccountExportText.india),
  'NG' => l10n.accountExport(AccountExportText.nigeria),
  _ => code,
};
String _date(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date.toLocal());
String _coverage(Planext4uLocalizations l10n, AccountExportJob job) =>
    job.datasets.isEmpty
    ? l10n.accountExport(AccountExportText.waiting)
    : l10n.sectionsComplete(
        job.datasets.where((d) => d.status == 'COMPLETE').length,
        job.datasets.length,
      );

AccountExportJobStatus _status(
  AccountExportController controller,
  AccountExportJob job,
) => controller.hasExpired(job) ? AccountExportJobStatus.expired : job.status;

String _statusLabel(
  Planext4uLocalizations l10n,
  AccountExportJobStatus status,
) => l10n.accountExport(switch (status) {
  AccountExportJobStatus.queued => AccountExportText.queued,
  AccountExportJobStatus.running => AccountExportText.running,
  AccountExportJobStatus.retryWait => AccountExportText.retryWait,
  AccountExportJobStatus.authRequired => AccountExportText.authRequired,
  AccountExportJobStatus.ready => AccountExportText.ready,
  AccountExportJobStatus.expired => AccountExportText.expired,
  AccountExportJobStatus.failed => AccountExportText.failed,
});
String _size(int bytes) => bytes < 1 << 20
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
IconData _icon(AccountExportJobStatus status) => switch (status) {
  AccountExportJobStatus.ready => Icons.archive_outlined,
  AccountExportJobStatus.authRequired => Icons.lock_clock_outlined,
  AccountExportJobStatus.expired => Icons.timer_off_outlined,
  AccountExportJobStatus.failed => Icons.error_outline,
  _ => Icons.schedule,
};
