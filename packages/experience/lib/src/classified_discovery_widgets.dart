import 'package:flutter/material.dart';
import 'classified_discovery.dart';

int? classifiedMinorUnits(String input) {
  final text = input.trim();
  if (text.isEmpty) return 0;
  if (!RegExp(r'^\d{1,14}(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.'), whole = int.tryParse(parts[0]);
  if (whole == null) return null;
  final amount =
      whole * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  return amount <= 9007199254740991 ? amount : null;
}

String classifiedAmountInput(int minor) =>
    '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';

final class ClassifiedRegistration {
  const ClassifiedRegistration({
    this.cityId = '',
    this.cityName = '',
    this.neighborhoodId = '',
    this.neighborhoodName = '',
  });
  final String cityId, cityName, neighborhoodId, neighborhoodName;
}

final class ClassifiedRegistrationPicker extends StatefulWidget {
  const ClassifiedRegistrationPicker({
    required this.remote,
    required this.onChanged,
    this.initialLocation,
    super.key,
  });
  final ClassifiedDiscoveryRemote remote;
  final ClassifiedRegisteredLocation? initialLocation;
  final ValueChanged<ClassifiedRegistration> onChanged;
  @override
  State<ClassifiedRegistrationPicker> createState() =>
      _ClassifiedRegistrationPickerState();
}

final class _ClassifiedRegistrationPickerState
    extends State<ClassifiedRegistrationPicker> {
  late String state, city, neighborhood, cityName, neighborhoodName;
  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocation;
    state = initial?.stateId ?? '';
    city = initial?.cityId ?? '';
    neighborhood = initial?.neighborhoodId ?? '';
    cityName = initial?.cityName ?? '';
    neighborhoodName = initial?.neighborhoodName ?? '';
  }

  void emit() => widget.onChanged(
    ClassifiedRegistration(
      cityId: city,
      cityName: cityName,
      neighborhoodId: neighborhood,
      neighborhoodName: neighborhoodName,
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Registered location',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const Text(
        'Choose the actual city and neighborhood where this listing is registered. Local searches use these boundaries.',
      ),
      ClassifiedGeographyDropdown(
        remote: widget.remote,
        kind: 'STATE',
        label: 'Registered state',
        value: state,
        selectedLabel: widget.initialLocation?.stateName,
        onChanged: (v) {
          setState(() {
            state = v?.id ?? '';
            city = '';
            neighborhood = '';
            cityName = '';
            neighborhoodName = '';
          });
          emit();
        },
      ),
      if (state.isNotEmpty)
        ClassifiedGeographyDropdown(
          key: ValueKey('city:$state'),
          remote: widget.remote,
          kind: 'CITY',
          parentId: state,
          label: 'Registered city',
          value: city,
          selectedLabel: cityName,
          onChanged: (v) {
            setState(() {
              city = v?.id ?? '';
              cityName = v?.name ?? '';
              neighborhood = '';
              neighborhoodName = '';
            });
            emit();
          },
        ),
      if (city.isNotEmpty)
        ClassifiedGeographyDropdown(
          key: ValueKey('neighborhood:$city'),
          remote: widget.remote,
          kind: 'NEIGHBORHOOD',
          parentId: city,
          label: 'Registered neighborhood (optional)',
          value: neighborhood,
          selectedLabel: neighborhoodName,
          emptyLabel: 'City registration only',
          onChanged: (v) {
            setState(() {
              neighborhood = v?.id ?? '';
              neighborhoodName = v?.name ?? '';
            });
            emit();
          },
        ),
    ],
  );
}

final class ClassifiedGeographyDropdown extends StatefulWidget {
  const ClassifiedGeographyDropdown({
    required this.remote,
    required this.kind,
    required this.label,
    required this.value,
    required this.onChanged,
    this.parentId = '',
    this.selectedLabel,
    this.emptyLabel = 'Choose a registered location',
    super.key,
  });
  final ClassifiedDiscoveryRemote remote;
  final String kind, label, value, parentId, emptyLabel;
  final String? selectedLabel;
  final ValueChanged<ClassifiedGeographyOption?> onChanged;
  @override
  State<ClassifiedGeographyDropdown> createState() =>
      _ClassifiedGeographyDropdownState();
}

