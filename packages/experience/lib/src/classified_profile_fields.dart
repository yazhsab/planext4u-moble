import 'package:flutter/material.dart';
import 'classified_discovery.dart';
import 'classified_discovery_widgets.dart';

final class ClassifiedJobDraft {
  ClassifiedJobDraft([ClassifiedJobDetails? value]) {
    if (value == null) return;
    employer.text = value.employer;
    experience.text = '${value.minimumExperienceYears}';
    skills.text = value.skills.join(', ');
    employmentType = value.employmentType;
    workMode = value.workMode;
    period = ['MONTHLY', 'ANNUAL', 'HOURLY'].contains(value.salaryPeriod)
        ? value.salaryPeriod
        : 'MONTHLY';
    if (value.salaryMaxMinor > 0) {
      minimum.text = classifiedAmountInput(value.salaryMinMinor);
      maximum.text = classifiedAmountInput(value.salaryMaxMinor);
    }
  }
  final employer = TextEditingController(),
      experience = TextEditingController(),
      skills = TextEditingController(),
      minimum = TextEditingController(),
      maximum = TextEditingController();
  String employmentType = 'FULL_TIME', workMode = 'ONSITE', period = 'MONTHLY';
  Map<String, Object?> toJson() {
    final low = classifiedMinorUnits(minimum.text),
        high = classifiedMinorUnits(maximum.text),
        years = int.tryParse(experience.text.isEmpty ? '0' : experience.text),
        terms = skills.text
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList();
    if (employer.text.trim().length < 2 ||
        low == null ||
        high == null ||
        low > high ||
        years == null ||
        years < 0 ||
        years > 60 ||
        terms.length > 20 ||
        terms.any((v) => v.length > 60) ||
        terms.map((v) => v.toLowerCase()).toSet().length != terms.length) {
      throw const FormatException(
        'Enter an employer, valid salary range, experience from 0–60 years and up to 20 unique skills.',
      );
    }
    return {
      'employer': employer.text.trim(),
      'employment_type': employmentType,
      'work_mode': workMode,
      'salary_min_minor': low,
      'salary_max_minor': high,
      'salary_period': high == 0 ? 'UNDISCLOSED' : period,
      'minimum_experience_years': years,
      'skills': terms,
    };
  }

  void dispose() {
    for (final c in [employer, experience, skills, minimum, maximum]) {
      c.dispose();
    }
  }
}

final class ClassifiedJobFields extends StatelessWidget {
  const ClassifiedJobFields({
    required this.draft,
    required this.currency,
    required this.onChanged,
    super.key,
  });
  final ClassifiedJobDraft draft;
  final String currency;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const ValueKey('job-employer'),
        controller: draft.employer,
        maxLength: 120,
        decoration: const InputDecoration(labelText: 'Employer or company'),
      ),
      _choice(
        'Employment type',
        draft.employmentType,
        classifiedEmploymentTypes,
        (v) {
          draft.employmentType = v;
          onChanged();
        },
      ),
      _choice('Work arrangement', draft.workMode, classifiedWorkModes, (v) {
        draft.workMode = v;
        onChanged();
      }),
      TextField(
        key: const ValueKey('job-experience'),
        controller: draft.experience,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Minimum experience (years)',
          helperText: 'Use 0 for entry-level opportunities.',
        ),
      ),
      TextField(
        key: const ValueKey('job-skills'),
        controller: draft.skills,
        maxLength: 1200,
        decoration: const InputDecoration(
          labelText: 'Skills (comma separated)',
        ),
      ),
      const SizedBox(height: 12),
      Text('Salary', style: Theme.of(context).textTheme.titleMedium),
      const Text(
        'Leave both amounts empty when salary will be shared on enquiry.',
      ),
      _choice(
        'Pay period',
        draft.period,
        const ['MONTHLY', 'ANNUAL', 'HOURLY'],
        (v) {
          draft.period = v;
          onChanged();
        },
      ),
      TextField(
        key: const ValueKey('job-salary-min'),
        controller: draft.minimum,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'Minimum salary ($currency)'),
      ),
      TextField(
        key: const ValueKey('job-salary-max'),
        controller: draft.maximum,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'Maximum salary ($currency)'),
      ),
    ],
  );
  Widget _choice(
    String title,
    String value,
    List<String> choices,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    decoration: InputDecoration(labelText: title),
    items: choices
        .map((v) => DropdownMenuItem(value: v, child: Text(classifiedLabel(v))))
        .toList(),
    onChanged: (v) => change(v!),
  );
}

