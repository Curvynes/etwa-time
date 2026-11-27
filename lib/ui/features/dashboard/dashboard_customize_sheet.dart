import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Modal sheet wrapping [OverviewSettingsBody] for Dashboard customization.
class DashboardCustomizeSheet extends StatelessWidget {
  const DashboardCustomizeSheet({
    super.key,
    required this.store,
    this.focusCommuteSection = false,
  });

  final AppStore store;
  final bool focusCommuteSection;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final l10n = L10n(store.preferences.language);
        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            leading: const SizedBox(width: 72),
            title: Text(l10n.customizeOverview),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: BbcSpacing.sm),
                child: FilledButton(
                  style: BbcButtonStyles.compactPrimary(context),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.done),
                ),
              ),
            ],
          ),
          body: OverviewSettingsBody(
            store: store,
            focusCommuteSection: focusCommuteSection,
          ),
        );
      },
    );
  }
}

/// Shared overview widget order, single Bbc Standort, SBB commute, and weather configuration body.
class OverviewSettingsBody extends StatefulWidget {
  const OverviewSettingsBody({
    super.key,
    required this.store,
    this.focusCommuteSection = false,
  });

  final AppStore store;
  final bool focusCommuteSection;

  @override
  State<OverviewSettingsBody> createState() => _OverviewSettingsBodyState();
}

enum _RouteEndpoint { home, workplace }

class _OverviewSettingsBodyState extends State<OverviewSettingsBody> {
  final _commuteSectionKey = GlobalKey();
  final _homeStationController = TextEditingController();
  final _workStationController = TextEditingController();
  final _homeCityController = TextEditingController();
  final _workCityController = TextEditingController();

