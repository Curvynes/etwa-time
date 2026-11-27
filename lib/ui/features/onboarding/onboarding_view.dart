import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import '../../core/ui_sheets.dart';

/// First-launch 4-step Material 3 onboarding wizard styled in Bbc Editorial.
class OnboardingView extends StatefulWidget {
  const OnboardingView({
    super.key,
    required this.store,
    this.overrideCanInstallPackages,
  });

  final AppStore store;
  final bool? overrideCanInstallPackages;

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  static const int _totalSteps = 4;

  final PageController _pageController = PageController();
  int _currentStep = 0;

  bool _canInstallPackages = true;
  AppLifecycleListener? _lifecycleListener;

  bool get _requiresInstallPermission =>
      widget.overrideCanInstallPackages != null ||
      (defaultTargetPlatform == TargetPlatform.android &&
          widget.store.container.enablePlatformChannels);

  bool get _installPermissionSatisfied =>
      !_requiresInstallPermission || _canInstallPackages;

  late final TextEditingController _nameController;
  late final TextEditingController _stationController;
  late final TextEditingController _cityController;
  final TextEditingController _moodleUserController = TextEditingController();
  final TextEditingController _moodlePassController = TextEditingController();

  bool _showLocalMoodleForm = false;
  List<SBBStation> _stationResults = const [];
  bool _isSearchingStations = false;
  Timer? _stationDebounce;

  List<SavedWeatherPlace> _weatherResults = const [];
  bool _isSearchingWeather = false;
  Timer? _weatherDebounce;

  static const List<BBCCampus> _orderedCampuses = [
    BBCCampus.zurich,
    BBCCampus.stGallen,
    BBCCampus.bern,
  ];

  @override
  void initState() {
    super.initState();
    final prefs = widget.store.preferences;
    _nameController = TextEditingController(text: prefs.userDisplayName);
    _stationController = TextEditingController(text: prefs.commute.homeStation);
    _cityController =
        TextEditingController(text: prefs.weather.homePlace?.name ?? '');
    if (widget.overrideCanInstallPackages != null) {
      _canInstallPackages = widget.overrideCanInstallPackages!;
    } else if (_requiresInstallPermission) {
      _canInstallPackages = false;
      unawaited(_refreshInstallPermission());
      _lifecycleListener = AppLifecycleListener(
        onResume: () => unawaited(_refreshInstallPermission()),
      );
    }
  }

