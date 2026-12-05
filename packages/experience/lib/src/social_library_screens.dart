import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'social_library.dart';
import 'social_visual.dart';
import 'social_visual_screens.dart';

final class SocialLibraryScreen extends StatefulWidget {
  const SocialLibraryScreen({
    required this.remote,
    this.kind = SocialLibraryKind.collections,
    this.collectionId,
    this.postToAddId,
    super.key,
  });
  final SocialLibraryRemote remote;
  final SocialLibraryKind kind;
  final String? collectionId, postToAddId;
  @override
  State<SocialLibraryScreen> createState() => _SocialLibraryScreenState();
}

class _SocialLibraryScreenState extends State<SocialLibraryScreen>
    with WidgetsBindingObserver {
  late final SocialLibraryController controller;
  Timer? _timer;
  bool _active = true;
  @override
  void initState() {
    super.initState();
    controller = SocialLibraryController(
      remote: widget.remote,
      kind: widget.kind,
      collectionId: widget.collectionId,
    )..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    unawaited(controller.load());
    _poll();
  }

  void _poll() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_active &&
          mounted &&
          ModalRoute.of(context)?.isCurrent != false &&
          !controller.loading &&
          !controller.submitting) {
        unawaited(controller.load());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      unawaited(controller.resume());
      _poll();
    } else {
      _timer?.cancel();
      controller.suspend();
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_changed);
    controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _CollectionNameDialog(),
    );
    if (name != null && mounted) await controller.create(name);
  }

  Future<void> _select(SocialCollection collection) async {
    final postId = widget.postToAddId;
    if (postId != null) {
      if (await controller.setPost(collection.id, postId, true) &&
          mounted &&
          _active) {
        Navigator.of(context).pop();
      }
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SocialLibraryScreen(
            remote: widget.remote,
            kind: SocialLibraryKind.collection,
            collectionId: collection.id,
          ),
        ),
      );
      if (mounted) unawaited(controller.load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.kind) {
      SocialLibraryKind.collections =>
        widget.postToAddId == null ? 'My collections' : 'Add to collection',
      SocialLibraryKind.collection =>
        controller.collection?.name ?? 'Collection',
      SocialLibraryKind.requests => 'Follow requests',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (widget.kind == SocialLibraryKind.collections)
            IconButton(
              key: const ValueKey('library-create-collection'),
              tooltip: 'Create collection',
              onPressed: controller.submitting ? null : _create,
              icon: const Icon(Icons.add),
            ),
          IconButton(
            tooltip: 'Refresh community content',
            onPressed: controller.loading ? null : controller.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        child: RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (controller.loading || controller.submitting)
                const LinearProgressIndicator(),
              if (controller.message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    controller.message!,
                    key: const ValueKey('library-message'),
                  ),
                ),
              if (widget.kind == SocialLibraryKind.collections) ...[
                const Text(
                  'Collections are private to you. Posts remain available only while their authors allow access.',
                ),
                for (final collection in controller.collections)
                  ListTile(
                    key: ValueKey('collection-${collection.id}'),
                    leading: const Icon(Icons.collections_bookmark_outlined),
                    title: Text(collection.name),
                    trailing: const Icon(Icons.chevron_right),
                    enabled: !controller.submitting,
                    onTap: () => _select(collection),
                  ),
                if (!controller.loading &&
                    controller.collections.isEmpty &&
                    controller.message == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Create a collection to organize posts from your community.',
                    ),
                  ),
              ],
              if (widget.kind == SocialLibraryKind.requests) ...[
                for (final request in controller.requests)
                  ListTile(
                    key: ValueKey('follow-request-${request.id}'),
                    title: Text(request.displayName),
                    subtitle: Text('@${request.handle}'),
                    trailing: FilledButton(
                      key: ValueKey('accept-follow-${request.id}'),
                      onPressed: controller.submitting
                          ? null
                          : () => controller.accept(request),
                      child: const Text('Accept'),
                    ),
                  ),
                if (!controller.loading &&
                    controller.requests.isEmpty &&
                    controller.message == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No pending follow requests.'),
                  ),
              ],
              if (widget.kind == SocialLibraryKind.collection) ...[
                for (final post in controller.posts)
                  Card(
                    key: ValueKey('collection-post-${post.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.author.displayName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text('@${post.author.handle}'),
                          const SizedBox(height: 8),
                          Text(post.body),
                          if (post.published)
                            SocialPostMediaButton(
                              remote: widget.remote is SocialVisualProvider
                                  ? (widget.remote as SocialVisualProvider)
                                        .visualMedia
                                  : null,
                              postId: post.id,
                              assetIds: post.mediaAssetIds,
                            ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            key: ValueKey('remove-collection-post-${post.id}'),
                            onPressed: controller.submitting
                                ? null
                                : () => controller.setPost(
                                    widget.collectionId!,
                                    post.id,
                                    false,
                                  ),
                            icon: const Icon(Icons.bookmark_remove_outlined),
                            label: const Text('Remove from collection'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!controller.loading &&
                    controller.posts.isEmpty &&
                    controller.message == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No available posts in this collection. Posts may have been removed or their access changed.',
                    ),
                  ),
              ],
              if (controller.nextCursor.isNotEmpty)
                TextButton(
                  onPressed: controller.loading
                      ? null
                      : () => controller.load(refresh: false),
                  child: const Text('Load more'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _CollectionNameDialog extends StatefulWidget {
  const _CollectionNameDialog();
  @override
  State<_CollectionNameDialog> createState() => _CollectionNameDialogState();
}

class _CollectionNameDialogState extends State<_CollectionNameDialog> {
  final text = TextEditingController();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New collection'),
    content: TextField(
      controller: text,
      autofocus: true,
      maxLength: 80,
      decoration: const InputDecoration(labelText: 'Collection name'),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: text.text.trim().runes.length < 2
            ? null
            : () => Navigator.of(context).pop(text.text.trim()),
        child: const Text('Create'),
      ),
    ],
  );
}
