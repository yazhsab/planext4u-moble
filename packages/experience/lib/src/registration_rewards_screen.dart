import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'localization.dart';
import 'registration_rewards.dart';

final class RegistrationRewardsScreen extends StatefulWidget {
  const RegistrationRewardsScreen({required this.remote, super.key});
  final RegistrationRewardRemote remote;
  @override
  State<RegistrationRewardsScreen> createState() =>
      _RegistrationRewardsScreenState();
}

class _RegistrationRewardsScreenState extends State<RegistrationRewardsScreen> {
  late RegistrationRewardsController controller;
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    controller = RegistrationRewardsController(widget.remote)
      ..addListener(_changed);
    unawaited(controller.load());
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final current = controller, notice = controller.notice;
    if (notice == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(current, controller) &&
          controller.notice == notice &&
          _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  @override
  void didUpdateWidget(RegistrationRewardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remote != widget.remote) {
      controller.removeListener(_changed);
      controller.dispose();
      _start();
    }
  }

  @override
  void dispose() {
    controller.removeListener(_changed);
    controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = controller.status;
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.registrationReward;
    final message = controller.notice == null
        ? null
        : copy(switch (controller.notice!) {
            RegistrationRewardNotice.unavailable =>
              RegistrationRewardText.failure,
            RegistrationRewardNotice.signInRequired =>
              RegistrationRewardText.signInRequired,
            RegistrationRewardNotice.ineligible =>
              RegistrationRewardText.ineligible,
            RegistrationRewardNotice.changed => RegistrationRewardText.changed,
          });
    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            kToolbarHeight *
            (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1, 2),
        title: Text(copy(RegistrationRewardText.title), maxLines: 3),
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: status == null
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Planext4uStatePanel(
                    state: controller.busy
                        ? Planext4uViewState.loading
                        : Planext4uViewState.error,
                    title: copy(
                      controller.busy
                          ? RegistrationRewardText.checking
                          : RegistrationRewardText.unavailable,
                    ),
                    message:
                        message ??
                        copy(RegistrationRewardText.loadingDescription),
                    actionLabel: controller.busy
                        ? null
                        : copy(RegistrationRewardText.retry),
                    onAction: controller.busy ? null : controller.load,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (message != null)
                        Card(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                message,
                                key: const ValueKey(
                                  'registration-reward-notice',
                                ),
                              ),
                            ),
                          ),
                        ),
                      Text(
                        copy(RegistrationRewardText.headline),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(copy(RegistrationRewardText.intro)),
                      const SizedBox(height: 20),
                      if (!status.configured)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              copy(RegistrationRewardText.programUnavailable),
                            ),
                          ),
                        ),
                      _OutcomeCard(
                        title: copy(RegistrationRewardText.registration),
                        outcome: status.registration,
                      ),
                      _OutcomeCard(
                        title: copy(RegistrationRewardText.onboarding),
                        outcome: status.onboarding,
                      ),
                      if (status.configured) _ProgramCard(status: status),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(copy(RegistrationRewardText.permissions)),
                      ),
                      if (status.configured)
                        FilledButton.icon(
                          key: const ValueKey(
                            'check-registration-reward-eligibility',
                          ),
                          onPressed: controller.busy
                              ? null
                              : controller.checkEligibility,
                          icon: const Icon(Icons.verified_outlined),
                          label: Text(
                            copy(
                              controller.busy
                                  ? RegistrationRewardText.checkingAction
                                  : RegistrationRewardText.checkEligibility,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextButton(
                        key: const ValueKey('refresh-registration-rewards'),
                        onPressed: controller.busy ? null : controller.load,
                        child: Text(copy(RegistrationRewardText.refresh)),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({required this.title, required this.outcome});
  final String title;
  final RegistrationRewardOutcome outcome;
  @override
  Widget build(BuildContext context) {
    final copy = Planext4uLocalizations.of(context).registrationReward;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              copy(switch (outcome.state) {
                'SETTLED' => RegistrationRewardText.verified,
                'PENDING' => RegistrationRewardText.pending,
                'NOT_CONFIGURED' => RegistrationRewardText.unavailable,
                _ => RegistrationRewardText.notStarted,
              }),
            ),
            if (outcome.welcomePoints > 0) ...[
              const SizedBox(height: 12),
              Text(
                copy(
                  RegistrationRewardText.welcomeAward,
                  values: {'value': '${outcome.welcomePoints}'},
                ),
              ),
              if (outcome.welcomeExpiresAt != null)
                Text(
                  copy(
                    RegistrationRewardText.expiry,
                    values: {
                      'value': formatIndiaInstant(
                        context,
                        outcome.welcomeExpiresAt!,
                      ),
                    },
                  ),
                ),
            ],
            if (outcome.referralPoints > 0) ...[
              const SizedBox(height: 12),
              Text(
                copy(
                  RegistrationRewardText.referralAward,
                  values: {'value': '${outcome.referralPoints}'},
                ),
              ),
              if (outcome.referralExpiresAt != null)
                Text(
                  copy(
                    RegistrationRewardText.expiry,
                    values: {
                      'value': formatIndiaInstant(
                        context,
                        outcome.referralExpiresAt!,
                      ),
                    },
                  ),
                ),
            ],
            if (outcome.state == 'SETTLED' &&
                outcome.welcomePoints == 0 &&
                outcome.referralPoints == 0)
              Text(copy(RegistrationRewardText.noAward)),
          ],
        ),
      ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({required this.status});
  final RegistrationRewardStatus status;
  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.registrationReward;
    final p = status.program;
    final lines = <String>[
      if (p == null)
        copy(RegistrationRewardText.programUnknown)
      else ...[
        copy(RegistrationRewardText.potential),
        copy(
          RegistrationRewardText.policyVersion,
          values: {'version': p.version, 'revision': '${p.revision}'},
        ),
        if (status.snapshotAt != null)
          copy(
            RegistrationRewardText.observedAt,
            values: {'value': formatIndiaInstant(context, status.snapshotAt!)},
          ),
        copy(
          RegistrationRewardText.eligibilityFrom,
          values: {'value': formatIndiaInstant(context, p.eligibleFrom)},
        ),
        if (p.welcomePoints == 0)
          copy(RegistrationRewardText.noWelcome)
        else ...[
          copy(
            RegistrationRewardText.welcomeOffer,
            values: {'value': '${p.welcomePoints}'},
          ),
          copy(
            RegistrationRewardText.welcomeValidity,
            values: {'value': _duration(strings, p.welcomeExpirySeconds)},
          ),
          copy(
            RegistrationRewardText.deviceLimit,
            values: {'value': '${p.deviceAccountLimit}'},
          ),
        ],
        if (p.recipientPoints == 0)
          copy(RegistrationRewardText.noReferral)
        else ...[
          copy(
            RegistrationRewardText.senderOffer,
            values: {'value': '${p.senderPoints}'},
          ),
          copy(
            RegistrationRewardText.recipientOffer,
            values: {'value': '${p.recipientPoints}'},
          ),
          copy(
            RegistrationRewardText.referralValidity,
            values: {'value': _duration(strings, p.referralExpirySeconds)},
          ),
          if (p.distinctReferralDevice)
            copy(RegistrationRewardText.distinctDevice),
        ],
        copy(RegistrationRewardText.conditions),
      ],
      copy(RegistrationRewardText.originalTerms),
    ];
    return Card(
      key: const ValueKey('registration-reward-program'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              copy(RegistrationRewardText.programTitle),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final line in lines) ...[
              const SizedBox(height: 12),
              Text(line),
            ],
          ],
        ),
      ),
    );
  }
}

String _duration(Planext4uLocalizations strings, int seconds) {
  for (final unit in [
    (86400, RegistrationRewardText.days),
    (3600, RegistrationRewardText.hours),
    (60, RegistrationRewardText.minutes),
    (1, RegistrationRewardText.seconds),
  ]) {
    if (seconds % unit.$1 == 0) {
      return strings.registrationReward(
        unit.$2,
        values: {'value': '${seconds ~/ unit.$1}'},
      );
    }
  }
  throw StateError('Invalid reward duration.');
}