  Future<void> _refreshInstallPermission() async {
    if (widget.overrideCanInstallPackages != null) return;
    final allowed =
        await widget.store.container.systemBridge.canInstallPackages();
    if (!mounted) return;
    if (allowed != _canInstallPackages) {
      setState(() => _canInstallPackages = allowed);
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.overrideCanInstallPackages != oldWidget.overrideCanInstallPackages &&
        widget.overrideCanInstallPackages != null) {
      _canInstallPackages = widget.overrideCanInstallPackages!;
    }
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _stationDebounce?.cancel();
    _weatherDebounce?.cancel();
    _pageController.dispose();
    _nameController.dispose();
    _stationController.dispose();
    _cityController.dispose();
    _moodleUserController.dispose();
    _moodlePassController.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    final target = step.clamp(0, _totalSteps - 1);
    setState(() => _currentStep = target);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeInOut,
    );
  }

  String _stepTitle(int step, L10n l10n) {
    switch (step) {
      case 0:
        return l10n.onboardingStepLanguage;
      case 1:
        return l10n.onboardingStepLocationCommute;
      case 2:
        return l10n.onboardingStepAccounts;
      default:
        return l10n.onboardingStepNotifications;
    }
  }

  void _onStationQueryChanged(String value) {
    _stationDebounce?.cancel();
    final trimmed = value.trim();
    final saved = widget.store.preferences.commute.homeStation.trim();
    if (trimmed.length < 2 || trimmed.toLowerCase() == saved.toLowerCase()) {
      setState(() {
        _stationResults = const [];
        _isSearchingStations = false;
      });
      return;
    }
    setState(() => _isSearchingStations = true);
    _stationDebounce = Timer(const Duration(milliseconds: 300), () async {
      final results = await widget.store.searchSBBStations(trimmed);
      if (!mounted) return;
      if (_stationController.text.trim() != trimmed) return;
      setState(() {
        _stationResults = results.take(8).toList();
        _isSearchingStations = false;
      });
    });
  }

  Future<void> _triggerStationSearchNow() async {
    final trimmed = _stationController.text.trim();
    if (trimmed.isEmpty) return;
    setState(() => _isSearchingStations = true);
    final results = await widget.store.searchSBBStations(trimmed);
    if (!mounted) return;
    setState(() {
      _stationResults = results.take(8).toList();
      _isSearchingStations = false;
    });
  }

  void _applyHomeStation(String stationName) {
    widget.store.updatePreferences((prefs) {
      prefs.commute.homeStation = stationName;
    });
    _stationController.text = stationName;
    setState(() {
      _stationResults = const [];
      _isSearchingStations = false;
    });
    unawaited(widget.store.refreshSBBConnections());
  }

  void _onWeatherQueryChanged(String value) {
    _weatherDebounce?.cancel();
    final trimmed = value.trim();
    final saved = widget.store.preferences.weather.homePlace?.name.trim() ?? '';
    if (trimmed.length < 2 || trimmed.toLowerCase() == saved.toLowerCase()) {
      setState(() {
        _weatherResults = const [];
        _isSearchingWeather = false;
      });
      return;
    }
    setState(() => _isSearchingWeather = true);
    _weatherDebounce = Timer(const Duration(milliseconds: 300), () async {
      final results = await widget.store.searchWeatherLocations(trimmed);
      if (!mounted) return;
      if (_cityController.text.trim() != trimmed) return;
      setState(() {
        _weatherResults = results.take(8).toList();
        _isSearchingWeather = false;
      });
    });
  }

  Future<void> _triggerWeatherSearchNow() async {
    final trimmed = _cityController.text.trim();
    if (trimmed.isEmpty) return;
    setState(() => _isSearchingWeather = true);
    final results = await widget.store.searchWeatherLocations(trimmed);
    if (!mounted) return;
    setState(() {
      _weatherResults = results.take(8).toList();
      _isSearchingWeather = false;
    });
  }

  void _applyHomePlace(SavedWeatherPlace place) {
    widget.store.updatePreferences((prefs) {
      prefs.weather.homePlace = place;
    });
    _cityController.text = place.name;
    setState(() {
      _weatherResults = const [];
      _isSearchingWeather = false;
    });
    unawaited(widget.store.refreshWeather());
  }

  void _applyCustomHomeCity(String cityName) {
    SavedWeatherPlace? exact;
    for (final item in _weatherResults) {
      if (item.name.toLowerCase() == cityName.toLowerCase()) {
        exact = item;
        break;
      }
    }
    final place = exact ??
        SavedWeatherPlace(
          id: 'custom-${cityName.toLowerCase()}',
          name: cityName,
          region: null,
          countryCode: 'CH',
          latitude: 47.3769,
          longitude: 8.5417,
        );
    _applyHomePlace(place);
  }

  Future<void> _pickCommuteTime({required bool isMorning}) async {
    final commute = widget.store.preferences.commute;
    final raw =
        isMorning ? commute.morningArrivalTime : commute.eveningDepartureTime;
    final parts = raw.split(':');
    final fallbackH = isMorning ? 7 : 17;
    final fallbackM = isMorning ? 39 : 5;
    final hour = parts.isNotEmpty
        ? (int.tryParse(parts[0]) ?? fallbackH).clamp(0, 23)
        : fallbackH;
    final minute = parts.length > 1
        ? (int.tryParse(parts[1]) ?? fallbackM).clamp(0, 59)
        : fallbackM;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    widget.store.updatePreferences((prefs) {
      if (isMorning) {
        prefs.commute.morningArrivalTime = formatted;
      } else {
        prefs.commute.eveningDepartureTime = formatted;
      }
    });
    unawaited(widget.store.refreshSBBConnections());
  }

  bool get _isWeatherWidgetEnabled {
    for (final w in widget.store.preferences.dashboardWidgets) {
      if (w.kind == DashboardWidgetKind.weather) return w.isEnabled;
    }
    return true;
  }

  void _setWeatherWidgetEnabled(bool enabled) {
    widget.store.updatePreferences((prefs) {
      final idx = prefs.dashboardWidgets
          .indexWhere((w) => w.kind == DashboardWidgetKind.weather);
      if (idx >= 0) {
        prefs.dashboardWidgets[idx].isEnabled = enabled;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final canPop = _currentStep == 0 &&
            widget.store.preferences.hasCompletedOnboarding;

        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) {
              widget.store.isShowingOnboarding = false;
              return;
            }
            if (_currentStep > 0) {
              _goToStep(_currentStep - 1);
            }
          },
          child: Scaffold(
            backgroundColor: c.canvas,
            body: SafeArea(
              child: Column(
                children: [
                  _buildHeaderBar(c, l10n),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: (idx) => setState(() => _currentStep = idx),
                      children: [
                        _buildStep1LanguageAndAppearance(c, l10n),
                        _buildStep2CampusCommuteWeather(c, l10n),
                        _buildStep3Accounts(c, l10n),
                        _buildStep4Notifications(c, l10n),
                      ],
                    ),
                  ),
                  _buildFooterBar(c, l10n),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderBar(BbcColors c, L10n l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BbcSpacing.md,
        BbcSpacing.md,
        BbcSpacing.md,
        BbcSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_currentStep + 1} / $_totalSteps',
                style: BbcTypography.tabular(
                  BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                ),
              ),
              const Spacer(),
              if (!_installPermissionSatisfied && _currentStep < _totalSteps - 1)
                TextButton(
                  onPressed: () => _goToStep(_totalSteps - 1),
                  child: Text(l10n.onboardingSkip),
                )
              else if (_installPermissionSatisfied)
                TextButton(
                  onPressed: widget.store.completeOnboarding,
                  child: Text(l10n.onboardingSkip),
                ),
            ],
          ),
          const SizedBox(height: BbcSpacing.xs),
          Row(
            children: [
              for (var i = 0; i < _totalSteps; i++) ...[
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= _currentStep ? c.brandPrimary : c.surfaceSubtle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (i < _totalSteps - 1) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: BbcSpacing.sm),
          Text(
            _stepTitle(_currentStep, l10n),
            style: BbcTypography.screenTitle.copyWith(color: c.inkPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterBar(BbcColors c, L10n l10n) {
    final isLastStep = _currentStep == _totalSteps - 1;
    final canGlowFinish =
        _installPermissionSatisfied && widget.store.notificationAuthGranted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const HairlineDivider(),
        if (isLastStep && !_installPermissionSatisfied)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BbcSpacing.md,
              BbcSpacing.xs,
              BbcSpacing.md,
              0,
            ),
            child: Text(
              l10n.onboardingInstallPermissionRequiredHint,
              textAlign: TextAlign.center,
              style: BbcTypography.caption.copyWith(color: c.warning),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.md,
            vertical: BbcSpacing.sm,
          ),
          child: Row(
            children: [
              if (_currentStep > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _goToStep(_currentStep - 1),
                    style: BbcButtonStyles.secondary(context),
                    child: Text(l10n.onboardingBack),
                  ),
                ),
                const SizedBox(width: BbcSpacing.sm),
              ],
              Expanded(
                flex: 2,
                child: !isLastStep
                    ? BbcGradientButton(
                        label: l10n.onboardingNext,
                        onPressed: () => _goToStep(_currentStep + 1),
                      )
                    : (canGlowFinish
                        ? BbcGradientButton(
                            label: l10n.onboardingFinish,
                            onPressed: widget.store.completeOnboarding,
                          )
                        : OutlinedButton(
                            onPressed: _installPermissionSatisfied
                                ? widget.store.completeOnboarding
                                : null,
                            style: BbcButtonStyles.secondary(context),
                            child: Text(l10n.onboardingFinish),
                          )),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // MARK: - Step 1: Username, Language & Appearance

  Widget _buildStep1LanguageAndAppearance(BbcColors c, L10n l10n) {
    final greetingPreview =
        l10n.greeting(widget.store.preferences.userDisplayName);

    return ListView(
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  SourceBadge(label: 'Etwa Time', color: c.brandPrimary),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              Text(
                greetingPreview,
                style: BbcTypography.screenTitle.copyWith(color: c.inkPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.onboardingWelcomeTitle,
                style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.onboardingWelcomeBody,
                style: BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.displayNameLabel,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
              const SizedBox(height: BbcSpacing.xs),
              TextField(
                controller: _nameController,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: l10n.displayNamePlaceholder,
                ),
                onChanged: (value) {
                  widget.store.updatePreferences((prefs) {
                    prefs.userDisplayName = value;
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.languageLabel,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
              const SizedBox(height: BbcSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AppLanguage>(
                  showSelectedIcon: false,
                  segments: [
                    for (final lang in AppLanguage.values)
                      ButtonSegment<AppLanguage>(
                        value: lang,
                        label: Text(lang.displayLabel),
                      ),
                  ],
                  selected: {widget.store.preferences.language},
                  onSelectionChanged: (sel) {
                    if (sel.isEmpty) return;
                    widget.store.updatePreferences((prefs) {
                      prefs.language = sel.first;
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.appearanceLabel,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
              const SizedBox(height: BbcSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AppearancePreference>(
                  showSelectedIcon: false,
                  segments: [
                    for (final pref in AppearancePreference.values)
                      ButtonSegment<AppearancePreference>(
                        value: pref,
                        label: Text(
                          pref.displayLabel(widget.store.preferences.language),
                        ),
                      ),
                  ],
                  selected: {widget.store.preferences.appearance},
                  onSelectionChanged: (sel) {
                    if (sel.isEmpty) return;
                    widget.store.updatePreferences((prefs) {
                      prefs.appearance = sel.first;
                    });
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // MARK: - Step 2: Campus, SBB Commute & Weather (NO TAM widget)

  Widget _buildStep2CampusCommuteWeather(BbcColors c, L10n l10n) {
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final commute = widget.store.preferences.commute;
    final trimmedStation = _stationController.text.trim();
    final savedStation = commute.homeStation.trim();

    final trimmedCity = _cityController.text.trim();
    final savedCity = widget.store.preferences.weather.homePlace?.name.trim() ?? '';
    final weatherEnabled = _isWeatherWidgetEnabled;

    return ListView(
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.apartment_rounded, size: 18, color: c.brandPrimary),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      l10n.bbcCampusHeader,
                      style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                l10n.bbcCampusAutoHint,
                style: BbcTypography.caption.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: BbcSpacing.sm),
              for (var i = 0; i < _orderedCampuses.length; i++) ...[
                _CampusRow(
                  campus: _orderedCampuses[i],
                  isSelected: commute.selectedCampus == _orderedCampuses[i],
                  onTap: () =>
                      widget.store.selectBBCCampus(_orderedCampuses[i]),
                ),
                if (i < _orderedCampuses.length - 1)
                  const SizedBox(height: BbcSpacing.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.train_rounded, size: 18, color: c.sbbRed),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      l10n.homeStationLabel,
                      style: BbcTypography.cardTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                  ),
                  if (savedStation.isNotEmpty)
                    SourceBadge(label: savedStation, color: c.positive),
                ],
              ),
              const SizedBox(height: BbcSpacing.xs),
              TextField(
                controller: _stationController,
                autocorrect: false,
                onChanged: _onStationQueryChanged,
                onSubmitted: (_) => _triggerStationSearchNow(),
                decoration: InputDecoration(
                  hintText: l10n.searchStationPlaceholder,
                  suffixIcon: IconButton(
                    onPressed: _triggerStationSearchNow,
                    icon: Icon(Icons.search_rounded, color: c.brandPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.searchAnyPlaceHint,
                style: BbcTypography.caption.copyWith(color: c.inkSecondary),
              ),
              if (trimmedStation.isNotEmpty &&
                  trimmedStation != savedStation) ...[
                const SizedBox(height: BbcSpacing.xs),
                _CustomPlaceButton(
                  label: l10n.useCustomPlaceLabel(trimmedStation),
                  onTap: () => _applyHomeStation(trimmedStation),
                ),
              ],
              if (_isSearchingStations) ...[
                const SizedBox(height: BbcSpacing.xs),
                const LinearProgressIndicator(minHeight: 2),
              ] else if (_stationResults.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.xs),
                _SearchResultsList(
                  children: [
                    for (var i = 0; i < _stationResults.length; i++) ...[
                      ListTile(
                        dense: true,
                        title: Text(
                          _stationResults[i].name,
                          style: BbcTypography.bodyMedium.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        trailing: _stationResults[i].name == savedStation
                            ? Icon(Icons.check_rounded, color: c.positive)
                            : null,
                        onTap: () => _applyHomeStation(_stationResults[i].name),
                      ),
                      if (i < _stationResults.length - 1)
                        const HairlineDivider(),
                    ],
                  ],
                ),
              ],
              if (commute.workplaceStation.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.workplaceStationLabel,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Flexible(
                      child: Text(
                        commute.workplaceStation,
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.captionBold.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: BbcSpacing.sm),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: commute.useMorningArrivalTime,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.morningArrivalToggle,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (enabled) {
                  widget.store.updatePreferences((prefs) {
                    prefs.commute.useMorningArrivalTime = enabled;
                    if (!enabled && prefs.commute.useEveningDepartureTime) {
                      prefs.commute.activePeriod = CommuteLegPeriod.evening;
                    } else if (enabled && !prefs.commute.useEveningDepartureTime) {
                      prefs.commute.activePeriod = CommuteLegPeriod.morning;
                    }
                  });
                  unawaited(widget.store.refreshSBBConnections());
                },
              ),
              if (commute.useMorningArrivalTime)
                _TimePickerRow(
                  label: l10n.arriveByPrefix,
                  timeText: commute.morningArrivalTime,
                  onTap: () => _pickCommuteTime(isMorning: true),
                ),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: commute.useEveningDepartureTime,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.eveningDepartureToggle,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (enabled) {
                  widget.store.updatePreferences((prefs) {
                    prefs.commute.useEveningDepartureTime = enabled;
                    if (!enabled && prefs.commute.useMorningArrivalTime) {
                      prefs.commute.activePeriod = CommuteLegPeriod.morning;
                    } else if (enabled && !prefs.commute.useMorningArrivalTime) {
                      prefs.commute.activePeriod = CommuteLegPeriod.evening;
                    }
                  });
                  unawaited(widget.store.refreshSBBConnections());
                },
              ),
              if (commute.useEveningDepartureTime)
                _TimePickerRow(
                  label: l10n.departFromPrefix,
                  timeText: commute.eveningDepartureTime,
                  onTap: () => _pickCommuteTime(isMorning: false),
                ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.wb_sunny_outlined, size: 18, color: c.brandBlue),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      '${l10n.weatherTitle} (${l10n.meteoSwissAttribution} / Open-Meteo)',
                      style: BbcTypography.cardTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                  ),
                  Switch(
                    value: weatherEnabled,
                    activeThumbColor: c.brandPrimary,
                    onChanged: _setWeatherWidgetEnabled,
                  ),
                ],
              ),
              if (!weatherEnabled)
                Text(
                  isDe
                      ? 'Wetter-Widget auf der Übersicht ausgeblendet.'
                      : 'Weather widget hidden on Dashboard.',
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                )
              else ...[
                const SizedBox(height: BbcSpacing.xs),
                Row(
                  children: [
                    Text(
                      l10n.homeWeatherLabel,
                      style: BbcTypography.captionBold.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const Spacer(),
                    if (savedCity.isNotEmpty)
                      SourceBadge(label: savedCity, color: c.positive),
                  ],
                ),
                const SizedBox(height: BbcSpacing.xs),
                TextField(
                  controller: _cityController,
                  autocorrect: false,
                  onChanged: _onWeatherQueryChanged,
                  onSubmitted: (_) => _triggerWeatherSearchNow(),
                  decoration: InputDecoration(
                    hintText: l10n.searchCityPlaceholder,
                    suffixIcon: IconButton(
                      onPressed: _triggerWeatherSearchNow,
                      icon: Icon(Icons.search_rounded, color: c.brandPrimary),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.searchAnyPlaceHint,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                if (trimmedCity.isNotEmpty && trimmedCity != savedCity) ...[
                  const SizedBox(height: BbcSpacing.xs),
                  _CustomPlaceButton(
                    label: l10n.useCustomPlaceLabel(trimmedCity),
                    onTap: () => _applyCustomHomeCity(trimmedCity),
                  ),
                ],
                if (_isSearchingWeather) ...[
                  const SizedBox(height: BbcSpacing.xs),
                  const LinearProgressIndicator(minHeight: 2),
                ] else if (_weatherResults.isNotEmpty) ...[
                  const SizedBox(height: BbcSpacing.xs),
                  _SearchResultsList(
                    children: [
                      for (var i = 0; i < _weatherResults.length; i++) ...[
                        ListTile(
                          dense: true,
                          title: Text(
                            _weatherResults[i].name,
                            style: BbcTypography.bodyMedium.copyWith(
                              color: c.inkPrimary,
                            ),
                          ),
                          subtitle: _weatherResults[i].subtitle.isNotEmpty
                              ? Text(
                                  _weatherResults[i].subtitle,
                                  style: BbcTypography.caption.copyWith(
                                    color: c.inkSecondary,
                                  ),
                                )
                              : null,
                          onTap: () => _applyHomePlace(_weatherResults[i]),
                        ),
                        if (i < _weatherResults.length - 1)
                          const HairlineDivider(),
                      ],
                    ],
                  ),
                ],
                if (widget.store.preferences.weather.workplacePlace != null) ...[
                  const SizedBox(height: BbcSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.workplaceWeatherLabel,
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ),
                      Text(
                        widget.store.preferences.weather.workplacePlace!.name,
                        style: BbcTypography.captionBold.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  // MARK: - Step 3: Accounts (Extranet, Moodle, TAM, ICS, Calendar)

  Widget _buildStep3Accounts(BbcColors c, L10n l10n) {
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final extranet = widget.store.extranetConnection;
    final moodle = widget.store.moodleConnection;

    return ListView(
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        Text(
          l10n.connectSubtitle,
          style: BbcTypography.body.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _accountIcon(Icons.account_balance_outlined, c.brandBlue),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isDe ? 'Bbc Extranet' : 'BBCAG Extranet',
                          style: BbcTypography.sectionTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        Text(
                          l10n.extranetSubtitle,
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SourceBadge(
                    label: extranet.isConnected
                        ? (extranet.accountLabel ?? l10n.connected)
                        : l10n.notConnected,
                    color: extranet.isConnected ? c.positive : c.inkTertiary,
                  ),
                ],
              ),
              if (extranet.kind == PlatformConnectionKind.error &&
                  (extranet.errorMessage ?? '').isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.error,
                  message: extranet.errorMessage!,
                ),
              ],
              const SizedBox(height: BbcSpacing.sm),
              if (extranet.isConnected)
                Wrap(
                  spacing: BbcSpacing.xs,
                  children: [
                    OutlinedButton(
                      onPressed: () => widget.store.beginExtranetSignIn(),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(l10n.reconnect),
                    ),
                    OutlinedButton(
                      onPressed: () => widget.store.logoutExtranet(),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(l10n.signOut),
                    ),
                  ],
                )
              else
                FilledButton(
                  onPressed: extranet.kind == PlatformConnectionKind.connecting
                      ? null
                      : () => widget.store.beginExtranetSignIn(),
                  style: BbcButtonStyles.primary(context),
                  child: Text(
                    extranet.kind == PlatformConnectionKind.connecting
                        ? l10n.openingExtranetLogin
                        : l10n.signInExtranet,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _accountIcon(Icons.menu_book_outlined, c.brandMagenta),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isDe ? 'Bbc Moodle' : 'BBCAG Moodle',
                          style: BbcTypography.sectionTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        Text(
                          l10n.moodleSubtitle,
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SourceBadge(
                    label: moodle.isConnected
                        ? (moodle.accountLabel ?? l10n.connected)
                        : l10n.notConnected,
                    color: moodle.isConnected ? c.positive : c.inkTertiary,
                  ),
                ],
              ),
              if (moodle.kind == PlatformConnectionKind.error &&
                  (moodle.errorMessage ?? '').isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.error,
                  message: moodle.errorMessage!,
                ),
              ],
              const SizedBox(height: BbcSpacing.sm),
              if (moodle.isConnected)
                Wrap(
                  spacing: BbcSpacing.xs,
                  children: [
                    OutlinedButton(
                      onPressed: () => widget.store.beginMoodleSSOSignIn(),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(l10n.reconnect),
                    ),
                    OutlinedButton(
                      onPressed: () => widget.store.logoutMoodle(),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(l10n.signOut),
                    ),
                  ],
                )
              else ...[
                FilledButton(
                  onPressed: moodle.kind == PlatformConnectionKind.connecting
                      ? null
                      : () => widget.store.beginMoodleSSOSignIn(),
                  style: BbcButtonStyles.primary(context),
                  child: Text(
                    moodle.kind == PlatformConnectionKind.connecting
                        ? l10n.connectingMoodle
                        : l10n.signInMoodleSSO,
                  ),
                ),
                const SizedBox(height: BbcSpacing.xs),
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(top: BbcSpacing.xs),
                    initiallyExpanded: _showLocalMoodleForm,
                    onExpansionChanged: (v) =>
                        setState(() => _showLocalMoodleForm = v),
                    title: Text(
                      l10n.moodleLocalDisclosure,
                      style: BbcTypography.captionBold.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    children: [
                      Text(
                        l10n.moodleLocalCredsHint,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: BbcSpacing.xs),
                      TextField(
                        controller: _moodleUserController,
                        autocorrect: false,
                        decoration: InputDecoration(
                          hintText: l10n.usernamePlaceholder,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: BbcSpacing.xs),
                      TextField(
                        controller: _moodlePassController,
                        obscureText: true,
                        autocorrect: false,
                        decoration: InputDecoration(
                          hintText: l10n.passwordPlaceholder,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: BbcSpacing.sm),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: _moodleUserController.text.trim().isEmpty ||
                                  _moodlePassController.text.isEmpty ||
                                  moodle.kind ==
                                      PlatformConnectionKind.connecting
                              ? null
                              : () {
                                  final user =
                                      _moodleUserController.text.trim();
                                  final pass = _moodlePassController.text;
                                  _moodlePassController.clear();
                                  widget.store.signInMoodleWithCredentials(
                                    username: user,
                                    password: pass,
                                  );
                                },
                          style: BbcButtonStyles.secondary(context),
                          child: Text(l10n.signInWithCredentials),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(child: TAMConnectionsView(store: widget.store)),
        const SizedBox(height: BbcSpacing.md),
        _buildOutlookOnboardingCard(c, l10n, isDe),
        const SizedBox(height: BbcSpacing.md),
        OutlinedButton(
          onPressed: () => _goToStep(3),
          style: BbcButtonStyles.secondary(context),
          child: Text(l10n.onboardingSkipStep),
        ),
      ],
    );
  }

  Widget _buildOutlookOnboardingCard(BbcColors c, L10n l10n, bool isDe) {
    final prefs = widget.store.preferences;
    final connected = prefs.isOutlookConnected;
    final email = prefs.outlookAccountEmail.trim();
    final selectedCount =
        prefs.outlookCalendars.where((cal) => cal.isSelected).length;

    return BbcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _accountIcon(Icons.calendar_month_outlined, c.brandBlue),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.microsoftOutlookTitle,
                      style: BbcTypography.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    Text(
                      connected && email.isNotEmpty
                          ? email
                          : l10n.outlookCalendarPickerSubtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.caption.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BbcSpacing.xs),
              SourceBadge(
                label: connected ? l10n.connected : l10n.notConnected,
                color: connected ? c.positive : c.inkTertiary,
              ),
            ],
          ),
          if (connected) ...[
            const SizedBox(height: BbcSpacing.xs),
            Text(
              selectedCount > 0
                  ? (isDe
                      ? '$selectedCount Kalender ausgewählt'
                      : '$selectedCount calendars selected')
                  : l10n.noCalendarsSelectedLabel,
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
          ],
          const SizedBox(height: BbcSpacing.sm),
          if (connected)
            Wrap(
              spacing: BbcSpacing.xs,
              runSpacing: BbcSpacing.xs,
              children: [
                OutlinedButton(
                  onPressed: widget.store.openOutlookLoginSheet,
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.manageCalendarsLabel),
                ),
                OutlinedButton(
                  onPressed: () =>
                      unawaited(widget.store.disconnectOutlook()),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(isDe ? 'Trennen' : 'Disconnect'),
                ),
              ],
            )
          else
            FilledButton(
              onPressed: widget.store.openOutlookLoginSheet,
              style: BbcButtonStyles.primary(context),
              child: Text(l10n.signInWithMicrosoftAccount),
            ),
        ],
      ),
    );
  }

  // MARK: - Step 4: Notifications

  Widget _buildStep4Notifications(BbcColors c, L10n l10n) {
    final prefs = widget.store.preferences.notifications;

    return ListView(
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        if (_requiresInstallPermission) ...[
          BbcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _accountIcon(Icons.system_update_rounded, c.brandPrimary),
                    const SizedBox(width: BbcSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.onboardingInstallUpdatesTitle,
                        style: BbcTypography.sectionTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                    SourceBadge(
                      label: _canInstallPackages
                          ? l10n.onboardingAllowedBadge
                          : l10n.onboardingRequiredBadge,
                      color: _canInstallPackages ? c.positive : c.warning,
                    ),
                  ],
                ),
                const SizedBox(height: BbcSpacing.xs),
                Text(
                  l10n.onboardingInstallUpdatesBody,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                const SizedBox(height: BbcSpacing.sm),
                FilledButton(
                  onPressed: () async {
                    await widget.store.container.systemBridge
                        .openInstallUnknownAppsSettings();
                    await _refreshInstallPermission();
                  },
                  style: _canInstallPackages
                      ? BbcButtonStyles.secondary(context)
                      : BbcButtonStyles.primary(context),
                  child: Text(l10n.onboardingAllowUpdatesButton),
                ),
              ],
            ),
          ),
          const SizedBox(height: BbcSpacing.md),
        ],
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _accountIcon(Icons.notifications_active_outlined, c.brandPrimary),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(
                    child: Text(
                      l10n.settingsNotifications,
                      style: BbcTypography.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                  ),
                  if (widget.store.notificationAuthGranted)
                    SourceBadge(label: l10n.connected, color: c.positive),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              FilledButton(
                onPressed: () => widget.store.requestNotificationPermission(),
                style: widget.store.notificationAuthGranted
                    ? BbcButtonStyles.secondary(context)
                    : BbcButtonStyles.primary(context),
                child: Text(l10n.enableNotificationsLabel),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _notifSwitch(
                c,
                l10n.notifNewGradesLabel,
                prefs.notifyNewGrades,
                (v) => _updateNotif((n) => n.notifyNewGrades = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifCancelledLessonLabel,
                prefs.notifyCancelledSchoolLessons,
                (v) => _updateNotif((n) => n.notifyCancelledSchoolLessons = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifCancelledTrainLabel,
                prefs.notifyCancelledTrains,
                (v) => _updateNotif((n) => n.notifyCancelledTrains = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifExtranetApprovalLabel,
                prefs.notifyExtranetApprovals,
                (v) => _updateNotif((n) => n.notifyExtranetApprovals = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifMonthlyTimeLabel,
                prefs.notifyMonthlyTimeSubmission,
                (v) => _updateNotif((n) => n.notifyMonthlyTimeSubmission = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifRemindersLabel,
                prefs.notifyPersonalReminders,
                (v) => _updateNotif((n) => n.notifyPersonalReminders = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notifSwitch(
    BbcColors c,
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      value: value,
      activeThumbColor: c.brandPrimary,
      title: Text(
        title,
        style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
      ),
      onChanged: onChanged,
    );
  }

  void _updateNotif(void Function(NotificationPreferences n) update) {
    widget.store.updatePreferences((prefs) {
      update(prefs.notifications);
    });
    widget.store.syncNotificationSchedules();
  }

  Widget _accountIcon(IconData icon, Color tint) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: tint),
    );
  }
}

class _CampusRow extends StatelessWidget {
  const _CampusRow({
    required this.campus,
    required this.isSelected,
    required this.onTap,
  });

  final BBCCampus campus;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(BbcRadius.nested),
      child: Container(
        padding: const EdgeInsets.all(BbcSpacing.sm),
        decoration: BoxDecoration(
          color: c.canvas,
          borderRadius: BorderRadius.circular(BbcRadius.nested),
          border: Border.all(
            color: isSelected ? c.brandPrimary : c.hairline,
            width: isSelected ? 1.5 : BbcBorder.hairline,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        campus.displayName,
                        style: BbcTypography.cardTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                      Text(
                        '· ${campus.workplaceLabel}',
                        style: BbcTypography.captionBold.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    campus.streetAddress,
                    style: BbcTypography.caption.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.train_rounded,
                        size: 12,
                        color: isSelected ? c.brandPrimary : c.inkTertiary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          campus.nearestSBBStation,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption.copyWith(
                            color: isSelected ? c.brandPrimary : c.inkTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected ? c.brandPrimary : c.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomPlaceButton extends StatelessWidget {
  const _CustomPlaceButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(BbcRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.brandPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(BbcRadius.control),
        ),
        child: Row(
          children: [
            Icon(Icons.add_circle_outline, size: 16, color: c.brandPrimary),
            const SizedBox(width: BbcSpacing.xs),
            Expanded(
              child: Text(
                label,
                style: BbcTypography.captionBold.copyWith(
                  color: c.brandPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  const _SearchResultsList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Container(
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(BbcRadius.control),
        border: Border.all(color: c.hairline, width: BbcBorder.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _TimePickerRow extends StatelessWidget {
  const _TimePickerRow({
    required this.label,
    required this.timeText,
    required this.onTap,
  });

  final String label;
  final String timeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: BbcSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
            ),
          ),
          OutlinedButton.icon(
            onPressed: onTap,
            style: BbcButtonStyles.compactNeutral(context),
            icon: const Icon(Icons.schedule_rounded, size: 15),
            label: Text(
              timeText,
              style: BbcTypography.tabular(
                BbcTypography.captionBold.copyWith(color: c.inkPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
