import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'social_recipients.dart';

final class SocialRecipientPickerScreen extends StatefulWidget {
  const SocialRecipientPickerScreen({required this.remote, super.key});
  final SocialRecipientRemote remote;
  @override
  State<SocialRecipientPickerScreen> createState() =>
      _SocialRecipientPickerScreenState();
}

class _SocialRecipientPickerScreenState
    extends State<SocialRecipientPickerScreen>
    with WidgetsBindingObserver {
  late SocialRecipientController controller;
  final input = TextEditingController();
  Timer? _debounce;
  @override
  void initState() {
    super.initState();
    controller = SocialRecipientController(widget.remote)
      ..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_changed);
    controller.dispose();
    input.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _debounce?.cancel();
    if (state == AppLifecycleState.resumed) {
      unawaited(controller.resume());
    } else {
      controller.suspend();
    }
  }

  void _query(String value) {
    _debounce?.cancel();
    controller.changeQuery(value);
    if (controller.canSearch) {
      _debounce = Timer(
        const Duration(milliseconds: 350),
        () => controller.search(),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New message')),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                key: const ValueKey('recipient-search'),
                controller: input,
                onChanged: _query,
                onSubmitted: (_) {
                  _debounce?.cancel();
                  unawaited(controller.search());
                },
                textInputAction: TextInputAction.search,
                maxLength: 64,
                decoration: const InputDecoration(
                  labelText: 'Name or @handle',
                  hintText: 'Search for someone you know',
                  prefixIcon: Icon(Icons.search),
                  counterText: '',
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Private accounts appear when you have permission. Message requests need the recipient’s acceptance.',
              ),
            ),
            if (controller.loading) const LinearProgressIndicator(),
            Expanded(
              child: !controller.canSearch
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Enter at least 3 characters of a name or handle.',
                        ),
                      ),
                    )
                  : controller.message != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              controller.message!,
                              textAlign: TextAlign.center,
                            ),
                            TextButton(
                              onPressed: () => controller.search(),
                              child: const Text('Retry search'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : controller.items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          controller.loading
                              ? 'Searching…'
                              : controller.searched
                              ? 'No matching people. Try another name or handle.'
                              : 'Ready to search.',
                        ),
                      ),
                    )
                  : ListView.builder(
                      key: const ValueKey('recipient-results'),
                      padding: const EdgeInsets.all(12),
                      itemCount:
                          controller.items.length +
                          (controller.nextCursor.isNotEmpty ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == controller.items.length) {
                          return TextButton(
                            onPressed: controller.loading
                                ? null
                                : () => controller.search(more: true),
                            child: const Text('Show more people'),
                          );
                        }
                        final entry = controller.items[index];
                        return Card(
                          child: ListTile(
                            key: ValueKey('recipient-${entry.profileId}'),
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_outline),
                            ),
                            title: Text(entry.displayName),
                            subtitle: Text(
                              '@${entry.handle}\n${entry.actionLabel}',
                            ),
                            isThreeLine: true,
                            trailing: entry.verified
                                ? const Icon(
                                    Icons.verified,
                                    semanticLabel: 'Verified profile',
                                  )
                                : const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).pop(entry),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Entry authority is loaded separately from the richer existing profile card.
/// No button appears for an unknown/private/self/blocked/deleted recipient.
final class SocialProfileMessageButton extends StatefulWidget {
  const SocialProfileMessageButton({
    required this.remote,
    required this.profileId,
    required this.onSelected,
    this.authorityRevision = '',
    super.key,
  });
  final SocialRecipientRemote remote;
  final String profileId;
  final String authorityRevision;
  final Future<void> Function(SocialRecipientEntry) onSelected;
  @override
  State<SocialProfileMessageButton> createState() =>
      _SocialProfileMessageButtonState();
}

class _SocialProfileMessageButtonState extends State<SocialProfileMessageButton>
    with WidgetsBindingObserver {
  SocialRecipientEntry? _entry;
  bool _busy = false, _failed = false, _active = true;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant SocialProfileMessageButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId ||
        oldWidget.remote != widget.remote ||
        oldWidget.authorityRevision != widget.authorityRevision) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _generation++;
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      unawaited(_load());
    } else if (mounted) {
      setState(() {
        _entry = null;
        _busy = false;
      });
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _entry = null;
    _failed = false;
    try {
      final entry = await widget.remote.entry(widget.profileId);
      if (!mounted || !_active || generation != _generation) return;
      setState(() => _entry = entry);
    } catch (error) {
      if (!mounted || !_active || generation != _generation) return;
      setState(
        () => _failed =
            !(error is ApiFailure &&
                const {403, 404}.contains(error.statusCode)),
      );
    }
  }

  Future<void> _open() async {
    final entry = _entry;
    if (entry == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.onSelected(entry);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_load());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return TextButton.icon(
        onPressed: _load,
        icon: const Icon(Icons.refresh),
        label: const Text('Retry messaging availability'),
      );
    }
    final entry = _entry;
    if (entry == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: const ValueKey('message-profile'),
      onPressed: _busy ? null : _open,
      icon: const Icon(Icons.chat_bubble_outline),
      label: Text(_busy ? 'Opening…' : entry.actionLabel),
    );
  }
}
