import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'social_profile_owner.dart';
import 'social_avatar.dart';
import 'social_avatar_screens.dart';

final class SocialOwnerProfileScreen extends StatefulWidget {
  const SocialOwnerProfileScreen({required this.remote, super.key});
  final SocialOwnerProfileRemote remote;
  @override
  State<SocialOwnerProfileScreen> createState() =>
      _SocialOwnerProfileScreenState();
}

class _SocialOwnerProfileScreenState extends State<SocialOwnerProfileScreen> {
  final _name = TextEditingController(), _bio = TextEditingController();
  final _keys = <String, String>{};
  SocialOwnerProfile? _current;
  SocialAvatarReader? _avatarReader;
  bool _private = true, _loading = true, _saving = false, _avatarBusy = false;
  String? _stagedAvatarId;
  int _generation = 0;
  String? _error, _message;
  @override
  void initState() {
    super.initState();
    _setAvatarReader();
    unawaited(_load());
  }

  void _setAvatarReader() {
    final remote = widget.remote;
    _avatarReader = remote is SocialAvatarReaderProvider
        ? (remote as SocialAvatarReaderProvider).socialAvatars
        : null;
  }

  @override
  void didUpdateWidget(SocialOwnerProfileScreen old) {
    super.didUpdateWidget(old);
    if (old.remote != widget.remote) {
      _generation++;
      _saving = false;
      _avatarBusy = false;
      _current = null;
      _keys.clear();
      _setAvatarReader();
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _generation++;
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _accept(SocialOwnerProfile value) {
    _current = value;
    _name.text = value.profile.displayName;
    _bio.text = value.profile.bio;
    _private = value.profile.isPrivate;
    _stagedAvatarId = null;
  }

  Future<void> _load() async {
    if (_saving) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final value = await widget.remote.current();
      if (!mounted || generation != _generation) return;
      setState(() => _accept(value));
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = 'Your social profile could not be loaded. Retry.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    final current = _current;
    if (current == null || _saving || _loading || _avatarBusy) return;
    final name = _name.text.trim(), bio = _bio.text.trim();
    if (name.runes.length < 2 ||
        name.runes.length > 80 ||
        bio.runes.length > 500) {
      setState(
        () => _error =
            'Use a display name of 2–80 characters and a bio up to 500 characters.',
      );
      return;
    }
    // Making existing posts public is an explicit decision, never a field default.
    if (current.profile.isPrivate && !_private) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Make your social profile public?'),
          content: const Text(
            'Your published posts, stories and reels become visible to other community members. Existing blocks still apply.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep private'),
            ),
            FilledButton(
              key: const ValueKey('confirm-public-profile'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Make public'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || _current != current) return;
    }
    final stagedAvatar = _stagedAvatarId;
    final fingerprint = jsonEncode([
      current.revision,
      name,
      bio,
      _private,
      stagedAvatar,
    ]);
    final key = _keys.putIfAbsent(fingerprint, IdempotencyKey.generate);
    final generation = ++_generation;
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final value = await widget.remote.save(
        current,
        displayName: name,
        bio: bio,
        isPrivate: _private,
        key: key,
        avatarAssetId: stagedAvatar,
      );
      if (!mounted || generation != _generation) return;
      if (stagedAvatar != null && value.profile.avatarAssetId.isNotEmpty) {
        final uploader = SocialAvatarUploadScope.maybeOf(context);
        if (uploader != null) {
          try {
            await uploader.acknowledge(value.profile.avatarAssetId);
          } catch (_) {}
        }
        if (!mounted || generation != _generation) return;
      }
      _keys.remove(fingerprint);
      setState(() {
        _accept(value);
        _message = value.profile.isPrivate
            ? 'Profile saved. Your posts remain private.'
            : 'Profile saved. Your published posts are public.';
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = error is ApiConflictFailure
              ? 'Your profile changed. Reload the current profile before saving.'
              : error is ApiFailure
              ? error.message
              : 'The profile could not be saved. Retry with the same details.',
        );
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My social profile')),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: _current == null
            ? Center(
                child: _loading
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error ?? 'Social profile unavailable'),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('@${_current!.profile.handle}'),
                  if (_avatarReader != null)
                    SocialAvatarEditor(
                      profileId: _current!.profile.id,
                      avatarAssetId: _current!.profile.avatarAssetId,
                      enabled: !_loading && !_saving,
                      reader: _avatarReader!,
                      onChanged: (id) => setState(() => _stagedAvatarId = id),
                      onBusyChanged: (busy) {
                        if (mounted) setState(() => _avatarBusy = busy);
                      },
                    ),
                  if (_loading || _saving) const LinearProgressIndicator(),
                  TextField(
                    key: const ValueKey('social-owner-name'),
                    controller: _name,
                    enabled: !_loading && !_saving,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                    ),
                  ),
                  TextField(
                    key: const ValueKey('social-owner-bio'),
                    controller: _bio,
                    enabled: !_loading && !_saving,
                    maxLength: 500,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Bio'),
                  ),
                  SwitchListTile(
                    key: const ValueKey('social-owner-private'),
                    value: _private,
                    onChanged: _loading || _saving
                        ? null
                        : (value) => setState(() => _private = value),
                    title: const Text('Private social profile'),
                    subtitle: const Text(
                      'Only accepted followers can view your posts, stories and reels. Your display name and bio remain profile information.',
                    ),
                  ),
                  if (_error != null)
                    Semantics(liveRegion: true, child: Text(_error!)),
                  if (_message != null)
                    Semantics(liveRegion: true, child: Text(_message!)),
                  FilledButton(
                    key: const ValueKey('social-owner-save'),
                    onPressed: _loading || _saving || _avatarBusy
                        ? null
                        : _save,
                    child: const Text('Save social profile'),
                  ),
                  TextButton(
                    onPressed: _loading || _saving ? null : _load,
                    child: const Text('Reload current profile'),
                  ),
                ],
              ),
      ),
    ),
  );
}
