import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'identity_profile.dart';
import 'app_locale.dart';
import 'localization.dart';

final class IdentityProfileScreen extends StatefulWidget {
  const IdentityProfileScreen({required this.controller, super.key});

  final IdentityProfileController controller;

  @override
  State<IdentityProfileScreen> createState() => _IdentityProfileScreenState();
}

class _IdentityProfileScreenState extends State<IdentityProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayName = TextEditingController();
  final _timeZone = TextEditingController();
  String _locale = planext4uDefaultLocaleCode;
  int? _loadedVersion;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _syncFields();
    if (widget.controller.state.status == IdentityProfileStatus.idle) {
      unawaited(widget.controller.load());
    }
  }

  @override
  void didUpdateWidget(IdentityProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _loadedVersion = null;
      _syncFields();
      if (widget.controller.state.status == IdentityProfileStatus.idle) {
        unawaited(widget.controller.load());
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _displayName.dispose();
    _timeZone.dispose();
    super.dispose();
  }

  void _changed() {
    _syncFields();
    if (mounted) setState(() {});
  }

  void _syncFields() {
    final profile = widget.controller.state.current?.profile;
    if (profile == null || profile.version == _loadedVersion) return;
    _loadedVersion = profile.version;
    _displayName.text = profile.displayName;
    _timeZone.text = profile.timeZone;
    _locale = profile.locale;
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final state = widget.controller.state;
    final current = state.current;
    if (current == null && state.status == IdentityProfileStatus.loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: Planext4uReadingPane(
          child: const SafeArea(
            child: Planext4uStatePanel(
              state: Planext4uViewState.loading,
              title: 'Loading your profile',
              message: 'Checking the latest account revision.',
            ),
          ),
        ),
      );
    }
    if (current == null) {
      final offline = state.status == IdentityProfileStatus.offline;
      return Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: Planext4uReadingPane(
          child: SafeArea(
            child: Planext4uStatePanel(
              state: offline
                  ? Planext4uViewState.offline
                  : Planext4uViewState.error,
              title: 'Profile unavailable',
              message: state.message ?? 'Try again shortly.',
              actionLabel: 'Try again',
              onAction: widget.controller.load,
            ),
          ),
        ),
      );
    }
    final canSave =
        widget.controller.appLanguageStatus !=
            AccountLanguageApplyStatus.applying &&
        (state.status == IdentityProfileStatus.ready ||
            state.status == IdentityProfileStatus.conflict);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              key: const ValueKey('identity-profile-form'),
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              children: [
                Planext4uPageLead(
                  title: '${widget.controller.expectedRole.label} profile',
                  icon: Icons.manage_accounts_outlined,
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                if (state.message != null)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        state.status == IdentityProfileStatus.conflict
                            ? Icons.sync_problem_outlined
                            : state.status == IdentityProfileStatus.offline
                            ? Icons.cloud_off_outlined
                            : Icons.check_circle_outline,
                      ),
                      title: Semantics(
                        liveRegion: true,
                        child: Text(state.message!),
                      ),
                      trailing:
                          state.status == IdentityProfileStatus.conflict ||
                              state.status == IdentityProfileStatus.offline ||
                              state.status == IdentityProfileStatus.failure
                          ? TextButton(
                              onPressed: widget.controller.load,
                              child: const Text('Refresh'),
                            )
                          : IconButton(
                              tooltip: 'Dismiss message',
                              onPressed: widget.controller.clearMessage,
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                TextFormField(
                  key: const ValueKey('identity-profile-display-name'),
                  controller: _displayName,
                  enabled: canSave,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(labelText: 'Display name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a display name.'
                      : null,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey(
                    'identity-profile-locale-${current.profile.version}',
                  ),
                  initialValue: _locale,
                  decoration: InputDecoration(
                    labelText: strings.accountLanguagePreference,
                  ),
                  items: [
                    for (final locale in planext4uSupportedLocaleCodes)
                      DropdownMenuItem(
                        value: locale,
                        child: Text(
                          appLocaleLabels[locale]!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: canSave
                      ? (value) {
                          if (value != null) _locale = value;
                        }
                      : null,
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Text(strings.accountLanguageScopeMessage),
                const SizedBox(height: Planext4uSpacing.x2),
                if (widget.controller.hasAppLanguageAction) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('use-account-language-in-app'),
                    onPressed: widget.controller.canApplyAccountLanguage
                        ? widget.controller.useAccountLanguageInApp
                        : null,
                    icon: const Icon(Icons.language_outlined),
                    label: Text(strings.useAccountLanguageInApp),
                  ),
                  if (widget.controller.appLanguageStatus ==
                      AccountLanguageApplyStatus.applied)
                    Semantics(
                      liveRegion: true,
                      child: Text(strings.languageSavedOnDevice),
                    ),
                  if (widget.controller.appLanguageStatus ==
                      AccountLanguageApplyStatus.failure)
                    Semantics(
                      liveRegion: true,
                      child: Text(strings.languageSaveFailed),
                    ),
                ],
                const SizedBox(height: Planext4uSpacing.x3),
                TextFormField(
                  key: const ValueKey('identity-profile-time-zone'),
                  controller: _timeZone,
                  enabled: canSave,
                  maxLength: 64,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Time zone',
                    helperText: 'Use an IANA zone such as Asia/Kolkata.',
                  ),
                  validator: (value) =>
                      value == null ||
                          value.trim().isEmpty ||
                          !RegExp(
                            r'^[A-Za-z0-9._+\-/]+$',
                          ).hasMatch(value.trim())
                      ? 'Enter a valid time zone.'
                      : null,
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Planext4uSectionCard(
                  title: 'Verified contact details',
                  icon: Icons.verified_user_outlined,
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.email_outlined),
                        title: const Text('Verified email'),
                        subtitle: Text(current.profile.email ?? 'Not added'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.phone_outlined),
                        title: const Text('Verified phone'),
                        subtitle: Text(current.profile.phone ?? 'Not added'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Planext4uActionBar(
        child: FilledButton.icon(
          key: const ValueKey('save-identity-profile'),
          onPressed: canSave ? _save : null,
          icon: state.status == IdentityProfileStatus.saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: const Text('Save profile'),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await widget.controller.save(
      displayName: _displayName.text,
      locale: _locale,
      timeZone: _timeZone.text,
    );
  }
}