  final _manualLineController = TextEditingController();
  final _manualFromController = TextEditingController();
  final _manualToController = TextEditingController();
  final _manualDepController = TextEditingController();
  final _manualArrController = TextEditingController();
  final _manualPlatformController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllersFromStore();
    if (widget.focusCommuteSection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _commuteSectionKey.currentContext;
        if (ctx != null && mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            alignment: 0.08,
          );
        }
      });
    }
  }

  void _syncControllersFromStore() {
    final prefs = widget.store.preferences;
    _homeStationController.text = prefs.commute.homeStation;
    _workStationController.text = prefs.commute.workplaceStation;
    _homeCityController.text = prefs.weather.homePlace?.name ?? '';
    _workCityController.text = prefs.weather.workplacePlace?.name ?? '';
  }

  @override
  void dispose() {
    _homeStationController.dispose();
    _workStationController.dispose();
    _homeCityController.dispose();
    _workCityController.dispose();
    _manualLineController.dispose();
    _manualFromController.dispose();
    _manualToController.dispose();
    _manualDepController.dispose();
    _manualArrController.dispose();
    _manualPlatformController.dispose();
    super.dispose();
  }

  AppStore get _store => widget.store;
  L10n get _l10n => L10n(_store.preferences.language);

  BBCCampus? get _selectedCampus {
    final commute = _store.preferences.commute;
    if (commute.selectedCampus != null) return commute.selectedCampus;
    for (final campus in BBCCampus.values) {
      if (campus.nearestSBBStation == commute.workplaceStation) return campus;
    }
    final place = _store.preferences.weather.workplacePlace;
    if (place != null) {
      for (final campus in BBCCampus.values) {
        if (campus.weatherPlace.id == place.id) return campus;
      }
    }
    return null;
  }

  void _moveWidgets(int oldIndex, int newIndex) {
    _store.updatePreferences((prefs) {
      if (oldIndex < 0 ||
          oldIndex >= prefs.dashboardWidgets.length ||
          newIndex < 0 ||
          newIndex >= prefs.dashboardWidgets.length) {
        return;
      }
      final moved = prefs.dashboardWidgets.removeAt(oldIndex);
      prefs.dashboardWidgets.insert(newIndex, moved);
    });
    unawaited(HapticFeedback.lightImpact());
  }

  void _saveStationName(String stationName, _RouteEndpoint endpoint) {
    _store.updatePreferences((prefs) {
      if (endpoint == _RouteEndpoint.home) {
        prefs.commute.homeStation = stationName;
      } else {
        prefs.commute.workplaceStation = stationName;
        if (prefs.commute.selectedCampus?.nearestSBBStation != stationName) {
          prefs.commute.selectedCampus = null;
        }
      }
    });
    unawaited(_store.refreshSBBConnections());
  }

  void _saveWeatherPlace(SavedWeatherPlace? place, _RouteEndpoint endpoint) {
    _store.updatePreferences((prefs) {
      if (endpoint == _RouteEndpoint.home) {
        prefs.weather.homePlace = place;
      } else {
        prefs.weather.workplacePlace = place;
      }
    });
  }

  void _selectCampus(BBCCampus campus) {
    _workStationController.text = campus.nearestSBBStation;
    _workCityController.text = campus.weatherPlace.name;
    _store.selectBBCCampus(campus);
  }

  Future<void> _pickCommuteTime({
    required bool isMorning,
    required String currentHHmm,
    required int fallbackHour,
    required int fallbackMinute,
  }) async {
    final parts = currentHHmm.split(':').map(int.tryParse).toList();
    final hour = (parts.isNotEmpty && parts[0] != null)
        ? parts[0]!.clamp(0, 23)
        : fallbackHour;
    final minute = (parts.length > 1 && parts[1] != null)
        ? parts[1]!.clamp(0, 59)
        : fallbackMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    _store.updatePreferences((prefs) {
      if (isMorning) {
        prefs.commute.morningArrivalTime = formatted;
      } else {
        prefs.commute.eveningDepartureTime = formatted;
      }
    });
    unawaited(_store.refreshSBBConnections());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = _l10n;
        final widgets = _store.preferences.dashboardWidgets;

        return ListView(
          padding: const EdgeInsets.all(BbcSpacing.md),
          children: [
            SectionHeader(
              title: l10n.overviewWidgetsSection,
              subtitle: l10n.dragToReorderHint,
              trailing: TextButton(
                onPressed: () {
                  _store.updatePreferences((prefs) {
                    prefs.dashboardWidgets = DashboardWidgetKind.defaultOrder
                        .map((k) => DashboardWidgetConfig(kind: k, isEnabled: true))
                        .toList();
                  });
                },
                child: Text(l10n.resetToDefaults),
              ),
            ),
            const SizedBox(height: BbcSpacing.xs),
            BbcCard(
              padding: EdgeInsets.zero,
              child: ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: widgets.length,
                onReorderItem: _moveWidgets,
                itemBuilder: (context, index) {
                  final widgetConfig = widgets[index];
                  return Column(
                    key: ValueKey(widgetConfig.id),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: BbcSpacing.md,
                          vertical: 2,
                        ),
                        leading: ReorderableDragStartListener(
                          index: index,
                          child: Icon(
                            Icons.drag_handle_rounded,
                            color: c.inkTertiary,
                          ),
                        ),
                        title: Text(
                          widgetConfig.kind
                              .displayLabel(_store.preferences.language),
                          style: BbcTypography.bodyMedium
                              .copyWith(color: c.inkPrimary),
                        ),
                        trailing: Switch(
                          value: widgetConfig.isEnabled,
                          onChanged: (enabled) {
                            _store.updatePreferences((prefs) {
                              final idx = prefs.dashboardWidgets
                                  .indexWhere((w) => w.id == widgetConfig.id);
                              if (idx >= 0) {
                                prefs.dashboardWidgets[idx].isEnabled = enabled;
                              }
                            });
                          },
                        ),
                      ),
                      if (index < widgets.length - 1) const HairlineDivider(),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: BbcSpacing.lg),
            _buildCampusSection(context, c, l10n),
            const SizedBox(height: BbcSpacing.lg),
            _buildCommuteSection(context, c, l10n),
            const SizedBox(height: BbcSpacing.lg),
            _buildWeatherSection(context, c, l10n),
            const SizedBox(height: BbcSpacing.xl),
          ],
        );
      },
    );
  }

  Widget _buildCampusSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    final selected = _selectedCampus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.bbcCampusHeader,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CampusChipStrip(
                label: l10n.bbcCampusesLabel,
                selectedCampus: selected,
                onSelect: _selectCampus,
              ),
              if (selected != null) ...[
                const SizedBox(height: BbcSpacing.xs),
                Text(
                  '${selected.displayName} · ${selected.nearestSBBStation}',
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCommuteSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    final commute = _store.preferences.commute;
    return Column(
      key: _commuteSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.trainTodayTitle,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<CommuteMode>(
                showSelectedIcon: false,
                segments: [
                  for (final mode in CommuteMode.values)
                    ButtonSegment<CommuteMode>(
                      value: mode,
                      label: Text(
                        mode.displayLabel(_store.preferences.language),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {commute.mode},
                onSelectionChanged: (selected) {
                  final newMode = selected.first;
                  _store.updatePreferences((prefs) {
                    prefs.commute.mode = newMode;
                  });
                  if (newMode == CommuteMode.sbbAPI) {
                    unawaited(_store.refreshSBBConnections());
                  }
                },
              ),
              const SizedBox(height: BbcSpacing.md),
              if (commute.mode == CommuteMode.sbbAPI) ...[
                _PlaceSearchBlock<SBBStation>(
                  label: l10n.homeStationLabel,
                  placeholder: l10n.searchStationPlaceholder,
                  savedName: commute.homeStation,
                  controller: _homeStationController,
                  useCustomLabel: l10n.useCustomPlaceLabel,
                  onSearch: _store.searchSBBStations,
                  onSelect: (station) {
                    _homeStationController.text = station.name;
                    _saveStationName(station.name, _RouteEndpoint.home);
                  },
                  onUseCustom: (name) {
                    _homeStationController.text = name;
                    _saveStationName(name, _RouteEndpoint.home);
                  },
                  itemTitle: (s) => s.name,
                ),
                const SizedBox(height: BbcSpacing.sm),
                _WorkplaceStatusRow(
                  label: l10n.workplaceWeatherLabel,
                  value: commute.workplaceStation.isNotEmpty
                      ? commute.workplaceStation
                      : l10n.notConnected,
                ),
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding:
                        const EdgeInsets.only(bottom: BbcSpacing.xs),
                    title: Text(
                      _store.preferences.language == AppLanguage.german
                          ? 'Abweichenden Arbeitsort setzen'
                          : 'Set custom workplace station',
                      style: BbcTypography.captionBold
                          .copyWith(color: c.inkSecondary),
                    ),
                    children: [
                      _PlaceSearchBlock<SBBStation>(
                        label: l10n.workplaceStationLabel,
                        placeholder: l10n.searchStationPlaceholder,
                        savedName: commute.workplaceStation,
                        controller: _workStationController,
                        useCustomLabel: l10n.useCustomPlaceLabel,
                        onSearch: _store.searchSBBStations,
                        onSelect: (station) {
                          _workStationController.text = station.name;
                          _saveStationName(
                            station.name,
                            _RouteEndpoint.workplace,
                          );
                        },
                        onUseCustom: (name) {
                          _workStationController.text = name;
                          _saveStationName(name, _RouteEndpoint.workplace);
                        },
                        itemTitle: (s) => s.name,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: BbcSpacing.xs),
                const HairlineDivider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.morningArrivalToggle,
                    style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                  ),
                  value: commute.useMorningArrivalTime,
                  onChanged: (val) {
                    _store.updatePreferences((prefs) {
                      prefs.commute.useMorningArrivalTime = val;
                      if (!val && prefs.commute.useEveningDepartureTime) {
                        prefs.commute.activePeriod = CommuteLegPeriod.evening;
                      } else if (val && !prefs.commute.useEveningDepartureTime) {
                        prefs.commute.activePeriod = CommuteLegPeriod.morning;
                      }
                    });
                    unawaited(_store.refreshSBBConnections());
                  },
                ),
                if (commute.useMorningArrivalTime)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.arriveByPrefix,
                      style: BbcTypography.body.copyWith(color: c.inkSecondary),
                    ),
                    trailing: Text(
                      commute.morningArrivalTime,
                      style: BbcTypography.tabular(
                        BbcTypography.cardTitle.copyWith(color: c.brandPrimary),
                      ),
                    ),
                    onTap: () => _pickCommuteTime(
                      isMorning: true,
                      currentHHmm: commute.morningArrivalTime,
                      fallbackHour: 7,
                      fallbackMinute: 39,
                    ),
                  ),
                const HairlineDivider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.eveningDepartureToggle,
                    style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                  ),
                  value: commute.useEveningDepartureTime,
                  onChanged: (val) {
                    _store.updatePreferences((prefs) {
                      prefs.commute.useEveningDepartureTime = val;
                      if (!val && prefs.commute.useMorningArrivalTime) {
                        prefs.commute.activePeriod = CommuteLegPeriod.morning;
                      } else if (val && !prefs.commute.useMorningArrivalTime) {
                        prefs.commute.activePeriod = CommuteLegPeriod.evening;
                      }
                    });
                    unawaited(_store.refreshSBBConnections());
                  },
                ),
                if (commute.useEveningDepartureTime)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.departFromPrefix,
                      style: BbcTypography.body.copyWith(color: c.inkSecondary),
                    ),
                    trailing: Text(
                      commute.eveningDepartureTime,
                      style: BbcTypography.tabular(
                        BbcTypography.cardTitle.copyWith(color: c.brandPrimary),
                      ),
                    ),
                    onTap: () => _pickCommuteTime(
                      isMorning: false,
                      currentHHmm: commute.eveningDepartureTime,
                      fallbackHour: 17,
                      fallbackMinute: 5,
                    ),
                  ),
                if (commute.hasConfiguredRoute &&
                    commute.hasBothPeriodsEnabled) ...[
                  const HairlineDivider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.swap_horiz_rounded, color: c.brandPrimary),
                    title: Text(
                      l10n.reverseDirectionLabel,
                      style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                    ),
                    subtitle: Text(
                      '${commute.activeFromStation} -> ${commute.activeToStation}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                    ),
                    onTap: _store.swapCommuteDirection,
                  ),
                ],
                if (commute.hasConfiguredRoute &&
                    commute.preferredTrainSignature != null) ...[
                  const HairlineDivider(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${l10n.preferredTrainLabel}: ${commute.preferredTrainSignature!.replaceAll('|', ' · ')}',
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          _store.updatePreferences((prefs) {
                            prefs.commute.preferredTrainSignature = null;
                          });
                        },
                        child: Text(
                          l10n.clearPreferredTrain,
                          style: BbcTypography.captionBold
                              .copyWith(color: c.critical),
                        ),
                      ),
                    ],
                  ),
                ],
              ] else ...[
                for (var i = 0; i < commute.manualTrains.length; i++) ...[
                  _buildManualTrainRow(c, l10n, commute.manualTrains[i]),
                  const HairlineDivider(),
                ],
                const SizedBox(height: BbcSpacing.xs),
                TextField(
                  controller: _manualLineController,
                  decoration: InputDecoration(labelText: l10n.trainLinePlaceholder),
                ),
                const SizedBox(height: BbcSpacing.xs),
                TextField(
                  controller: _manualFromController,
                  decoration: InputDecoration(labelText: l10n.homeStationLabel),
                ),
                const SizedBox(height: BbcSpacing.xs),
                TextField(
                  controller: _manualToController,
                  decoration:
                      InputDecoration(labelText: l10n.workplaceStationLabel),
                ),
                const SizedBox(height: BbcSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualDepController,
                        decoration: InputDecoration(
                          labelText: l10n.trainDeparturePlaceholder,
                        ),
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Expanded(
                      child: TextField(
                        controller: _manualArrController,
                        decoration: InputDecoration(
                          labelText: l10n.trainArrivalPlaceholder,
                        ),
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Expanded(
                      child: TextField(
                        controller: _manualPlatformController,
                        decoration: InputDecoration(
                          labelText: l10n.trainPlatformPlaceholder,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: BbcSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonal(
                    onPressed: _addManualTrain,
                    child: Text(l10n.addLabel),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildManualTrainRow(
    BbcColors c,
    L10n l10n,
    ManualTrainEntry train,
  ) {
    final platformText = train.platform.isEmpty
        ? ''
        : ' · ${l10n.platformAbbrev} ${train.platform}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BbcSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${train.line} · ${train.fromStation} -> ${train.toStation}',
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                Text(
                  '${train.departureTime} - ${train.arrivalTime}$platformText',
                  style: BbcTypography.tabular(
                    BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline_rounded, color: c.critical, size: 20),
            onPressed: () {
              _store.updatePreferences((prefs) {
                prefs.commute.manualTrains.removeWhere((t) => t.id == train.id);
              });
            },
          ),
        ],
      ),
    );
  }

  void _addManualTrain() {
    final entry = ManualTrainEntry(
      line: _manualLineController.text.trim(),
      fromStation: _manualFromController.text.trim(),
      toStation: _manualToController.text.trim(),
      departureTime: _manualDepController.text.trim(),
      arrivalTime: _manualArrController.text.trim(),
      platform: _manualPlatformController.text.trim(),
    );
    if (entry.fromStation.isEmpty && entry.departureTime.isEmpty) return;
    _store.updatePreferences((prefs) {
      prefs.commute.manualTrains.add(entry);
    });
    _manualLineController.clear();
    _manualFromController.clear();
    _manualToController.clear();
    _manualDepController.clear();
    _manualArrController.clear();
    _manualPlatformController.clear();
  }

  Widget _buildWeatherSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    final weather = _store.preferences.weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.weatherTitle),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PlaceSearchBlock<SavedWeatherPlace>(
                label: l10n.homeWeatherLabel,
                placeholder: l10n.searchCityPlaceholder,
                savedName: weather.homePlace?.name ?? '',
                controller: _homeCityController,
                clearTitle: weather.homePlace != null ? l10n.clearLabel : null,
                onClear: weather.homePlace == null
                    ? null
                    : () {
                        _homeCityController.clear();
                        _saveWeatherPlace(null, _RouteEndpoint.home);
                        unawaited(_store.refreshWeather());
                      },
                useCustomLabel: l10n.useCustomPlaceLabel,
                onSearch: _store.searchWeatherLocations,
                onSelect: (place) {
                  _homeCityController.text = place.name;
                  _saveWeatherPlace(place, _RouteEndpoint.home);
                  unawaited(_store.refreshWeather());
                },
                onUseCustom: (name) =>
                    _useCustomWeatherPlace(name, _RouteEndpoint.home),
                itemTitle: (p) => p.name,
                itemSubtitle: (p) => p.subtitle,
              ),
              const SizedBox(height: BbcSpacing.sm),
              _WorkplaceStatusRow(
                label: l10n.workplaceWeatherLabel,
                value: weather.workplacePlace?.name ?? l10n.notConnected,
              ),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: BbcSpacing.xs),
                  title: Text(
                    _store.preferences.language == AppLanguage.german
                        ? 'Abweichenden Arbeitsort setzen'
                        : 'Set custom workplace location',
                    style: BbcTypography.captionBold
                        .copyWith(color: c.inkSecondary),
                  ),
                  children: [
                    _PlaceSearchBlock<SavedWeatherPlace>(
                      label: l10n.workplaceWeatherLabel,
                      placeholder: l10n.searchCityPlaceholder,
                      savedName: weather.workplacePlace?.name ?? '',
                      controller: _workCityController,
                      clearTitle:
                          weather.workplacePlace != null ? l10n.clearLabel : null,
                      onClear: weather.workplacePlace == null
                          ? null
                          : () {
                              _workCityController.clear();
                              _saveWeatherPlace(null, _RouteEndpoint.workplace);
                              unawaited(_store.refreshWeather());
                            },
                      useCustomLabel: l10n.useCustomPlaceLabel,
                      onSearch: _store.searchWeatherLocations,
                      onSelect: (place) {
                        _workCityController.text = place.name;
                        _saveWeatherPlace(place, _RouteEndpoint.workplace);
                        unawaited(_store.refreshWeather());
                      },
                      onUseCustom: (name) =>
                          _useCustomWeatherPlace(name, _RouteEndpoint.workplace),
                      itemTitle: (p) => p.name,
                      itemSubtitle: (p) => p.subtitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _useCustomWeatherPlace(String customName, _RouteEndpoint endpoint) {
    if (endpoint == _RouteEndpoint.home) {
      _homeCityController.text = customName;
    } else {
      _workCityController.text = customName;
    }
    final fallback = SavedWeatherPlace(
      id: 'custom-${customName.toLowerCase()}',
      name: customName,
      region: null,
      countryCode: 'CH',
      latitude: 47.3769,
      longitude: 8.5417,
    );
    _saveWeatherPlace(fallback, endpoint);
    unawaited(_store.refreshWeather());
  }
}

class _CampusChipStrip extends StatelessWidget {
  const _CampusChipStrip({
    required this.label,
    required this.selectedCampus,
    required this.onSelect,
  });

  final String label;
  final BBCCampus? selectedCampus;
  final ValueChanged<BBCCampus> onSelect;

  static const List<BBCCampus> _campuses = [
    BBCCampus.zurich,
    BBCCampus.stGallen,
    BBCCampus.bern,
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _campuses.length; i++) ...[
                ChoiceChip(
                  label: Text(_campuses[i].workplaceLabel),
                  selected: selectedCampus == _campuses[i],
                  showCheckmark: false,
                  selectedColor: c.brandPrimary,
                  labelStyle: BbcTypography.captionBold.copyWith(
                    color: selectedCampus == _campuses[i]
                        ? Colors.white
                        : c.inkPrimary,
                  ),
                  onSelected: (_) => onSelect(_campuses[i]),
                ),
                if (i < _campuses.length - 1)
                  const SizedBox(width: BbcSpacing.xs),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _WorkplaceStatusRow extends StatelessWidget {
  const _WorkplaceStatusRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Row(
      children: [
        Text(
          '$label:',
          style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(width: BbcSpacing.xs),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: BbcTypography.captionBold.copyWith(color: c.inkPrimary),
          ),
        ),
      ],
    );
  }
}

class _PlaceSearchBlock<T> extends StatefulWidget {
  const _PlaceSearchBlock({
    required this.label,
    required this.placeholder,
    required this.savedName,
    required this.controller,
    required this.useCustomLabel,
    required this.onSearch,
    required this.onSelect,
    required this.onUseCustom,
    required this.itemTitle,
    this.itemSubtitle,
    this.clearTitle,
    this.onClear,
  });

  final String label;
  final String placeholder;
  final String savedName;
  final TextEditingController controller;
  final String Function(String) useCustomLabel;
  final Future<List<T>> Function(String) onSearch;
  final void Function(T) onSelect;
  final void Function(String) onUseCustom;
  final String Function(T) itemTitle;
  final String Function(T)? itemSubtitle;
  final String? clearTitle;
  final VoidCallback? onClear;

  @override
  State<_PlaceSearchBlock<T>> createState() => _PlaceSearchBlockState<T>();
}

class _PlaceSearchBlockState<T> extends State<_PlaceSearchBlock<T>> {
  Timer? _debounce;
  List<T> _results = const [];
  bool _isSearching = false;
  bool _isExpanded = false;
  int _searchEpoch = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  String get _trimmedQuery => widget.controller.text.trim();
  String get _savedTrimmed => widget.savedName.trim();

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    final current = value.trim();
    if (current.length < 2 || current == _savedTrimmed) {
      setState(() {
        _results = const [];
        _isSearching = false;
        if (current.isEmpty || current == _savedTrimmed) {
          _isExpanded = false;
        }
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_runSearch(current));
    });
  }

  Future<void> _runSearch(String query) async {
    final epoch = ++_searchEpoch;
    setState(() {
      _isExpanded = true;
      _isSearching = true;
    });
    final found = await widget.onSearch(query);
    if (!mounted || epoch != _searchEpoch) return;
    if (_trimmedQuery != query || query == _savedTrimmed) {
      setState(() => _isSearching = false);
      return;
    }
    setState(() {
      _results = found.take(8).toList();
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final showsCustomFallback =
        _trimmedQuery.isNotEmpty && _trimmedQuery != _savedTrimmed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
            ),
            if (widget.clearTitle != null && widget.onClear != null)
              TextButton(
                onPressed: () {
                  setState(() {
                    _results = const [];
                    _isExpanded = false;
                  });
                  widget.onClear!();
                },
                style: TextButton.styleFrom(
                  foregroundColor: c.critical,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  widget.clearTitle!,
                  style: BbcTypography.caption.copyWith(color: c.critical),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                onChanged: _onChanged,
                onSubmitted: (_) {
                  if (_trimmedQuery.isNotEmpty) {
                    unawaited(_runSearch(_trimmedQuery));
                  }
                },
                decoration: InputDecoration(
                  hintText: widget.placeholder,
                  suffixIcon: widget.controller.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            size: 18,
                            color: c.inkTertiary,
                          ),
                          onPressed: () {
                            widget.controller.clear();
                            setState(() {
                              _results = const [];
                              _isExpanded = false;
                            });
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: BbcSpacing.xs),
            IconButton(
              icon: Icon(Icons.search_rounded, color: c.brandPrimary),
              onPressed: () {
                if (_trimmedQuery.isNotEmpty) {
                  unawaited(_runSearch(_trimmedQuery));
                }
              },
            ),
          ],
        ),
        if (showsCustomFallback) ...[
          const SizedBox(height: 6),
          InkWell(
            onTap: () {
              final chosen = _trimmedQuery;
              setState(() {
                _isExpanded = false;
                _results = const [];
                _isSearching = false;
              });
              widget.onUseCustom(chosen);
            },
            borderRadius: BorderRadius.circular(BbcRadius.small),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: c.brandPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(BbcRadius.small),
              ),
              child: Row(
                children: [
                  Icon(Icons.add_circle_outline_rounded,
                      size: 16, color: c.brandPrimary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.useCustomLabel(_trimmedQuery),
                      style: BbcTypography.captionBold
                          .copyWith(color: c.brandPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_isSearching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (_isExpanded && _results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.canvas,
                borderRadius: BorderRadius.circular(BbcRadius.small),
                border: Border.all(color: c.hairline, width: BbcBorder.hairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _results.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final item = _results[i];
                        final title = widget.itemTitle(item);
                        final subtitle = widget.itemSubtitle?.call(item);
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _isExpanded = false;
                              _results = const [];
                              _isSearching = false;
                            });
                            widget.onSelect(item);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: BbcSpacing.sm,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: BbcTypography.captionBold
                                            .copyWith(color: c.inkPrimary),
                                      ),
                                      if (subtitle != null &&
                                          subtitle.isNotEmpty)
                                        Text(
                                          subtitle,
                                          style: BbcTypography.caption
                                              .copyWith(color: c.inkSecondary),
                                        ),
                                    ],
                                  ),
                                ),
                                if (title == _savedTrimmed)
                                  Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: c.positive,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < _results.length - 1) const HairlineDivider(),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