final class ClassifiedMatrimonyDraft {
  ClassifiedMatrimonyDraft([ClassifiedMatrimonyDetails? value]) {
    if (value == null) return;
    displayName.text = value.displayName;
    age.text = '${value.ageYears}';
    education.text = value.education;
    occupation.text = value.occupation;
    profileFor = value.profileFor;
    gender = value.gender;
  }
  final displayName = TextEditingController(),
      age = TextEditingController(),
      education = TextEditingController(),
      occupation = TextEditingController();
  String profileFor = 'SELF', gender = 'NOT_SPECIFIED';
  bool consent = false;
  Map<String, Object?> toJson() {
    final years = int.tryParse(age.text);
    if (!consent ||
        displayName.text.trim().length < 2 ||
        years == null ||
        years < 18 ||
        years > 100) {
      throw const FormatException(
        'An adult profile aged 18–100, a display name and explicit permission to publish are required.',
      );
    }
    return {
      'profile_for': profileFor,
      'display_name': displayName.text.trim(),
      'age_years': years,
      'gender': gender,
      'education': education.text.trim(),
      'occupation': occupation.text.trim(),
      'profile_consent': true,
    };
  }

  void dispose() {
    for (final c in [displayName, age, education, occupation]) {
      c.dispose();
    }
  }
}

final class ClassifiedMatrimonyFields extends StatelessWidget {
  const ClassifiedMatrimonyFields({
    required this.draft,
    required this.onChanged,
    super.key,
  });
  final ClassifiedMatrimonyDraft draft;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<String>(
        initialValue: draft.profileFor,
        decoration: const InputDecoration(labelText: 'Profile for'),
        items: const [
          DropdownMenuItem(value: 'SELF', child: Text('Myself')),
          DropdownMenuItem(
            value: 'FAMILY',
            child: Text('An adult family member'),
          ),
        ],
        onChanged: (v) {
          draft.profileFor = v!;
          onChanged();
        },
      ),
      TextField(
        key: const ValueKey('matrimony-name'),
        controller: draft.displayName,
        maxLength: 120,
        decoration: const InputDecoration(labelText: 'Public display name'),
      ),
      TextField(
        key: const ValueKey('matrimony-age'),
        controller: draft.age,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Age (18 or older)'),
      ),
      DropdownButtonFormField<String>(
        initialValue: draft.gender,
        decoration: const InputDecoration(labelText: 'Gender'),
        items: classifiedGenders
            .map(
              (v) => DropdownMenuItem(
                value: v,
                child: Text(
                  v == 'NOT_SPECIFIED'
                      ? 'Prefer not to specify'
                      : classifiedLabel(v),
                ),
              ),
            )
            .toList(),
        onChanged: (v) {
          draft.gender = v!;
          onChanged();
        },
      ),
      TextField(
        controller: draft.education,
        maxLength: 160,
        decoration: const InputDecoration(labelText: 'Education (optional)'),
      ),
      TextField(
        controller: draft.occupation,
        maxLength: 160,
        decoration: const InputDecoration(labelText: 'Occupation (optional)'),
      ),
      CheckboxListTile(
        key: const ValueKey('matrimony-consent'),
        contentPadding: EdgeInsets.zero,
        value: draft.consent,
        onChanged: (v) {
          draft.consent = v ?? false;
          onChanged();
        },
        title: const Text(
          'I confirm this profile is for an adult and I have their permission to publish these details.',
        ),
        subtitle: const Text(
          'The display name, age and profile details are public. Phone contact remains masked until explicit contact consent.',
        ),
      ),
    ],
  );
}
