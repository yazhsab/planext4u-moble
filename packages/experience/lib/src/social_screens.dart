import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'social.dart';
import 'customer_advertising.dart';
import 'social_recipients.dart';
import 'social_recipient_screens.dart';
import 'social_visual.dart';
import 'social_visual_screens.dart';
import 'social_avatar.dart';
import 'social_avatar_screens.dart';
import 'social_library.dart';
import 'social_library_screens.dart';
import 'social_profile_owner_screens.dart';

final class CustomerSocialScreen extends StatefulWidget {
  const CustomerSocialScreen({
    required this.controller,
    this.initialPostId,
    this.onOpenCommunity,
    this.onMessageRecipient,
    this.advertisementBuilder,
    super.key,
  });

  final CustomerAdvertisementBuilder? advertisementBuilder;
  final SocialController controller;
  final String? initialPostId;
  final VoidCallback? onOpenCommunity;
  final Future<void> Function(SocialRecipientEntry)? onMessageRecipient;

  @override
  State<CustomerSocialScreen> createState() => _CustomerSocialScreenState();
}

class _CustomerSocialScreenState extends State<CustomerSocialScreen> {
  bool _openedInitialPost = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.state.status == SocialExperienceStatus.idle) {
      unawaited(widget.controller.loadFeed());
    }
    if (widget.initialPostId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openComments(widget.initialPostId!));
      });
    }
  }

  @override
  void didUpdateWidget(CustomerSocialScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Socio'),
        actions: [
          if (widget.controller.socialOwnerProfile != null)
            IconButton(
              key: const ValueKey('social-owner-settings'),
              tooltip: 'My social profile and privacy',
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SocialOwnerProfileScreen(
                      remote: widget.controller.socialOwnerProfile!,
                    ),
                  ),
                );
                if (mounted) await widget.controller.loadFeed();
              },
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          if (widget.controller.socialLibrary != null) ...[
            IconButton(
              key: const ValueKey('social-collections'),
              tooltip: 'My collections',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SocialLibraryScreen(
                    remote: widget.controller.socialLibrary!,
                  ),
                ),
              ),
              icon: const Icon(Icons.collections_bookmark_outlined),
            ),
            IconButton(
              key: const ValueKey('social-follow-requests'),
              tooltip: 'Follow requests',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SocialLibraryScreen(
                    remote: widget.controller.socialLibrary!,
                    kind: SocialLibraryKind.requests,
                  ),
                ),
              ),
              icon: const Icon(Icons.person_add_alt_outlined),
            ),
          ],
          IconButton(
            tooltip: 'Refresh Socio feed',
            onPressed: state.loading ? null : widget.controller.loadFeed,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        maxWidth: 720,
        child: SafeArea(child: _body(state)),
      ),
    );
  }

  Widget _actions(SocialState state) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            key: const ValueKey('create-social-post'),
            onPressed: state.submitting ? null : _compose,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Create post'),
          ),
          if (widget.onOpenCommunity case final openCommunity?) ...[
            const SizedBox(height: 8),
            Material(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(Planext4uRadii.control),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                key: const ValueKey('social-community-entry'),
                onTap: openCommunity,
                leading: const Planext4uIconTile(
                  Icons.play_circle_outline_rounded,
                  size: 34,
                ),
                title: const Text('Stories, reels and messages'),
                trailing: const ExcludeSemantics(
                  child: Icon(Icons.chevron_right_rounded),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _body(SocialState state) {
    if (state.loading && state.items.isEmpty) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Loading Socio',
        message: 'Finding trusted updates from your community.',
      );
    }
    if (state.status == SocialExperienceStatus.failure && state.items.isEmpty) {
      return Planext4uStatePanel(
        state: Planext4uViewState.error,
        title: 'Socio is unavailable',
        message: state.message ?? 'The community feed could not be loaded.',
        actionLabel: 'Try again',
        onAction: widget.controller.loadFeed,
      );
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: widget.controller.loadFeed,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _actions(state),
            const Planext4uStatePanel(
              state: Planext4uViewState.empty,
              emptyIcon: Icons.forum_outlined,
              title: 'Your Socio feed is ready',
              message: 'Follow local people or create the first update.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: widget.controller.loadFeed,
      child: ListView.builder(
        key: const ValueKey('social-feed'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount:
            1 +
            state.items.length +
            (state.canLoadMore || state.message != null || state.submitting
                ? 1
                : 0) +
            (widget.advertisementBuilder == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (index == 0) return _actions(state);
          index--;
          if (widget.advertisementBuilder != null) {
            if (index == 0) {
              return widget.advertisementBuilder!(
                context,
                CustomerAdvertisingPlacement.socialFeed,
              );
            }
            index--;
          }
          if (index < state.items.length) {
            final post = state.items[index];
            return _SocialPostCard(
              key: ValueKey('social-post-${post.id}'),
              post: post,
              visualMedia: widget.controller.visualMedia,
              avatars: widget.controller.socialAvatars,
              disabled: state.submitting,
              onLike: () => widget.controller.toggleLike(post),
              onSave: () => widget.controller.toggleSave(post),
              onCollection:
                  widget.controller.socialLibrary == null || !post.published
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SocialLibraryScreen(
                          remote: widget.controller.socialLibrary!,
                          postToAddId: post.id,
                        ),
                      ),
                    ),
              onComments: () => _openComments(post.id),
              onReport: () => _report(post),
              onProfile: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SocialProfileScreen(
                    controller: widget.controller,
                    profileId: post.author.id,
                    onMessageRecipient: widget.onMessageRecipient,
                  ),
                ),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            child: Column(
              children: [
                if (state.submitting) const LinearProgressIndicator(),
                if (state.message != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state.message!,
                      key: const ValueKey('social-message'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (state.canLoadMore)
                  TextButton(
                    onPressed: state.loading
                        ? null
                        : () => widget.controller.loadFeed(refresh: false),
                    child: const Text('Load more'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _compose() async {
    final body = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const _ComposeSocialScreen()),
    );
    if (body != null) await widget.controller.createPost(body);
  }

  Future<void> _openComments(String postId) async {
    if (_openedInitialPost && widget.initialPostId == postId) return;
    if (widget.initialPostId == postId) _openedInitialPost = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SocialCommentsScreen(controller: widget.controller, postId: postId),
      ),
    );
    widget.controller.closeComments();
  }

  Future<void> _report(SocialPost post) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Report this post'),
        children: [
          for (final option in const {
            'SPAM': 'Spam or misleading',
            'HARASSMENT': 'Harassment',
            'UNSAFE': 'Unsafe content',
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(option.value),
              ),
            ),
        ],
      ),
    );
    if (reason != null) await widget.controller.report(post.id, reason);
  }
}

final class _ComposeSocialScreen extends StatefulWidget {
  const _ComposeSocialScreen();

  @override
  State<_ComposeSocialScreen> createState() => _ComposeSocialScreenState();
}

class _ComposeSocialScreenState extends State<_ComposeSocialScreen> {
  final _text = TextEditingController();

  Future<void> _submit() async {
    final value = _text.text.trim();
    if (value.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (mounted) Navigator.of(context).pop(value);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Socio post')),
    body: Planext4uReadingPane(
      maxWidth: 720,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Planext4uSpacing.x4),
          children: [
            TextField(
              key: const ValueKey('social-post-body'),
              controller: _text,
              autofocus: true,
              minLines: 5,
              maxLines: 10,
              maxLength: 2000,
              decoration: const InputDecoration(
                hintText: 'Share a useful update with your community',
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x3),
            FilledButton.icon(
              key: const ValueKey('submit-social-post'),
              onPressed: _submit,
              icon: const Icon(Icons.send_outlined),
              label: const Text('Post'),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _SocialPostCard extends StatelessWidget {
  const _SocialPostCard({
    required this.post,
    this.visualMedia,
    this.avatars,
    required this.disabled,
    required this.onLike,
    required this.onSave,
    this.onCollection,
    required this.onComments,
    required this.onReport,
    required this.onProfile,
    super.key,
  });

  final SocialPost post;
  final SocialVisualRemote? visualMedia;
  final SocialAvatarReader? avatars;
  final bool disabled;
  final VoidCallback onLike;
  final VoidCallback onSave;
  final VoidCallback? onCollection;
  final VoidCallback onComments;
  final VoidCallback onReport;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(
      Planext4uSpacing.x3,
      Planext4uSpacing.x3,
      Planext4uSpacing.x3,
      0,
    ),
    child: Padding(
      padding: const EdgeInsets.all(Planext4uSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.sponsored)
            Padding(
              padding: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
              child: Text(
                post.sponsorLabel.isEmpty ? 'Sponsored' : post.sponsorLabel,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: ValueKey('profile-${post.author.id}'),
                  onTap: onProfile,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SocialProfileAvatar(
                          profileId: post.author.id,
                          avatarAssetId: post.author.avatarAssetId,
                          reader: avatars,
                          label: post.author.displayName,
                        ),
                        const SizedBox(width: Planext4uSpacing.x3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      post.author.displayName,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                  ),
                                  if (post.author.verified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified,
                                      size: 17,
                                      semanticLabel: 'Verified profile',
                                    ),
                                  ],
                                  if (post.author.isPrivate) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.lock_outline,
                                      size: 16,
                                      semanticLabel: 'Private profile',
                                    ),
                                  ],
                                ],
                              ),
                              Text('@${post.author.handle}'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Post options',
                enabled: !disabled && post.allowedActions.contains('REPORT'),
                onSelected: (_) => onReport(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'report', child: Text('Report post')),
                ],
              ),
            ],
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Text(post.body),
          if (post.published)
            SocialPostMediaButton(
              remote: visualMedia,
              postId: post.id,
              assetIds: post.mediaAssetIds,
            ),
          if (post.hashtags.isNotEmpty) ...[
            const SizedBox(height: Planext4uSpacing.x2),
            Text(
              post.hashtags.map((value) => '#$value').join(' '),
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ],
          if (!post.published) ...[
            const SizedBox(height: Planext4uSpacing.x3),
            Chip(
              avatar: const Icon(Icons.shield_outlined, size: 18),
              label: Text(
                post.pendingReview ? 'Pending moderation review' : 'Removed',
              ),
            ),
            if (post.moderationReason.isNotEmpty)
              Text(
                post.moderationReason,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          const Divider(height: Planext4uSpacing.x5),
          Wrap(
            spacing: Planext4uSpacing.x1,
            children: [
              if (onCollection != null)
                IconButton(
                  key: ValueKey('add-collection-${post.id}'),
                  tooltip: 'Add to collection',
                  onPressed: disabled ? null : onCollection,
                  icon: const Icon(Icons.playlist_add),
                ),
              TextButton.icon(
                key: ValueKey('like-${post.id}'),
                onPressed: !disabled && post.allowedActions.contains('LIKE')
                    ? onLike
                    : null,
                icon: Icon(post.liked ? Icons.favorite : Icons.favorite_border),
                label: Text('${post.likeCount}'),
              ),
              TextButton.icon(
                key: ValueKey('comments-${post.id}'),
                onPressed: post.allowedActions.contains('COMMENT')
                    ? onComments
                    : null,
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text('${post.commentCount}'),
              ),
              TextButton.icon(
                key: ValueKey('save-${post.id}'),
                onPressed: !disabled && post.allowedActions.contains('SAVE')
                    ? onSave
                    : null,
                icon: Icon(post.saved ? Icons.bookmark : Icons.bookmark_border),
                label: Text(post.saved ? 'Saved' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

final class SocialProfileScreen extends StatefulWidget {
  const SocialProfileScreen({
    required this.controller,
    required this.profileId,
    this.onMessageRecipient,
    super.key,
  });

  final SocialController controller;
  final String profileId;
  final Future<void> Function(SocialRecipientEntry)? onMessageRecipient;

  @override
  State<SocialProfileScreen> createState() => _SocialProfileScreenState();
}

class _SocialProfileScreenState extends State<SocialProfileScreen> {
  SocialProfile? _profile;
  Object? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      _profile = await widget.controller.profile(widget.profileId);
      _failure = null;
    } catch (error) {
      _failure = error;
    }
    if (mounted) setState(() {});
  }

  Future<void> _follow() async {
    await _run(() => widget.controller.followProfile(widget.profileId));
  }

  Future<void> _relationship(String action) async {
    if (action == 'BLOCK') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Block this profile?'),
          content: const Text(
            'Following, messaging, presence and calling access will stop immediately.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('confirm-profile-block'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Block'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _run(
      () => widget.controller.setProfileRelationship(widget.profileId, action),
    );
  }

  Future<void> _run(Future<SocialProfile> Function() action) async {
    setState(() => _busy = true);
    try {
      _profile = await action();
      _failure = null;
    } catch (error) {
      _failure = error;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Socio profile')),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: profile == null
              ? Center(
                  child: _failure == null
                      ? const CircularProgressIndicator()
                      : Planext4uStatePanel(
                          state: Planext4uViewState.error,
                          title: 'Profile unavailable',
                          message:
                              'It may be private, blocked or no longer active.',
                          actionLabel: 'Retry',
                          onAction: _load,
                        ),
                )
              : ListView(
                  padding: const EdgeInsets.all(Planext4uSpacing.x5),
                  children: [
                    Center(
                      child: SocialProfileAvatar(
                        profileId: profile.id,
                        avatarAssetId: profile.relationship == 'BLOCKED'
                            ? ''
                            : profile.avatarAssetId,
                        reader: widget.controller.socialAvatars,
                        label: profile.displayName,
                        diameter: 84,
                      ),
                    ),
                    const SizedBox(height: Planext4uSpacing.x3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          profile.displayName,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        if (profile.verified) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.verified,
                            semanticLabel: 'Verified profile',
                          ),
                        ],
                      ],
                    ),
                    Text('@${profile.handle}', textAlign: TextAlign.center),
                    if (profile.isPrivate)
                      const Chip(
                        avatar: Icon(Icons.lock_outline, size: 18),
                        label: Text('Private account'),
                      ),
                    if (profile.bio.isNotEmpty) ...[
                      const SizedBox(height: Planext4uSpacing.x3),
                      Text(profile.bio, textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: Planext4uSpacing.x4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _ProfileMetric(
                          label: 'Followers',
                          value: profile.followerCount,
                        ),
                        _ProfileMetric(
                          label: 'Following',
                          value: profile.followingCount,
                        ),
                        _ProfileMetric(
                          label: 'Relationship',
                          value: profile.relationship,
                        ),
                      ],
                    ),
                    const SizedBox(height: Planext4uSpacing.x4),
                    if (_busy) const LinearProgressIndicator(),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Planext4uSpacing.x2,
                      runSpacing: Planext4uSpacing.x2,
                      children: [
                        if (widget.onMessageRecipient != null &&
                            widget.controller.socialRecipients != null &&
                            profile.relationship != 'SELF' &&
                            profile.relationship != 'BLOCKED')
                          SocialProfileMessageButton(
                            remote: widget.controller.socialRecipients!,
                            profileId: profile.id,
                            authorityRevision:
                                '${profile.relationship}:${profile.isPrivate}:${profile.followerCount}:${profile.followingCount}',
                            onSelected: widget.onMessageRecipient!,
                          ),
                        if (profile.allowedActions.contains('FOLLOW'))
                          FilledButton.icon(
                            key: const ValueKey('follow-profile'),
                            onPressed: _busy ? null : _follow,
                            icon: const Icon(Icons.person_add_alt_1),
                            label: Text(
                              profile.isPrivate
                                  ? 'Request to follow'
                                  : 'Follow',
                            ),
                          ),
                        if (profile.allowedActions.contains('MUTE'))
                          OutlinedButton.icon(
                            key: const ValueKey('mute-profile'),
                            onPressed: _busy
                                ? null
                                : () => _relationship('MUTE'),
                            icon: const Icon(Icons.volume_off_outlined),
                            label: const Text('Mute'),
                          ),
                        if (profile.allowedActions.contains('UNMUTE'))
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _relationship('UNMUTE'),
                            icon: const Icon(Icons.volume_up_outlined),
                            label: const Text('Unmute'),
                          ),
                        if (profile.allowedActions.contains('BLOCK'))
                          OutlinedButton.icon(
                            key: const ValueKey('block-profile'),
                            onPressed: _busy
                                ? null
                                : () => _relationship('BLOCK'),
                            icon: const Icon(Icons.block),
                            label: const Text('Block'),
                          ),
                        if (profile.allowedActions.contains('UNBLOCK'))
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _relationship('UNBLOCK'),
                            icon: const Icon(Icons.person_add_alt),
                            label: const Text('Unblock'),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

final class _ProfileMetric extends StatelessWidget {
  const _ProfileMetric({required this.label, required this.value});
  final String label;
  final Object value;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('$value', style: Theme.of(context).textTheme.titleMedium),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

final class SocialCommentsScreen extends StatefulWidget {
  const SocialCommentsScreen({
    required this.controller,
    required this.postId,
    super.key,
  });

  final SocialController controller;
  final String postId;

  @override
  State<SocialCommentsScreen> createState() => _SocialCommentsScreenState();
}

class _SocialCommentsScreenState extends State<SocialCommentsScreen> {
  final _body = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.openComments(widget.postId));
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _body.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    final body = _body.text.trim();
    if (body.isEmpty) return;
    await widget.controller.createComment(body);
    if (widget.controller.state.status != SocialExperienceStatus.failure) {
      _body.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return Scaffold(
      appBar: AppBar(title: const Text('Comments')),
      body: Planext4uReadingPane(
        maxWidth: 720,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: state.loading && state.comments.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : state.comments.isEmpty
                    ? const Planext4uStatePanel(
                        state: Planext4uViewState.empty,
                        title: 'No comments yet',
                        message: 'Start a respectful conversation.',
                      )
                    : ListView.builder(
                        key: const ValueKey('social-comments'),
                        padding: const EdgeInsets.all(Planext4uSpacing.x3),
                        itemCount: state.comments.length,
                        itemBuilder: (context, index) {
                          final comment = state.comments[index];
                          return Padding(
                            padding: EdgeInsets.only(
                              left: comment.depth * Planext4uSpacing.x4,
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  comment.author.displayName.characters.first,
                                ),
                              ),
                              title: Text(comment.author.displayName),
                              subtitle: Text(comment.body),
                            ),
                          );
                        },
                      ),
              ),
              if (state.message != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(state.message!),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Planext4uSpacing.x3,
                  Planext4uSpacing.x2,
                  Planext4uSpacing.x3,
                  Planext4uSpacing.x3,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('social-comment-body'),
                        controller: _body,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          hintText: 'Add a respectful comment',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton.filled(
                      key: const ValueKey('submit-social-comment'),
                      tooltip: 'Post comment',
                      onPressed: state.submitting ? null : _submit,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
