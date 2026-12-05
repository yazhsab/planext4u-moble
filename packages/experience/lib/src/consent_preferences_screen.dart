import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'bootstrap.dart';
import 'consent.dart';

final class ConsentPreferencesScreen extends StatefulWidget {
  const ConsentPreferencesScreen({
    required this.controller,
    required this.bootstrap,
    this.advertisingPrivacyOptionsBuilder,
    super.key,
  });
  final ConsentController controller;
  final BootstrapController bootstrap;
  final WidgetBuilder? advertisingPrivacyOptionsBuilder;
  @override
  State<ConsentPreferencesScreen> createState() =>
      _ConsentPreferencesScreenState();
}

class _ConsentPreferencesScreenState extends State<ConsentPreferencesScreen> {
  String? _message;
  int _reloadEpoch = 0;
  @override
  void initState() {
    super.initState();
    _listen();
    _scheduleReload();
  }

  void _scheduleReload() {
    final epoch = ++_reloadEpoch;
    final controller = widget.controller, bootstrap = widget.bootstrap;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          epoch != _reloadEpoch ||
          controller != widget.controller ||
          bootstrap != widget.bootstrap) {
        return;
      }
      unawaited(_reload());
    });
  }

  void _listen() {
    widget.controller.addListener(_changed);
    widget.bootstrap.addListener(_changed);
  }

  void _unlisten(ConsentPreferencesScreen target) {
    target.controller.removeListener(_changed);
    target.bootstrap.removeListener(_changed);
  }

  @override
  void didUpdateWidget(ConsentPreferencesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.bootstrap != widget.bootstrap) {
      _unlisten(oldWidget);
      _message = null;
      _listen();
      _scheduleReload();
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    final controller = widget.controller, bootstrap = widget.bootstrap;
    try {
      await Future.wait([controller.load(), bootstrap.load()]);
      if (mounted &&
          controller == widget.controller &&
          bootstrap == widget.bootstrap) {
        setState(() => _message = null);
      }
    } catch (_) {
      if (mounted &&
          controller == widget.controller &&
          bootstrap == widget.bootstrap) {
        setState(
          () => _message =
              'Your current privacy choices could not be loaded. Try again.',
        );
      }
    }
  }

  Future<void> _update(
    ConsentPolicy policy,
    ConsentPurpose purpose,
    bool granted,
  ) async {
    final controller = widget.controller;
    try {
      await controller.setConsent(
        purpose: purpose,
        granted: granted,
        policyVersion: policy.policyVersion,
      );
      if (mounted && controller == widget.controller) {
        setState(() => _message = 'Your choice was saved.');
      }
    } catch (_) {
      if (mounted && controller == widget.controller) {
        setState(
          () => _message =
              'Your choice could not be confirmed. Refresh before trying again.',
        );
      }
    }
  }

  @override
  void dispose() {
    _reloadEpoch++;
    _unlisten(widget);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = widget.bootstrap.state, controller = widget.controller;
    final policies = bootstrap.config.consentPolicies;
    final current =
        bootstrap.status == BootstrapStatus.ready && !controller.loading;
    final seen = <String>{};
    final valid = policies.every(
      (p) =>
          seen.add(p.purpose) &&
          RegExp(r'^[A-Za-z0-9._:-]{1,64}$').hasMatch(p.policyVersion) &&
          ConsentPurpose.values.any((v) => v.wireValue == p.purpose) &&
          (!p.required ||
              const {'TERMS_OF_SERVICE', 'PRIVACY_POLICY'}.contains(p.purpose)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy choices')),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                const Planext4uSectionHeader(
                  title: 'You control your permissions',
                  subtitle:
                      'Manage account policies and optional data choices. Optional permissions do not unlock welcome or referral rewards.',
                ),
                const SizedBox(height: 20),
                if (!current || !valid)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Current policy choices are unavailable. Refresh to manage them.',
                      ),
                    ),
                  ),
                if (current && valid && policies.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No privacy choices have been published for your account.',
                      ),
                    ),
                  ),
                if (valid)
                  ...policies.map((policy) {
                    final purpose = ConsentPurpose.values.singleWhere(
                      (v) => v.wireValue == policy.purpose,
                    );
                    final saving = controller.updating(purpose);
                    return Card(
                      child: SwitchListTile.adaptive(
                        title: Text(_label(purpose)),
                        subtitle: Text(
                          '${policy.required ? 'Account onboarding policy' : 'Optional'} · ${policy.policyVersion}${saving ? '\nSaving your choice…' : ''}',
                        ),
                        value: controller.granted(
                          purpose,
                          policy.policyVersion,
                        ),
                        onChanged: current && !saving
                            ? (value) => _update(policy, purpose, value)
                            : null,
                      ),
                    );
                  }),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      _message!,
                      semanticsLabel: 'Privacy status: $_message',
                    ),
                  ),
                if (widget.advertisingPrivacyOptionsBuilder != null)
                  widget.advertisingPrivacyOptionsBuilder!(context),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: controller.loading ? null : _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh privacy choices'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _label(ConsentPurpose purpose) => switch (purpose) {
    ConsentPurpose.termsOfService => 'Terms of service',
    ConsentPurpose.privacyPolicy => 'Privacy policy',
    ConsentPurpose.analytics => 'Analytics',
    ConsentPurpose.advertising => 'Advertising',
    ConsentPurpose.marketing => 'Marketing',
    ConsentPurpose.locationServiceability =>
      'Location for service availability',
    ConsentPurpose.locationDelivery => 'Location for delivery',
  };
}
