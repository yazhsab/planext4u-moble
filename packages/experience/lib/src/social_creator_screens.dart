import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'localization.dart';
import 'social_creator.dart';

final class SocialCreatorRewardsScreen extends StatefulWidget {
  const SocialCreatorRewardsScreen({required this.remote, super.key});
  final SocialCreatorRemote remote;
  @override
  State<SocialCreatorRewardsScreen> createState() =>
      _SocialCreatorRewardsScreenState();
}

class _SocialCreatorRewardsScreenState extends State<SocialCreatorRewardsScreen>
    with WidgetsBindingObserver {
  late SocialCreatorRewardsController controller;
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    controller = SocialCreatorRewardsController(widget.remote);
    controller.addListener(_changed);
    unawaited(controller.load());
  }

  @override
  void didUpdateWidget(covariant SocialCreatorRewardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.remote, widget.remote)) return;
    controller.removeListener(_changed);
    controller.dispose();
    _start();
    _showStart();
  }

  void _showStart() {
    final current = controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(current, controller) && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (controller.notice != null) _showStart();
  }

  Future<void> _changeEnrollment(bool enrolled) async {
    final current = controller;
    await current.setEnrolled(enrolled);
    if (mounted && identical(current, controller)) _showStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(controller.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_changed);
    controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.creatorReward;
    final common = strings.registrationReward;
    final e = controller.eligibility;
    final notice = switch (controller.notice) {
      SocialCreatorNotice.loadFailed => copy(CreatorRewardText.loadFailed),
      SocialCreatorNotice.sessionRequired => common(
        RegistrationRewardText.signInRequired,
      ),
      SocialCreatorNotice.detailsChanged => common(
        RegistrationRewardText.changed,
      ),
      SocialCreatorNotice.enrollmentUnknown => copy(
        CreatorRewardText.enrollmentUnknown,
      ),
      null => null,
    };
    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            kToolbarHeight *
            (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1, 3),
        title: Text(copy(CreatorRewardText.title), maxLines: 3),
        actions: [
          IconButton(
            key: const ValueKey('refresh-creator-rewards'),
            tooltip: common(RegistrationRewardText.refresh),
            onPressed: controller.loading || controller.submitting
                ? null
                : controller.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: e == null
              ? SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(20),
                  child: Planext4uStatePanel(
                    state: controller.loading
                        ? Planext4uViewState.loading
                        : Planext4uViewState.error,
                    title: common(
                      controller.loading
                          ? RegistrationRewardText.checking
                          : RegistrationRewardText.unavailable,
                    ),
                    message:
                        notice ??
                        common(RegistrationRewardText.loadingDescription),
                    actionLabel: controller.loading ? null : strings.retry,
                    onAction: controller.loading ? null : controller.load,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (notice != null)
                        Card(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                notice,
                                key: const ValueKey('creator-reward-notice'),
                              ),
                            ),
                          ),
                        ),
                      if (controller.loading) const LinearProgressIndicator(),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                copy(
                                  !e.available
                                      ? CreatorRewardText.unavailable
                                      : e.enrollment.enrolled
                                      ? CreatorRewardText.enrolled
                                      : CreatorRewardText.joinTitle,
                                ),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                !e.available ||
                                        e.reason == 'PROGRAM_UNAVAILABLE'
                                    ? common(
                                        RegistrationRewardText
                                            .programUnavailable,
                                      )
                                    : !e.eligible
                                    ? copy(
                                        e.reason ==
                                                'CURRENT_SESSION_AND_ANALYTICS_CONSENT_REQUIRED'
                                            ? CreatorRewardText.consentRequired
                                            : CreatorRewardText
                                                  .eligibilityUnknown,
                                      )
                                    : copy(
                                        e.reason ==
                                                'ENROLLMENT_REFRESH_REQUIRED'
                                            ? CreatorRewardText.refreshRequired
                                            : e.enrollment.enrolled
                                            ? CreatorRewardText
                                                  .verifyingDescription
                                            : CreatorRewardText.joinDescription,
                                      ),
                              ),
                              if (e.available &&
                                  e.eligible &&
                                  e.program != null) ...[
                                const SizedBox(height: 12),
                                FilledButton(
                                  key: const ValueKey(
                                    'change-creator-enrollment',
                                  ),
                                  onPressed:
                                      (e.enrollment.enrolled &&
                                              e.reason !=
                                                  'ENROLLMENT_REFRESH_REQUIRED'
                                          ? controller.canChangeEnrollment
                                          : controller.canJoin)
                                      ? () => _changeEnrollment(
                                          !e.enrollment.enrolled ||
                                              e.reason ==
                                                  'ENROLLMENT_REFRESH_REQUIRED',
                                        )
                                      : null,
                                  child: Text(
                                    copy(
                                      controller.submitting
                                          ? CreatorRewardText.updating
                                          : e.reason ==
                                                'ENROLLMENT_REFRESH_REQUIRED'
                                          ? CreatorRewardText.refreshEnrollment
                                          : e.enrollment.enrolled
                                          ? CreatorRewardText.leave
                                          : CreatorRewardText.join,
                                    ),
                                  ),
                                ),
                              ] else if (e.enrollment.enrolled) ...[
                                const SizedBox(height: 12),
                                TextButton(
                                  key: const ValueKey(
                                    'leave-creator-enrollment',
                                  ),
                                  onPressed: controller.canChangeEnrollment
                                      ? () => _changeEnrollment(false)
                                      : null,
                                  child: Text(copy(CreatorRewardText.leave)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        copy(CreatorRewardText.headline),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(copy(CreatorRewardText.intro)),
                      const SizedBox(height: 20),
                      if (e.available)
                        e.program != null &&
                                (controller.authorityFresh ||
                                    controller.loading)
                            ? _programCard(context, e.program!, e.snapshotAt!)
                            : Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Text(
                                  common(RegistrationRewardText.programUnknown),
                                ),
                              ),
                      const SizedBox(height: 20),
                      Text(
                        copy(CreatorRewardText.history),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      if (!controller.loading && controller.items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(copy(CreatorRewardText.historyEmpty)),
                        ),
                      for (final reward in controller.items)
                        _historyCard(context, reward),
                      if (controller.hasMore)
                        TextButton(
                          key: const ValueKey('more-creator-rewards'),
                          onPressed: controller.loading || controller.submitting
                              ? null
                              : () => controller.load(more: true),
                          child: Text(copy(CreatorRewardText.loadMore)),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _programCard(
    BuildContext context,
    SocialCreatorProgram program,
    DateTime observed,
  ) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.creatorReward;
    final common = strings.registrationReward;
    String value(CreatorRewardText key, String v) =>
        copy(key, values: {'value': v});
    return Card(
      key: const ValueKey('creator-program-rules'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              common(RegistrationRewardText.programTitle),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(common(RegistrationRewardText.potential)),
            const SizedBox(height: 12),
            Text(
              value(
                CreatorRewardText.revision,
                _number(context, program.revision),
              ),
            ),
            Text(
              value(
                CreatorRewardText.published,
                formatIndiaInstant(context, program.publishedAt),
              ),
            ),
            Text(
              common(
                RegistrationRewardText.observedAt,
                values: {'value': formatIndiaInstant(context, observed)},
              ),
            ),
            const SizedBox(height: 12),
            Text(
              value(
                CreatorRewardText.minimumView,
                _duration(context, program.minimumViewSeconds),
              ),
            ),
            Text(
              value(
                CreatorRewardText.expiryDuration,
                _duration(context, program.expirySeconds),
              ),
            ),
            Text(
              value(
                CreatorRewardText.dailyLimit,
                _number(context, program.dailyPointsCap),
              ),
            ),
            Text(copy(CreatorRewardText.dailyReset)),
            for (final rule in program.rules) ...[
              const Divider(height: 24),
              Text(
                '${copy(_source(rule.sourceKind))} · ${copy(_metric(rule.metric))}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                value(
                  CreatorRewardText.threshold,
                  _number(context, rule.threshold),
                ),
              ),
              Text(
                value(
                  CreatorRewardText.possibleAward,
                  _number(context, rule.points),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (program.rules.any(
              (r) => r.metric == 'SUBSCRIBER_CONVERSION',
            )) ...[
              Text(copy(CreatorRewardText.acceptedFollows)),
              const SizedBox(height: 8),
            ],
            Text(copy(CreatorRewardText.conditions)),
            const SizedBox(height: 8),
            Text(common(RegistrationRewardText.originalTerms)),
          ],
        ),
      ),
    );
  }

  Widget _historyCard(BuildContext context, SocialCreatorReward reward) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.creatorReward;
    String value(CreatorRewardText key, String v) =>
        copy(key, values: {'value': v});
    return Card(
      key: ValueKey('creator-reward-${reward.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  reward.applied ? Icons.stars_rounded : Icons.schedule_rounded,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    value(
                      CreatorRewardText.points,
                      _number(context, reward.points),
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${copy(_source(reward.sourceKind))} · ${copy(_metric(reward.metric))}',
            ),
            Text(
              value(
                CreatorRewardText.actors,
                _number(context, reward.actorCount),
              ),
            ),
            Text(
              value(
                CreatorRewardText.threshold,
                _number(context, reward.threshold),
              ),
            ),
            Text(copy(_state(reward.state))),
            const SizedBox(height: 8),
            Text(
              value(
                CreatorRewardText.earnedAt,
                formatIndiaInstant(context, reward.earnedAt),
              ),
            ),
            Text(
              strings.registrationReward(
                RegistrationRewardText.expiry,
                values: {
                  'value': formatIndiaInstant(context, reward.expiresAt),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _number(BuildContext context, int value) =>
    MaterialLocalizations.of(context).formatDecimal(value);
String _duration(BuildContext context, int seconds) {
  final strings = Planext4uLocalizations.of(context);
  final (unit, singular, plural) = seconds % 86400 == 0
      ? (86400, CreatorRewardText.day, RegistrationRewardText.days)
      : seconds % 3600 == 0
      ? (3600, CreatorRewardText.hour, RegistrationRewardText.hours)
      : seconds % 60 == 0
      ? (60, CreatorRewardText.minute, RegistrationRewardText.minutes)
      : (1, CreatorRewardText.second, RegistrationRewardText.seconds);
  final count = seconds ~/ unit;
  final values = {'value': _number(context, count)};
  return count == 1
      ? strings.creatorReward(singular, values: values)
      : strings.registrationReward(plural, values: values);
}

CreatorRewardText _metric(String value) => switch (value) {
  'QUALIFIED_VIEW' => CreatorRewardText.metricViews,
  'LIKE' => CreatorRewardText.metricLikes,
  'COMMENT' => CreatorRewardText.metricComments,
  'SHARE' => CreatorRewardText.metricShares,
  _ => CreatorRewardText.metricFollowers,
};
CreatorRewardText _source(String value) => switch (value) {
  'POST' => CreatorRewardText.sourcePosts,
  'REEL' => CreatorRewardText.sourceReels,
  _ => CreatorRewardText.sourceCreator,
};
CreatorRewardText _state(String value) => switch (value) {
  'APPLIED' => CreatorRewardText.stateApplied,
  'WAITING_BUDGET' => CreatorRewardText.stateBudget,
  'EXPIRED' => CreatorRewardText.stateExpired,
  'REJECTED' => CreatorRewardText.stateRejected,
  'REQUIRES_REVIEW' => CreatorRewardText.stateReview,
  _ => CreatorRewardText.statePending,
};
