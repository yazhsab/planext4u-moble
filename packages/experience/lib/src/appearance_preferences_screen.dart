import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'appearance_preferences.dart';
import 'app_locale.dart';
import 'localization.dart';

final class AppearancePreferencesScreen extends StatefulWidget {
  const AppearancePreferencesScreen({required this.controller, super.key});

  final AppearancePreferencesController controller;

  @override
  State<AppearancePreferencesScreen> createState() =>
      _AppearancePreferencesScreenState();
}

class _AppearancePreferencesScreenState
    extends State<AppearancePreferencesScreen> {
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.state.status == AppearancePreferencesStatus.idle) {
      unawaited(widget.controller.load());
    }
  }

  @override
  void didUpdateWidget(AppearancePreferencesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      if (widget.controller.state.status == AppearancePreferencesStatus.idle) {
        unawaited(widget.controller.load());
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final controller = widget.controller;
    final notice = controller.state.notice;
    if (notice != AppearanceNotice.saveFailed &&
        notice != AppearanceNotice.restoreFailed) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(controller, widget.controller) &&
          controller.state.notice == notice &&
          _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.appearance;
    final state = widget.controller.state;
    final notice = switch (state.notice) {
      AppearanceNotice.saved => copy(AppearanceText.saved),
      AppearanceNotice.restoreFailed => copy(AppearanceText.restoreFailed),
      AppearanceNotice.saveFailed => copy(AppearanceText.saveFailed),
      null => state.message,
    };
    if (state.status == AppearancePreferencesStatus.loading) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(kToolbarHeight),
          title: Text(copy(AppearanceText.title)),
        ),
        body: Planext4uReadingPane(
          child: SafeArea(
            child: Planext4uStatePanel(
              state: Planext4uViewState.loading,
              title: copy(AppearanceText.loadingTitle),
              message: copy(AppearanceText.loadingMessage),
            ),
          ),
        ),
      );
    }
    final preferences = state.preferences;
    final enabled = !state.busy;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.textScalerOf(context).scale(kToolbarHeight),
        title: Text(copy(AppearanceText.title)),
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            controller: _scroll,
            key: const ValueKey('appearance-preferences-list'),
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              if (notice != null)
                Card(
                  child: ListTile(
                    leading: Icon(
                      state.status == AppearancePreferencesStatus.failure
                          ? Icons.warning_amber_outlined
                          : Icons.check_circle_outline,
                    ),
                    title: Semantics(liveRegion: true, child: Text(notice)),
                    trailing: IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonLabel,
                      onPressed: widget.controller.clearMessage,
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              Planext4uPageLead(
                title: copy(AppearanceText.headline),
                icon: Icons.contrast_outlined,
                description: copy(AppearanceText.intro),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionCard(
                title: copy(AppearanceText.theme),
                subtitle: copy(AppearanceText.themeDescription),
                child: RadioGroup<AppearanceThemePreference>(
                  groupValue: preferences.theme,
                  onChanged: (value) {
                    if (enabled && value != null) {
                      widget.controller.setTheme(value);
                    }
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final value in AppearanceThemePreference.values)
                        RadioListTile<AppearanceThemePreference>(
                          key: ValueKey('appearance-theme-${value.wireValue}'),
                          value: value,
                          enabled: enabled,
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(_themeIcon(value)),
                          title: Text(
                            copy(switch (value) {
                              AppearanceThemePreference.system =>
                                AppearanceText.systemTheme,
                              AppearanceThemePreference.light =>
                                AppearanceText.lightTheme,
                              AppearanceThemePreference.dark =>
                                AppearanceText.darkTheme,
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionCard(
                title: strings.appLanguage,
                subtitle: strings.languageScopeMessage,
                child: DropdownButtonFormField<String>(
                  key: ValueKey(
                    'appearance-language-${preferences.localeCode ?? 'SYSTEM'}',
                  ),
                  initialValue: preferences.localeCode ?? 'SYSTEM',
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.language_outlined),
                    labelText: strings.appLanguage,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'SYSTEM',
                      child: Text(
                        strings.deviceLanguage,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final entry in appLocaleLabels.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: enabled
                      ? (value) => widget.controller.setLocale(
                          value == 'SYSTEM' ? null : value,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionCard(
                title: copy(AppearanceText.textSize),
                subtitle: copy(AppearanceText.textSizeDescription),
                child: Semantics(
                  container: true,
                  label: copy(AppearanceText.minimumTextSize),
                  child: RadioGroup<AppearanceTextScalePreference>(
                    groupValue: preferences.textScale,
                    onChanged: (value) {
                      if (enabled && value != null) {
                        widget.controller.setTextScale(value);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final value
                            in AppearanceTextScalePreference.values)
                          RadioListTile<AppearanceTextScalePreference>(
                            key: ValueKey('appearance-text-${value.wireValue}'),
                            value: value,
                            enabled: enabled,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              copy(switch (value) {
                                AppearanceTextScalePreference.system =>
                                  AppearanceText.systemTextSize,
                                AppearanceTextScalePreference.large =>
                                  AppearanceText.largeTextSize,
                                AppearanceTextScalePreference.extraLarge =>
                                  AppearanceText.extraLargeTextSize,
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionCard(
                title: copy(AppearanceText.comfort),
                subtitle: copy(AppearanceText.comfortDescription),
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      key: const ValueKey('appearance-reduce-motion'),
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.motion_photos_off_outlined),
                      title: Text(copy(AppearanceText.reduceMotion)),
                      subtitle: Text(
                        copy(AppearanceText.reduceMotionDescription),
                      ),
                      value: preferences.reduceMotion,
                      onChanged: enabled
                          ? widget.controller.setReduceMotion
                          : null,
                    ),
                    SwitchListTile.adaptive(
                      key: const ValueKey('appearance-data-saver'),
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.data_saver_on_outlined),
                      title: Text(copy(AppearanceText.dataSaver)),
                      subtitle: Text(copy(AppearanceText.dataSaverDescription)),
                      value: preferences.dataSaver,
                      onChanged: enabled
                          ? widget.controller.setDataSaver
                          : null,
                    ),
                  ],
                ),
              ),
              if (state.status == AppearancePreferencesStatus.saving)
                Padding(
                  padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
                  child: LinearProgressIndicator(
                    semanticsLabel: copy(AppearanceText.saving),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _themeIcon(AppearanceThemePreference value) => switch (value) {
    AppearanceThemePreference.system => Icons.settings_brightness_outlined,
    AppearanceThemePreference.light => Icons.light_mode_outlined,
    AppearanceThemePreference.dark => Icons.dark_mode_outlined,
  };
}
