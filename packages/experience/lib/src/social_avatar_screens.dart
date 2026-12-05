import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'social_avatar.dart';

final class SocialProfileAvatar extends StatefulWidget {
  const SocialProfileAvatar({
    required this.profileId,
    required this.avatarAssetId,
    this.reader,
    this.label = '',
    this.diameter = 48,
    super.key,
  });
  final String profileId, avatarAssetId, label;
  final SocialAvatarReader? reader;
  final double diameter;
  @override
  State<SocialProfileAvatar> createState() => _SocialProfileAvatarState();
}

class _SocialProfileAvatarState extends State<SocialProfileAvatar>
    with WidgetsBindingObserver {
  SocialAvatarPresentation? _presentation;
  NetworkImage? _image;
  Timer? _expiry;
  ScrollPosition? _scroll;
  bool _active = true, _loading = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _active = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_maybeLoad);
      _scroll = scroll;
      _scroll?.addListener(_maybeLoad);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoad();
    });
  }

  @override
  void didUpdateWidget(SocialProfileAvatar old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId ||
        old.avatarAssetId != widget.avatarAssetId ||
        old.reader != widget.reader) {
      _invalidate();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeLoad();
      });
    }
  }

  bool get _visible {
    if (!mounted || !_active || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).overlaps(
      Offset.zero & MediaQuery.sizeOf(context),
    );
  }

  void _invalidate() {
    _generation++;
    _expiry?.cancel();
    _expiry = null;
    final image = _image;
    _image = null;
    _presentation = null;
    _loading = false;
    if (image != null) unawaited(image.evict());
  }

  void _maybeLoad() {
    if (!_visible ||
        _loading ||
        _presentation != null ||
        widget.reader == null ||
        widget.avatarAssetId.isEmpty) {
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _loading = true;
    try {
      final result = await widget.reader!.resolve(
        widget.profileId,
        widget.avatarAssetId,
      );
      if (!mounted || !_active || generation != _generation) return;
      final now = DateTime.now().toUtc();
      if (result.assetId != widget.avatarAssetId ||
          !result.expiresAt.isAfter(now) ||
          result.expiresAt.isAfter(now.add(const Duration(seconds: 60)))) {
        throw const FormatException('Expired avatar grant.');
      }
      setState(() {
        _presentation = result;
        _image = NetworkImage(result.url.toString());
      });
      _expiry = Timer(result.expiresAt.difference(now), () {
        if (!mounted) return;
        setState(_invalidate);
        _maybeLoad();
      });
    } catch (_) {
      if (mounted && generation == _generation) setState(_invalidate);
    } finally {
      if (mounted && generation == _generation) _loading = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) {
      if (mounted) setState(_invalidate);
    } else {
      if (mounted) setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeLoad();
      });
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_maybeLoad);
    WidgetsBinding.instance.removeObserver(this);
    _invalidate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(
      radius: widget.diameter / 2,
      child: widget.label.trim().isEmpty
          ? const Icon(Icons.person_outline)
          : Text(widget.label.trim().characters.first.toUpperCase()),
    );
    final image = _image;
    return SizedBox(
      width: widget.diameter,
      height: widget.diameter,
      child: image == null
          ? fallback
          : ClipOval(
              child: Image(
                image: image,
                fit: BoxFit.cover,
                width: widget.diameter,
                height: widget.diameter,
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
    );
  }
}

final class SocialAvatarEditor extends StatefulWidget {
  const SocialAvatarEditor({
    required this.profileId,
    required this.avatarAssetId,
    required this.reader,
    required this.onChanged,
    this.onBusyChanged,
    this.uploader,
    this.enabled = true,
    super.key,
  });
  final String profileId, avatarAssetId;
  final SocialAvatarReader reader;
  final SocialAvatarUploader? uploader;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool>? onBusyChanged;
  final bool enabled;
  @override
  State<SocialAvatarEditor> createState() => _SocialAvatarEditorState();
}

class _SocialAvatarEditorState extends State<SocialAvatarEditor>
    with WidgetsBindingObserver {
  SocialAvatarUploader? _uploader;
  Uint8List? _preview;
  String? _stagedId, _message;
  bool _busy = false, _resumed = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uploader =
        widget.uploader ?? SocialAvatarUploadScope.maybeOf(context);
    if (uploader != _uploader) {
      _uploader = uploader;
      _resumed = false;
    }
    if (!_resumed && _uploader != null) {
      _resumed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_prepare(resume: true));
      });
    }
  }

  @override
  void didUpdateWidget(SocialAvatarEditor old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId ||
        old.avatarAssetId != widget.avatarAssetId) {
      _generation++;
      _preview = null;
      _stagedId = null;
      _message = null;
      if (_busy) {
        _busy = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onBusyChanged?.call(false);
        });
      }
    }
  }

  void _setBusy(bool value) {
    _busy = value;
    widget.onBusyChanged?.call(value);
    if (mounted) setState(() {});
  }

  Future<void> _prepare({required bool resume}) async {
    final uploader = _uploader;
    if (uploader == null || _busy || !widget.enabled) return;
    final generation = ++_generation;
    _setBusy(true);
    try {
      final selected = resume
          ? await uploader.resumePending()
          : await uploader.captureAndUpload();
      if (!mounted || generation != _generation) return;
      if (selected == null) return;
      if (selected.assetId == widget.avatarAssetId) {
        await uploader.acknowledge(selected.assetId);
        return;
      }
      setState(() {
        _stagedId = selected.assetId;
        _preview = selected.preview;
        _message = 'Photo uploaded. Save your profile to apply it.';
      });
      widget.onChanged(selected.assetId);
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _message =
              'The photo could not be prepared. Retry processing or take another photo.',
        );
      }
    } finally {
      if (mounted && generation == _generation) _setBusy(false);
    }
  }

  Future<void> _remove() async {
    if (_busy || !widget.enabled) return;
    _generation++;
    _setBusy(true);
    try {
      await _uploader?.discardPending();
      if (!mounted) return;
      setState(() {
        _preview = null;
        _stagedId = '';
        _message = 'Save your profile to remove the photo.';
      });
      widget.onChanged('');
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'The pending photo could not be cleared. Retry.',
        );
      }
    } finally {
      if (mounted) _setBusy(false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted) {
      setState(() => _preview = null);
    }
  }

  @override
  void dispose() {
    _generation++;
    _preview = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_preview != null)
        ClipOval(
          child: Image.memory(
            _preview!,
            width: 88,
            height: 88,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                const Icon(Icons.person_outline, size: 88),
          ),
        )
      else
        SocialProfileAvatar(
          profileId: widget.profileId,
          avatarAssetId: _stagedId == '' ? '' : widget.avatarAssetId,
          reader: widget.reader,
          diameter: 88,
        ),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            key: const ValueKey('capture-profile-avatar'),
            onPressed: widget.enabled && !_busy && _uploader != null
                ? () => _prepare(resume: false)
                : null,
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Take photo'),
          ),
          TextButton(
            key: const ValueKey('resume-profile-avatar'),
            onPressed: widget.enabled && !_busy && _uploader != null
                ? () => _prepare(resume: true)
                : null,
            child: const Text('Retry processing'),
          ),
          if (widget.avatarAssetId.isNotEmpty || _stagedId?.isNotEmpty == true)
            TextButton(
              key: const ValueKey('remove-profile-avatar'),
              onPressed: widget.enabled && !_busy ? _remove : null,
              child: const Text('Remove photo'),
            ),
        ],
      ),
      if (_busy) const LinearProgressIndicator(),
      if (_message != null)
        Text(_message!, key: const ValueKey('profile-avatar-message')),
    ],
  );
}