final class _ClassifiedGeographyDropdownState
    extends State<ClassifiedGeographyDropdown> {
  List<ClassifiedGeographyOption> items = const [];
  final cursors = <String>[''];
  String next = '';
  bool loading = true;
  String? error;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant ClassifiedGeographyDropdown old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind ||
        old.parentId != widget.parentId ||
        old.remote != widget.remote) {
      cursors
        ..clear()
        ..add('');
      load();
    }
  }

  Future<void> load() async {
    final current = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await widget.remote.classifiedGeography(
        kind: widget.kind,
        parentId: widget.parentId,
        cursor: cursors.last,
      );
      if (!mounted || current != generation) return;
      if (page.nextCursor.isNotEmpty && cursors.contains(page.nextCursor)) {
        throw StateError('Repeated location page.');
      }
      setState(() {
        items = page.items;
        next = page.nextCursor;
        loading = false;
      });
    } catch (_) {
      if (mounted && current == generation) {
        setState(() {
          loading = false;
          error = 'Registered locations could not be loaded.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedMissing =
        widget.value.isNotEmpty && !items.any((v) => v.id == widget.value);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey(
              '${widget.kind}:${widget.parentId}:${widget.value}:${cursors.last}:$loading',
            ),
            initialValue: widget.value,
            isExpanded: true,
            decoration: InputDecoration(labelText: widget.label),
            items: [
              DropdownMenuItem(value: '', child: Text(widget.emptyLabel)),
              if (selectedMissing)
                DropdownMenuItem(
                  value: widget.value,
                  child: Text(
                    widget.selectedLabel?.isNotEmpty == true
                        ? widget.selectedLabel!
                        : 'Previously selected location',
                  ),
                ),
              ...items.map(
                (v) => DropdownMenuItem(value: v.id, child: Text(v.name)),
              ),
            ],
            onChanged: loading || error != null
                ? null
                : (id) {
                    widget.onChanged(
                      id == null || id.isEmpty
                          ? null
                          : items.where((v) => v.id == id).firstOrNull,
                    );
                  },
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: load,
                  child: const Text('Retry locations'),
                ),
              ],
            ),
          if (cursors.length > 1 || next.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: loading || cursors.length == 1
                      ? null
                      : () {
                          cursors.removeLast();
                          load();
                        },
                  child: const Text('Previous locations'),
                ),
                TextButton(
                  onPressed: loading || next.isEmpty
                      ? null
                      : () {
                          cursors.add(next);
                          load();
                        },
                  child: const Text('More locations'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

final class ClassifiedFilterSheet extends StatefulWidget {
  const ClassifiedFilterSheet({
    required this.remote,
    required this.filter,
    required this.currency,
    super.key,
  });
  final ClassifiedDiscoveryRemote remote;
  final ClassifiedDiscoveryFilter filter;
  final String currency;
  @override
  State<ClassifiedFilterSheet> createState() => _ClassifiedFilterSheetState();
}

final class _ClassifiedFilterSheetState extends State<ClassifiedFilterSheet> {
  late String kind, id, label, employment, mode, period, gender;
  String state = '', city = '';
  String? error;
  final minSalary = TextEditingController(),
      maxSalary = TextEditingController(),
      minAge = TextEditingController(),
      maxAge = TextEditingController();
  @override
  void initState() {
    super.initState();
    final f = widget.filter;
    kind = f.geographyKind;
    id = f.geographyId;
    label = f.geographyLabel;
    employment = f.employmentType;
    mode = f.workMode;
    period = f.salaryPeriod;
    gender = f.gender;
    if (f.minSalaryMinor > 0) {
      minSalary.text = classifiedAmountInput(f.minSalaryMinor);
    }
    if (f.maxSalaryMinor > 0) {
      maxSalary.text = classifiedAmountInput(f.maxSalaryMinor);
    }
    if (f.minimumAge > 0) minAge.text = '${f.minimumAge}';
    if (f.maximumAge > 0) maxAge.text = '${f.maximumAge}';
  }

  @override
  void dispose() {
    for (final c in [minSalary, maxSalary, minAge, maxAge]) {
      c.dispose();
    }
    super.dispose();
  }

  void choose(ClassifiedGeographyOption? option) {
    setState(() {
      id = option?.id ?? '';
      label = option == null
          ? 'Choose a registered location'
          : '${option.name} · ${classifiedLabel(kind)}';
    });
  }

  void apply() {
    final low = classifiedMinorUnits(minSalary.text),
        high = classifiedMinorUnits(maxSalary.text),
        young = minAge.text.isEmpty ? 0 : int.tryParse(minAge.text),
        old = maxAge.text.isEmpty ? 0 : int.tryParse(maxAge.text);
    if (kind != 'NATIONAL' && id.isEmpty ||
        low == null ||
        high == null ||
        high > 0 && low > high ||
        (low > 0 || high > 0) && period.isEmpty ||
        young == null ||
        old == null ||
        young > 0 && (young < 18 || young > 100) ||
        old > 0 && (old < 18 || old > 100) ||
        old > 0 && young > old) {
      setState(
        () => error =
            'Choose a registered boundary and valid ranges. Salary comparisons need a pay period; matrimonial ages must be 18–100.',
      );
      return;
    }
    Navigator.pop(
      context,
      ClassifiedDiscoveryFilter(
        query: widget.filter.query,
        viewerAddressId: widget.filter.viewerAddressId,
        viewerLocationLabel: widget.filter.viewerLocationLabel,
        category: widget.filter.category,
        geographyKind: kind,
        geographyId: id,
        geographyLabel: kind == 'NATIONAL' ? 'Across the country' : label,
        employmentType: employment,
        workMode: mode,
        minSalaryMinor: low,
        maxSalaryMinor: high,
        salaryPeriod: period,
        minimumAge: young,
        maximumAge: old,
        gender: gender,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Find the right local listing',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Only listings registered within the selected boundary are included.',
            ),
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Search boundary'),
              items: classifiedGeographyKinds
                  .map(
                    (v) => DropdownMenuItem(
                      value: v,
                      child: Text(classifiedLabel(v)),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                setState(() {
                  kind = v!;
                  id = '';
                  label = '';
                  state = '';
                  city = '';
                });
              },
            ),
            if (kind == 'ZONE')
              ClassifiedGeographyDropdown(
                key: const ValueKey('filter-zone'),
                remote: widget.remote,
                kind: 'ZONE',
                label: 'Search zone',
                value: id,
                selectedLabel: label,
                onChanged: choose,
              ),
            if (['STATE', 'DISTRICT', 'CITY', 'NEIGHBORHOOD'].contains(kind))
              ClassifiedGeographyDropdown(
                key: ValueKey('filter-state:$kind'),
                remote: widget.remote,
                kind: 'STATE',
                label: 'Search state',
                value: kind == 'STATE' ? id : state,
                selectedLabel: kind == 'STATE' ? label : null,
                onChanged: (v) {
                  if (kind == 'STATE') {
                    choose(v);
                  } else {
                    setState(() {
                      state = v?.id ?? '';
                      city = '';
                      id = '';
                      label = '';
                    });
                  }
                },
              ),
            if (kind == 'DISTRICT' && state.isNotEmpty)
              ClassifiedGeographyDropdown(
                key: ValueKey('filter-district:$state'),
                remote: widget.remote,
                kind: 'DISTRICT',
                parentId: state,
                label: 'Search district',
                value: id,
                onChanged: choose,
              ),
            if (['CITY', 'NEIGHBORHOOD'].contains(kind) && state.isNotEmpty)
              ClassifiedGeographyDropdown(
                key: ValueKey('filter-city:$state:$kind'),
                remote: widget.remote,
                kind: 'CITY',
                parentId: state,
                label: 'Search city',
                value: kind == 'CITY' ? id : city,
                onChanged: (v) {
                  if (kind == 'CITY') {
                    choose(v);
                  } else {
                    setState(() {
                      city = v?.id ?? '';
                      id = '';
                      label = '';
                    });
                  }
                },
              ),
            if (kind == 'NEIGHBORHOOD' && city.isNotEmpty)
              ClassifiedGeographyDropdown(
                key: ValueKey('filter-neighborhood:$city'),
                remote: widget.remote,
                kind: 'NEIGHBORHOOD',
                parentId: city,
                label: 'Search neighborhood',
                value: id,
                onChanged: choose,
              ),
            if (widget.filter.category == 'JOBS') ...[
              const SizedBox(height: 16),
              _choice(
                'Employment type',
                employment,
                classifiedEmploymentTypes,
                (v) => setState(() => employment = v),
              ),
              _choice(
                'Work arrangement',
                mode,
                classifiedWorkModes,
                (v) => setState(() => mode = v),
              ),
              _choice('Salary pay period', period, const [
                'MONTHLY',
                'ANNUAL',
                'HOURLY',
              ], (v) => setState(() => period = v)),
              TextField(
                controller: minSalary,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Minimum salary (${widget.currency})',
                ),
              ),
              TextField(
                controller: maxSalary,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Maximum salary (${widget.currency})',
                ),
              ),
            ],
            if (widget.filter.category == 'MATRIMONY') ...[
              const SizedBox(height: 16),
              TextField(
                controller: minAge,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minimum age'),
              ),
              TextField(
                controller: maxAge,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Maximum age'),
              ),
              _choice(
                'Profile gender',
                gender,
                classifiedGenders,
                (v) => setState(() => gender = v),
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: apply,
              child: const Text('Show matching listings'),
            ),
          ],
        ),
      ),
    ),
  );
  Widget _choice(
    String title,
    String value,
    List<String> choices,
    ValueChanged<String> change,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: title),
      items: [
        const DropdownMenuItem(value: '', child: Text('Any')),
        ...choices.map(
          (v) => DropdownMenuItem(value: v, child: Text(classifiedLabel(v))),
        ),
      ],
      onChanged: (v) => change(v ?? ''),
    ),
  );
}
