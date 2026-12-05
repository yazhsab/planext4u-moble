import 'dart:async';
import 'package:flutter/material.dart';
import 'classified_business.dart';

final class ClassifiedViewerLocationControl extends StatelessWidget {
  const ClassifiedViewerLocationControl({
    required this.remote,
    required this.addressId,
    required this.label,
    required this.onSelected,
    super.key,
  });
  final ClassifiedBusinessRemote remote;
  final String addressId, label;
  final Future<void> Function(ClassifiedViewerLocation?) onSelected;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Classifieds location',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            addressId.isEmpty
                ? 'Browse personal listings, or choose a saved location to include businesses available there.'
                : label,
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                key: const ValueKey('choose-classified-viewer-location'),
                icon: const Icon(Icons.location_on_outlined),
                label: Text(
                  addressId.isEmpty
                      ? 'Choose saved location'
                      : 'Change saved location',
                ),
                onPressed: () async {
                  final selected =
                      await showModalBottomSheet<ClassifiedViewerLocation>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => FractionallySizedBox(
                          heightFactor: .8,
                          child: ClassifiedViewerLocationScreen(remote: remote),
                        ),
                      );
                  if (context.mounted && selected != null) {
                    await onSelected(selected);
                  }
                },
              ),
              if (addressId.isNotEmpty)
                TextButton(
                  key: const ValueKey('clear-classified-viewer-location'),
                  onPressed: () => onSelected(null),
                  child: const Text('Personal listings only'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Selects current server-returned addresses. No device location request,
/// coordinates, full address lines or persisted address proof enter this flow.
final class ClassifiedViewerLocationScreen extends StatefulWidget {
  const ClassifiedViewerLocationScreen({required this.remote, super.key});
  final ClassifiedBusinessRemote remote;
  @override
  State<ClassifiedViewerLocationScreen> createState() =>
      _ClassifiedViewerLocationScreenState();
}

class _ClassifiedViewerLocationScreenState
    extends State<ClassifiedViewerLocationScreen> {
  final _items = <ClassifiedViewerLocation>[];
  final _cursors = <String>{};
  String _next = '', _error = '';
  bool _loading = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  @override
  void didUpdateWidget(ClassifiedViewerLocationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.remote, widget.remote)) {
      _generation++;
      _loading = false;
      unawaited(_load(reset: true));
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    final generation = ++_generation, remote = widget.remote;
    setState(() {
      _loading = true;
      _error = '';
      if (reset) {
        _items.clear();
        _cursors.clear();
        _next = '';
      }
    });
    try {
      final page = await remote.classifiedViewerLocations(cursor: _next);
      if (!mounted ||
          generation != _generation ||
          !identical(remote, widget.remote)) {
        return;
      }
      final ids = _items.map((v) => v.addressId).toSet();
      if (page.items.any((v) => !ids.add(v.addressId)) ||
          (page.nextCursor.isNotEmpty && !_cursors.add(page.nextCursor))) {
        throw const FormatException('Saved location page changed.');
      }
      setState(() {
        _items.addAll(page.items);
        _next = page.nextCursor;
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _items.clear();
          _next = '';
          _cursors.clear();
          _error =
              'Your current saved locations could not be confirmed. Refresh to try again.';
        });
      }
    }
  }

  @override
  void dispose() {
    ++_generation;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Choose a saved location',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(
          'Choose where you want to see available businesses. Full address lines are kept private. Personal listings still follow your registered area filters.',
        ),
        const SizedBox(height: 12),
        if (_error.isNotEmpty)
          Text(_error, key: const ValueKey('classified-viewer-location-error')),
        if (!_loading && _items.isEmpty && _error.isEmpty)
          const Text(
            'No eligible saved locations. Add or update a serviceable address in your account, or continue with personal listings.',
          ),
        for (final item in _items)
          ListTile(
            key: ValueKey('classified-viewer-${item.addressId}'),
            leading: const Icon(Icons.location_on_outlined),
            title: Text(item.label.isEmpty ? 'Saved location' : item.label),
            subtitle: Text(
              [
                item.locality,
                item.cityName,
              ].where((v) => v.isNotEmpty).join(' · '),
            ),
            onTap: _loading ? null : () => Navigator.of(context).pop(item),
          ),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          ),
        if (!_loading && _next.isNotEmpty && _items.length < 100)
          OutlinedButton(
            onPressed: _load,
            child: const Text('More saved locations'),
          ),
        if (!_loading && _next.isNotEmpty && _items.length >= 100)
          const Text(
            'Manage saved addresses in your account to narrow this list.',
          ),
        TextButton(
          onPressed: _loading ? null : () => _load(reset: true),
          child: const Text('Refresh saved locations'),
        ),
      ],
    ),
  );
}
