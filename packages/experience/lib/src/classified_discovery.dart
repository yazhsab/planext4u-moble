import 'phase5.dart' show ClassifiedListing;

const classifiedGeographyKinds = [
  'NATIONAL',
  'ZONE',
  'STATE',
  'DISTRICT',
  'CITY',
  'NEIGHBORHOOD',
];
const classifiedEmploymentTypes = [
  'FULL_TIME',
  'PART_TIME',
  'CONTRACT',
  'INTERNSHIP',
];
const classifiedWorkModes = ['ONSITE', 'HYBRID', 'REMOTE'];
const classifiedGenders = ['NOT_SPECIFIED', 'FEMALE', 'MALE', 'NON_BINARY'];
String classifiedLabel(String value) => value
    .toLowerCase()
    .split('_')
    .map(
      (word) =>
          word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}',
    )
    .join(' ');
Map<String, Object?> _object(Object? value) {
  if (value is! Map) throw const FormatException('Invalid classified details.');
  return Map<String, Object?>.from(value);
}

String _text(Map<String, Object?> value, String key, {bool optional = false}) {
  final text = value[key];
  if (optional && text == null) return '';
  if (text is! String || !optional && text.trim().isEmpty) {
    throw FormatException('Invalid $key.');
  }
  return text;
}

int _integer(
  Map<String, Object?> value,
  String key, {
  int minimum = 0,
  int maximum = 9007199254740991,
}) {
  final number = value[key];
  if (number is! int || number < minimum || number > maximum) {
    throw FormatException('Invalid $key.');
  }
  return number;
}

final class ClassifiedGeographyOption {
  const ClassifiedGeographyOption({
    required this.id,
    required this.kind,
    required this.name,
    this.parentId = '',
  });
  factory ClassifiedGeographyOption.fromJson(Object? value) {
    final json = _object(value), kind = _text(_object(value), 'kind');
    if (!classifiedGeographyKinds.contains(kind)) {
      throw const FormatException('Invalid geographic boundary.');
    }
    return ClassifiedGeographyOption(
      id: _text(json, 'id'),
      kind: kind,
      name: _text(json, 'name'),
      parentId: _text(json, 'parent_id', optional: true),
    );
  }
  final String id, kind, name, parentId;
}

final class ClassifiedGeographyPage {
  const ClassifiedGeographyPage(this.items, {this.nextCursor = ''});
  factory ClassifiedGeographyPage.fromJson(Object? value) {
    final json = _object(value), items = json['items'];
    if (items is! List) {
      throw const FormatException('Invalid registered locations.');
    }
    return ClassifiedGeographyPage(
      List.unmodifiable(items.map(ClassifiedGeographyOption.fromJson)),
      nextCursor: _text(json, 'next_cursor', optional: true),
    );
  }
  final List<ClassifiedGeographyOption> items;
  final String nextCursor;
}

final class ClassifiedRegisteredLocation {
  const ClassifiedRegisteredLocation({
    required this.cityId,
    required this.cityName,
    required this.stateId,
    required this.stateName,
    this.districtId = '',
    this.districtName = '',
    this.neighborhoodId = '',
    this.neighborhoodName = '',
    this.zoneCode = '',
  });
  factory ClassifiedRegisteredLocation.fromJson(Object? value) {
    final json = _object(value);
    return ClassifiedRegisteredLocation(
      cityId: _text(json, 'city_id'),
      cityName: _text(json, 'city_name'),
      stateId: _text(json, 'state_id'),
      stateName: _text(json, 'state_name'),
      districtId: _text(json, 'district_id', optional: true),
      districtName: _text(json, 'district_name', optional: true),
      neighborhoodId: _text(json, 'neighborhood_id', optional: true),
      neighborhoodName: _text(json, 'neighborhood_name', optional: true),
      zoneCode: _text(json, 'zone_code', optional: true),
    );
  }
  final String cityId,
      cityName,
      stateId,
      stateName,
      districtId,
      districtName,
      neighborhoodId,
      neighborhoodName,
      zoneCode;
  String get display => [
    if (neighborhoodName.isNotEmpty) neighborhoodName,
    cityName,
    stateName,
  ].join(', ');
}

final class ClassifiedJobDetails {
  const ClassifiedJobDetails({
    required this.employer,
    required this.employmentType,
    required this.workMode,
    required this.salaryMinMinor,
    required this.salaryMaxMinor,
    required this.salaryPeriod,
    required this.minimumExperienceYears,
    required this.skills,
  });
  factory ClassifiedJobDetails.fromJson(Object? value) {
    final json = _object(value),
        type = _text(_object(value), 'employment_type'),
        mode = _text(_object(value), 'work_mode');
    final minimum = _integer(json, 'salary_min_minor'),
        maximum = _integer(json, 'salary_max_minor'),
        experience = _integer(json, 'minimum_experience_years', maximum: 60),
        skills = json['skills'];
    if (!classifiedEmploymentTypes.contains(type) ||
        !classifiedWorkModes.contains(mode) ||
        minimum > maximum ||
        skills is! List ||
        skills.any((skill) => skill is! String) ||
        skills.length > 20) {
      throw const FormatException('Invalid job details.');
    }
    return ClassifiedJobDetails(
      employer: _text(json, 'employer'),
      employmentType: type,
      workMode: mode,
      salaryMinMinor: minimum,
      salaryMaxMinor: maximum,
      salaryPeriod: _text(json, 'salary_period', optional: true),
      minimumExperienceYears: experience,
      skills: List.unmodifiable(skills.cast<String>()),
    );
  }
  final String employer, employmentType, workMode, salaryPeriod;
  final int salaryMinMinor, salaryMaxMinor, minimumExperienceYears;
  final List<String> skills;
  String salaryLabel(String currency) {
    if (salaryMaxMinor == 0) return 'Salary shared on enquiry';
    String money(int amount) =>
        '$currency ${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';
    final range = salaryMinMinor == salaryMaxMinor
        ? money(salaryMaxMinor)
        : salaryMinMinor == 0
        ? 'Up to ${money(salaryMaxMinor)}'
        : '${money(salaryMinMinor)} – ${money(salaryMaxMinor)}';
    return '$range${salaryPeriod.isEmpty ? '' : ' · ${classifiedLabel(salaryPeriod)}'}';
  }
}

final class ClassifiedMatrimonyDetails {
  const ClassifiedMatrimonyDetails({
    required this.profileFor,
    required this.displayName,
    required this.ageYears,
    required this.gender,
    required this.education,
    required this.occupation,
  });
  factory ClassifiedMatrimonyDetails.fromJson(Object? value) {
    final json = _object(value),
        profile = _text(_object(value), 'profile_for'),
        gender = _text(_object(value), 'gender');
    if (json['profile_consent'] != true ||
        !['SELF', 'FAMILY'].contains(profile) ||
        !classifiedGenders.contains(gender)) {
      throw const FormatException('An adult-consented profile is required.');
    }
    return ClassifiedMatrimonyDetails(
      profileFor: profile,
      displayName: _text(json, 'display_name'),
      ageYears: _integer(json, 'age_years', minimum: 18, maximum: 100),
      gender: gender,
      education: _text(json, 'education', optional: true),
      occupation: _text(json, 'occupation', optional: true),
    );
  }
  final String profileFor, displayName, gender, education, occupation;
  final int ageYears;
}

final class ClassifiedDiscoveryFilter {
  const ClassifiedDiscoveryFilter({
    this.query = '',
    this.category = '',
    this.geographyKind = 'NATIONAL',
    this.geographyId = '',
    this.geographyLabel = 'Across the country',
    this.employmentType = '',
    this.workMode = '',
    this.minSalaryMinor = 0,
    this.maxSalaryMinor = 0,
    this.salaryPeriod = '',
    this.minimumAge = 0,
    this.maximumAge = 0,
    this.gender = '',
    this.viewerAddressId = '',
    this.viewerLocationLabel = '',
  });
  final String query,
      category,
      geographyKind,
      geographyId,
      geographyLabel,
      employmentType,
      workMode,
      salaryPeriod,
      gender,
      viewerAddressId,
      viewerLocationLabel;
  final int minSalaryMinor, maxSalaryMinor, minimumAge, maximumAge;
  Map<String, List<String>> toQuery() => {
    if (viewerAddressId.isNotEmpty) 'viewer_address_id': [viewerAddressId],
    if (query.isNotEmpty) 'q': [query],
    if (category.isNotEmpty) 'category': [category],
    'geography_kind': [geographyKind],
    if (geographyId.isNotEmpty) 'geography_id': [geographyId],
    if (employmentType.isNotEmpty) 'employment_type': [employmentType],
    if (workMode.isNotEmpty) 'work_mode': [workMode],
    if (salaryPeriod.isNotEmpty) 'salary_period': [salaryPeriod],
    if (minSalaryMinor > 0) 'salary_min_minor': ['$minSalaryMinor'],
    if (maxSalaryMinor > 0) 'salary_max_minor': ['$maxSalaryMinor'],
    if (minimumAge > 0) 'age_min': ['$minimumAge'],
    if (maximumAge > 0) 'age_max': ['$maximumAge'],
    if (gender.isNotEmpty) 'gender': [gender],
  };
  ClassifiedDiscoveryFilter withCategory(String next) =>
      ClassifiedDiscoveryFilter(
        query: query,
        category: next,
        geographyKind: geographyKind,
        geographyId: geographyId,
        geographyLabel: geographyLabel,
        viewerAddressId: viewerAddressId,
        viewerLocationLabel: viewerLocationLabel,
      );
  ClassifiedDiscoveryFilter withQuery(String next) => ClassifiedDiscoveryFilter(
    query: next,
    category: category,
    geographyKind: geographyKind,
    geographyId: geographyId,
    geographyLabel: geographyLabel,
    employmentType: employmentType,
    workMode: workMode,
    minSalaryMinor: minSalaryMinor,
    maxSalaryMinor: maxSalaryMinor,
    salaryPeriod: salaryPeriod,
    minimumAge: minimumAge,
    maximumAge: maximumAge,
    gender: gender,
    viewerAddressId: viewerAddressId,
    viewerLocationLabel: viewerLocationLabel,
  );
  ClassifiedDiscoveryFilter withViewerLocation(
    String addressId,
    String label,
  ) => ClassifiedDiscoveryFilter(
    query: query,
    category: category,
    geographyKind: geographyKind,
    geographyId: geographyId,
    geographyLabel: geographyLabel,
    employmentType: employmentType,
    workMode: workMode,
    minSalaryMinor: minSalaryMinor,
    maxSalaryMinor: maxSalaryMinor,
    salaryPeriod: salaryPeriod,
    minimumAge: minimumAge,
    maximumAge: maximumAge,
    gender: gender,
    viewerAddressId: addressId,
    viewerLocationLabel: label,
  );
}

abstract interface class ClassifiedDiscoveryRemote {
  Future<ClassifiedGeographyPage> classifiedGeography({
    required String kind,
    String parentId = '',
    String cursor = '',
  });
  Future<List<ClassifiedListing>> discoverClassifieds(
    ClassifiedDiscoveryFilter filter,
  );
}
