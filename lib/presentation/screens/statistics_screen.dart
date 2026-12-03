import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/services/monthly_target_calculator.dart';
import '../../core/services/monthly_target_scope.dart';
import '../../core/utils/calendar_day.dart';
import '../../core/utils/company_directory.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/time_formatter.dart';
import '../../data/models/project_model.dart';
import '../../data/models/running_timer_model.dart';
import '../../data/repositories/monthly_hours_target_repository.dart';
import '../../data/repositories/project_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/repositories/time_entry_repository.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';
import '../blocs/statistics/company_statistics.dart';
import '../blocs/statistics/statistics_bloc.dart';
import '../blocs/statistics/statistics_event.dart';
import '../blocs/statistics/statistics_state.dart';
import '../blocs/timer/timer_bloc.dart';
import '../blocs/timer/timer_state.dart';
import '../widgets/company_marks.dart';
import '../widgets/desktop/pane_header.dart';
import '../widgets/monthly_target_mark.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  String _selectedRange = 'week';
  int _periodOffset = 0; // 0 = current period, -1 = previous, etc.
  String _distributionMode = 'projects'; // 'projects', 'tasks', 'all_tasks'

  @override
  void initState() {
    super.initState();
    _dispatchRange();
  }

  void _dispatchRange() {
    final dates = _getDateRange(_selectedRange, _periodOffset);
    _loadRange(dates.$1, dates.$2, _selectedRange);
  }

  void _loadRange(DateTime startDate, DateTime endDate, String range) {
    _refreshCompanyFilter(context, readCompanies(context));
    context.read<StatisticsBloc>().add(LoadStatistics(startDate: startDate, endDate: endDate, range: range));
  }

  void _refreshCompanyFilter(BuildContext context, CompanyDirectory companies) {
    final state = context.read<StatisticsBloc>().state;
    if (state is StatisticsLoaded && state.filteredCompanyIds.isNotEmpty) {
      _applyCompanyFilter(context, companies, state.filteredCompanyIds);
    }
  }

  void _applyCompanyFilter(BuildContext context, CompanyDirectory companies, Set<String?> selectedIds) {
    final bloc = context.read<StatisticsBloc>();
    final state = bloc.state;
    final projectIds = <String>{
      if (selectedIds.isNotEmpty)
        for (final project in context.read<ProjectRepository>().getAll()) project.id,
      if (selectedIds.contains(null)) ...[
        for (final entry in context.read<TimeEntryRepository>().getAll()) entry.projectId,
        if (context.read<TimerBloc>().state case TimerRunning(:final runningTimers))
          for (final timer in runningTimers) timer.projectId,
      ],
    };
    final matchingProjectIds = projectIds.where((id) => selectedIds.contains(companies.mainClientOf(id)?.id)).toSet();
    if (state is StatisticsLoaded && setEquals(selectedIds, state.filteredCompanyIds) && setEquals(selectedIds.isEmpty ? null : matchingProjectIds, state.companyProjectIds)) {
      return;
    }
    bloc.add(FilterStatisticsCompanies(companyIds: selectedIds, matchingProjectIds: matchingProjectIds));
  }

  /// Calculate start/end date for a given range and offset
  (DateTime, DateTime) _getDateRange(String range, int offset) {
    final now = DateTime.now();
    switch (range) {
      case 'today':
        final day = addCalendarDays(now, offset);
        return (day, addCalendarDays(day, 1));
      case 'week':
        final weekStart = DateTime(now.year, now.month, now.day - (now.weekday - 1) + offset * 7);
        return (weekStart, addCalendarDays(weekStart, 7));
      case 'month':
        final targetMonth = DateTime(now.year, now.month + offset, 1);
        final endOfMonth = DateTime(targetMonth.year, targetMonth.month + 1, 0, 23, 59, 59);
        return (targetMonth, endOfMonth);
      case 'year':
        final targetYear = DateTime(now.year + offset, 1, 1);
        final endOfYear = DateTime(targetYear.year, 12, 31, 23, 59, 59);
        return (targetYear, endOfYear);
      default:
        return (DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day + 1));
    }
  }

  /// Format date range label based on selected range
  String _formatRangeLabel(String range, int offset, String locale) {
    final dates = _getDateRange(range, offset);
    final start = dates.$1;
    final end = dates.$2;
    switch (range) {
      case 'today':
        return DateFormat('EEEE, d. MMMM yyyy', locale).format(start);
      case 'week':
        final weekEnd = addCalendarDays(end, -1);
        return '${DateFormat('d.M.', locale).format(start)} — ${DateFormat('d.M.yyyy', locale).format(weekEnd)}';
      case 'month':
        return DateFormat('MMMM yyyy', locale).format(start);
      case 'year':
        return '${start.year}';
      default:
        return '${DateFormat('d.M.yyyy', locale).format(start)} — ${DateFormat('d.M.yyyy', locale).format(end)}';
    }
  }

  /// Get label for the "back to current period" button based on selected range
  String _getCurrentPeriodLabel() {
    switch (_selectedRange) {
      case 'today':
        return tr('time_tracking.today');
      case 'week':
        return tr('time_tracking.this_week');
      case 'month':
        return tr('time_tracking.this_month');
      case 'year':
        return tr('statistics.this_year');
      default:
        return tr('time_tracking.today');
    }
  }

  /// Get running timers whose startTime falls within the given date range.
  List<RunningTimerModel> _getRunningTimersInRange(TimerState timerState, DateTime startDate, DateTime endDate) {
    if (timerState is TimerRunning) {
      return timerState.runningTimers.where((t) => !t.startTime.isBefore(startDate) && t.startTime.isBefore(endDate)).toList();
    }
    return [];
  }

  /// Calculate running timer seconds per project within the date range.
  Map<String, int> _runningSecondsPerProject(TimerState timerState, DateTime startDate, DateTime endDate) {
    final map = <String, int>{};
    for (final t in _getRunningTimersInRange(timerState, startDate, endDate)) {
      map[t.projectId] = (map[t.projectId] ?? 0) + t.elapsedSeconds;
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ClientBloc, ClientState>(
      listener: (context, state) {
        if (state is ClientLoaded) _refreshCompanyFilter(context, state.directory);
      },
      child: _buildStatistics(context),
    );
  }

  Widget _buildStatistics(BuildContext context) {
    return BlocBuilder<TimerBloc, TimerState>(
      builder: (context, timerState) {
        return BlocBuilder<StatisticsBloc, StatisticsState>(
          builder: (context, state) {
            final isMobile = MediaQuery.of(context).size.width < 600;
            if (!isMobile) {
              return Scaffold(
                backgroundColor: Theme.of(context).colorScheme.surface,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PaneHeader(title: tr('statistics.title'), actions: [_buildRangeSelector(), _buildCustomRangeButton(context)]),
                    Expanded(
                      child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), child: _buildDesktopStatistics(context, state, timerState)),
                    ),
                  ],
                ),
              );
            }
            return Scaffold(
              backgroundColor: Theme.of(context).colorScheme.surface,
              body: Padding(padding: const EdgeInsets.all(16), child: _buildMobileStatistics(context, state, timerState)),
            );
          },
        );
      },
    );
  }

  Widget _buildDesktopStatistics(BuildContext context, StatisticsState state, TimerState timerState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context, state, pane: true),
        const SizedBox(height: 8),
        _buildProjectFilter(context, state),
        if (state is StatisticsLoaded) _buildCompanyFilter(context, state),
        const SizedBox(height: 16),
        if (state is StatisticsLoaded) ...[
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => ListView(
                children: [
                  _buildSummaryCards(context, state, timerState),
                  if (_selectedRange == 'month') ...[const SizedBox(height: 12), _buildMonthlyTargetsProgress(context, state, timerState)],
                  const SizedBox(height: 16),
                  _buildCompanyChart(context, state),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: (constraints.maxHeight - 120).clamp(430.0, double.infinity),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _buildDailyChart(context, state, timerState)),
                        const SizedBox(width: 16),
                        Expanded(child: _buildProjectDistribution(context, state)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else if (state is StatisticsLoading) ...[
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ] else ...[
          Expanded(child: Center(child: Text(tr('statistics.no_data')))),
        ],
      ],
    );
  }

  Widget _buildMobileStatistics(BuildContext context, StatisticsState state, TimerState timerState) {
    final title = Text(tr('statistics.title'), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold));

    if (state is StatisticsLoaded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderControls(context, state),
                  const SizedBox(height: 8),
                  _buildProjectFilter(context, state),
                  _buildCompanyFilter(context, state),
                  const SizedBox(height: 16),
                  _buildSummaryCards(context, state, timerState),
                  if (_selectedRange == 'month') ...[const SizedBox(height: 12), _buildMonthlyTargetsProgress(context, state, timerState)],
                  const SizedBox(height: 16),
                  _buildCompanyChart(context, state),
                  const SizedBox(height: 16),
                  SizedBox(height: 300, child: _buildDailyChart(context, state, timerState)),
                  const SizedBox(height: 16),
                  SizedBox(height: 350, child: _buildProjectDistribution(context, state)),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      );
    } else if (state is StatisticsLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 8),
          _buildHeaderControls(context, state),
          const SizedBox(height: 8),
          _buildProjectFilter(context, state),
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 8),
          _buildHeaderControls(context, state),
          const SizedBox(height: 8),
          _buildProjectFilter(context, state),
          Expanded(child: Center(child: Text(tr('statistics.no_data')))),
        ],
      );
    }
  }

  Widget _buildRangeSelector() {
    return SegmentedButton<String>(
      showSelectedIcon: PlatformUtils.isMobile,
      segments: [
        ButtonSegment(value: 'today', label: Text(tr('statistics.select_day'))),
        ButtonSegment(value: 'week', label: Text(tr('statistics.select_week'))),
        ButtonSegment(value: 'month', label: Text(tr('statistics.select_month'))),
        ButtonSegment(value: 'year', label: Text(tr('statistics.select_year'))),
      ],
      selected: _selectedRange != 'custom' ? {_selectedRange} : {},
      emptySelectionAllowed: true,
      onSelectionChanged: (selected) {
        if (selected.isNotEmpty) {
          setState(() {
            _selectedRange = selected.first;
            _periodOffset = 0;
          });
          _dispatchRange();
        }
      },
    );
  }

  Widget _buildCustomRangeButton(BuildContext context) {
    return FilledButton.tonal(
      onPressed: () => _showCustomRangePicker(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.date_range, size: 18), const SizedBox(width: 4), Text(tr('statistics.custom_range'))]),
    );
  }

  Widget _buildHeader(BuildContext context, StatisticsState state, {bool pane = false}) {
    final locale = context.locale.languageCode;

    final titleWidget = Text(tr('statistics.title'), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold));
    final segmentedButton = _buildRangeSelector();
    final customRangeButton = _buildCustomRangeButton(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!pane)
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 600) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: segmentedButton),
                    const SizedBox(height: 8),
                    customRangeButton,
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  titleWidget,
                  Row(mainAxisSize: MainAxisSize.min, children: [segmentedButton, const SizedBox(width: 8), customRangeButton]),
                ],
              );
            },
          ),
        if (_selectedRange != 'custom')
          Padding(
            padding: EdgeInsets.only(top: pane ? 0 : 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() => _periodOffset--);
                    _dispatchRange();
                  },
                  tooltip: tr('pdf_reports.previous_month'),
                ),
                const SizedBox(width: 8),
                Text(_formatRangeLabel(_selectedRange, _periodOffset, locale), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () {
                    setState(() => _periodOffset++);
                    _dispatchRange();
                  },
                  tooltip: tr('pdf_reports.next_month'),
                ),
                if (_periodOffset != 0) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      setState(() => _periodOffset = 0);
                      _dispatchRange();
                    },
                    icon: const Icon(Icons.today, size: 18),
                    label: Text(_getCurrentPeriodLabel()),
                  ),
                ],
              ],
            ),
          ),
        if (_selectedRange == 'custom' && state is StatisticsLoaded)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${DateFormat('d.M.yyyy', locale).format(state.startDate)} — ${DateFormat('d.M.yyyy', locale).format(state.endDate)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
              ),
            ),
          ),
      ],
    );
  }

  /// Header controls without title — used on mobile where title is shown separately
  Widget _buildHeaderControls(BuildContext context, StatisticsState state) {
    final locale = context.locale.languageCode;

    final segmentedButton = SegmentedButton<String>(
      showSelectedIcon: PlatformUtils.isMobile,
      segments: [
        ButtonSegment(value: 'today', label: Text(tr('statistics.select_day'))),
        ButtonSegment(value: 'week', label: Text(tr('statistics.select_week'))),
        ButtonSegment(value: 'month', label: Text(tr('statistics.select_month'))),
        ButtonSegment(value: 'year', label: Text(tr('statistics.select_year'))),
      ],
      selected: _selectedRange != 'custom' ? {_selectedRange} : {},
      emptySelectionAllowed: true,
      onSelectionChanged: (selected) {
        if (selected.isNotEmpty) {
          setState(() {
            _selectedRange = selected.first;
            _periodOffset = 0;
          });
          _dispatchRange();
        }
      },
    );
    final customRangeButton = FilledButton.tonal(
      onPressed: () => _showCustomRangePicker(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.date_range, size: 18), const SizedBox(width: 4), Text(tr('statistics.custom_range'))]),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: double.infinity, child: segmentedButton),
        const SizedBox(height: 8),
        customRangeButton,
        if (_selectedRange != 'custom')
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() => _periodOffset--);
                    _dispatchRange();
                  },
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _formatRangeLabel(_selectedRange, _periodOffset, locale),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () {
                    setState(() => _periodOffset++);
                    _dispatchRange();
                  },
                ),
                if (_periodOffset != 0) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      setState(() => _periodOffset = 0);
                      _dispatchRange();
                    },
                    icon: const Icon(Icons.today, size: 18),
                    label: Text(_getCurrentPeriodLabel()),
                  ),
                ],
              ],
            ),
          ),
        if (_selectedRange == 'custom' && state is StatisticsLoaded)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${DateFormat('d.M.yyyy', locale).format(state.startDate)} — ${DateFormat('d.M.yyyy', locale).format(state.endDate)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProjectFilter(BuildContext context, StatisticsState state) {
    final companies = watchCompanies(context);
    final projects = context.read<ProjectRepository>().getAll().where((p) => !p.isArchived).toList();
    final filteredIds = state is StatisticsLoaded ? state.filteredProjectIds : <String>[];
    final allSelected = filteredIds.isEmpty;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Icon(Icons.filter_list, size: 18, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
          const SizedBox(width: 8),
          if (!allSelected)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ActionChip(
                label: Text(tr('common.clear')),
                onPressed: () => context.read<StatisticsBloc>().add(const FilterStatisticsProjects([])),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ...projects.map((project) {
            final isSelected = allSelected || filteredIds.contains(project.id);
            return Padding(
              padding: const EdgeInsets.only(right: 4),
              child: FilterChip(
                label: Text(project.name),
                selected: isSelected,
                selectedColor: companies.colorOfProject(project.id).withValues(alpha: 0.3),
                avatar: ProjectDot(project: project, size: 12),
                visualDensity: VisualDensity.compact,
                onSelected: (selected) {
                  if (allSelected) {
                    // Switching from "all" to explicit: select all except the one being toggled off
                    final allIds = projects.map((p) => p.id).toList();
                    if (!selected) {
                      allIds.remove(project.id);
                    }
                    context.read<StatisticsBloc>().add(FilterStatisticsProjects(allIds));
                  } else {
                    final newIds = List<String>.from(filteredIds);
                    if (selected) {
                      newIds.add(project.id);
                    } else {
                      newIds.remove(project.id);
                    }
                    // If all are selected again, switch back to empty (= all)
                    if (newIds.length == projects.length) {
                      context.read<StatisticsBloc>().add(const FilterStatisticsProjects([]));
                    } else {
                      context.read<StatisticsBloc>().add(FilterStatisticsProjects(newIds));
                    }
                  }
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCompanyFilter(BuildContext context, StatisticsLoaded state) {
    final companies = watchCompanies(context);
    final companyIds = {
      ...state.filteredCompanyIds,
      for (final project in context.read<ProjectRepository>().getAll()) companies.mainClientOf(project.id)?.id,
      for (final project in state.projectStatistics) companies.mainClientOf(project.projectId)?.id,
    };
    String companyName(String? id) => (id == null ? null : companies.clientById(id)?.name) ?? tr('common.no_company');
    final sortedIds = companyIds.where((id) => id == null || companies.clientById(id) != null).toList()..sort((a, b) => companyName(a).compareTo(companyName(b)));
    if (companyIds.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Text(tr('statistics.company_filter')),
          const SizedBox(width: 8),
          if (state.filteredCompanyIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ActionChip(label: Text(tr('common.clear')), onPressed: () => _applyCompanyFilter(context, companies, const {})),
            ),
          for (final id in sortedIds)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: FilterChip(
                label: Text(companyName(id)),
                avatar: CircleAvatar(backgroundColor: companies.colorOfClient(id), radius: 6),
                selectedColor: companies.colorOfClient(id).withValues(alpha: 0.3),
                selected: state.filteredCompanyIds.contains(id),
                onSelected: (selected) {
                  final selectedIds = {...state.filteredCompanyIds};
                  if (selected) {
                    selectedIds.add(id);
                  } else {
                    selectedIds.remove(id);
                  }
                  _applyCompanyFilter(context, companies, selectedIds);
                },
              ),
            ),
        ],
      ),
    );
  }

  void _showCustomRangePicker(BuildContext parentContext) {
    final locale = parentContext.locale.languageCode;
    final now = DateTime.now();

    showDialog(
      context: parentContext,
      builder: (_) {
        String mode = 'month';
        DateTime selectedDate = now;
        int selectedYear = now.year;
        int selectedMonth = now.month;

        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Widget buildModeControls() {
              switch (mode) {
                case 'day':
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: Text(DateFormat('d MMMM yyyy', locale).format(selectedDate)),
                    subtitle: Text(tr('statistics.select_day')),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) setDialogState(() => selectedDate = picked);
                    },
                  );
                case 'week':
                  final weekStart = DateTime(selectedDate.year, selectedDate.month, selectedDate.day - (selectedDate.weekday - 1));
                  final weekEnd = addCalendarDays(weekStart, 6);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.view_week),
                    title: Text('${DateFormat('d.M.', locale).format(weekStart)} — ${DateFormat('d.M.yyyy', locale).format(weekEnd)}'),
                    subtitle: Text(tr('statistics.select_week')),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 7)),
                      );
                      if (picked != null) setDialogState(() => selectedDate = picked);
                    },
                  );
                case 'month':
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            decoration: InputDecoration(labelText: tr('statistics.select_year')),
                            initialValue: selectedYear,
                            items: List.generate(now.year - 2019, (i) => 2020 + i).map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                            onChanged: (v) {
                              if (v != null) setDialogState(() => selectedYear = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            decoration: InputDecoration(labelText: tr('statistics.select_month')),
                            initialValue: selectedMonth,
                            items: List.generate(
                              12,
                              (i) => i + 1,
                            ).map((m) => DropdownMenuItem(value: m, child: Text(DateFormat('MMMM', locale).format(DateTime(2024, m))))).toList(),
                            onChanged: (v) {
                              if (v != null) setDialogState(() => selectedMonth = v);
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                case 'year':
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: DropdownButtonFormField<int>(
                      decoration: InputDecoration(labelText: tr('statistics.select_year')),
                      initialValue: selectedYear,
                      isExpanded: true,
                      items: List.generate(now.year - 2019, (i) => 2020 + i).map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedYear = v);
                      },
                    ),
                  );
                default:
                  return const SizedBox();
              }
            }

            return AlertDialog(
              title: Text(tr('statistics.select_period')),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<String>(
                      showSelectedIcon: PlatformUtils.isMobile,
                      segments: [
                        ButtonSegment(value: 'day', label: Text(tr('statistics.select_day'))),
                        ButtonSegment(value: 'week', label: Text(tr('statistics.select_week'))),
                        ButtonSegment(value: 'month', label: Text(tr('statistics.select_month'))),
                        ButtonSegment(value: 'year', label: Text(tr('statistics.select_year'))),
                      ],
                      selected: {mode},
                      onSelectionChanged: (s) => setDialogState(() => mode = s.first),
                    ),
                    const SizedBox(height: 16),
                    buildModeControls(),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('common.cancel'))),
                FilledButton(
                  onPressed: () {
                    DateTime startDate, endDate;
                    switch (mode) {
                      case 'day':
                        startDate = DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
                        endDate = addCalendarDays(startDate, 1);
                        break;
                      case 'week':
                        startDate = DateTime(selectedDate.year, selectedDate.month, selectedDate.day - (selectedDate.weekday - 1));
                        endDate = addCalendarDays(startDate, 7);
                        break;
                      case 'month':
                        startDate = DateTime(selectedYear, selectedMonth, 1);
                        endDate = DateTime(selectedYear, selectedMonth + 1, 0, 23, 59, 59);
                        break;
                      case 'year':
                        startDate = DateTime(selectedYear, 1, 1);
                        endDate = DateTime(selectedYear, 12, 31, 23, 59, 59);
                        break;
                      default:
                        return;
                    }
                    Navigator.pop(dialogContext);
                    setState(() => _selectedRange = 'custom');
                    _loadRange(startDate, endDate, 'custom');
                  },
                  child: Text(tr('statistics.apply')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSummaryCards(BuildContext context, StatisticsLoaded state, TimerState timerState) {
    // Include running timer seconds for timers within the viewed date range
    final runningPerProject = _runningSecondsPerProject(timerState, state.startDate, state.endDate)..removeWhere((projectId, _) => !state.includesProject(projectId));
    final runningSeconds = runningPerProject.values.fold(0, (total, seconds) => total + seconds);

    // Calculate running billable seconds and revenue
    final projectRepo = context.read<ProjectRepository>();
    int runningBillableSeconds = 0;
    double runningRevenue = 0;
    for (final entry in runningPerProject.entries) {
      final projects = projectRepo.getAll().where((p) => p.id == entry.key).toList();
      if (projects.isNotEmpty && projects.first.isBillable) {
        runningBillableSeconds += entry.value;
        runningRevenue += (entry.value / 3600) * projects.first.hourlyRate;
      }
    }

    final totalSeconds = state.totalSeconds + runningSeconds;
    final billableSeconds = state.billableSeconds + runningBillableSeconds;
    final totalRevenue = state.totalRevenue + runningRevenue;

    final isMonth = _selectedRange == 'month';

    final cards = <Widget>[
      _StatCard(
        title: tr('statistics.worked_hours'),
        value: TimeFormatter.formatHumanReadable(totalSeconds),
        icon: Icons.access_time,
        color: Theme.of(context).colorScheme.primary,
      ),
      _StatCard(title: tr('statistics.billable_hours'), value: TimeFormatter.formatHumanReadable(billableSeconds), icon: Icons.attach_money, color: Colors.green),
      _StatCard(title: tr('statistics.total_revenue'), value: '${totalRevenue.toStringAsFixed(0)} CZK', icon: Icons.monetization_on, color: Colors.orange),
    ];

    // Show average daily card only for month view, calculated per working days
    if (isMonth) {
      final settingsRepo = context.read<SettingsRepository>();
      // Count working days (past + today) within the viewed month up to today
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monthStart = state.startDate;
      final monthEnd = state.endDate;
      // Count working days from month start up to min(today, monthEnd)
      final countUpTo = today.isBefore(monthEnd) ? today : monthEnd;
      int workingDays = 0;
      for (DateTime d = monthStart; !d.isAfter(countUpTo); d = addCalendarDays(d, 1)) {
        if (settingsRepo.isWorkDay(d)) {
          workingDays++;
        }
      }
      final averageDailySeconds = workingDays > 0 ? totalSeconds / workingDays : totalSeconds.toDouble();
      cards.add(
        _StatCard(title: tr('statistics.average_daily'), value: TimeFormatter.formatHumanReadable(averageDailySeconds.round()), icon: Icons.trending_up, color: Colors.purple),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          // Build rows of 2 cards
          final rows = <Widget>[];
          for (int i = 0; i < cards.length; i += 2) {
            if (i + 1 < cards.length) {
              rows.add(
                Row(
                  children: [
                    Expanded(child: cards[i]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[i + 1]),
                  ],
                ),
              );
            } else {
              rows.add(
                Row(
                  children: [
                    Expanded(child: cards[i]),
                    const SizedBox(width: 8),
                    const Expanded(child: SizedBox.shrink()),
                  ],
                ),
              );
            }
            if (i + 2 < cards.length) rows.add(const SizedBox(height: 8));
          }
          return Column(children: rows);
        }
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: cards[i])],
          ],
        );
      },
    );
  }

  Widget _buildMonthlyTargetsProgress(BuildContext context, StatisticsLoaded state, TimerState timerState) {
    final targetRepo = context.read<MonthlyHoursTargetRepository>();
    final settingsRepo = context.read<SettingsRepository>();
    final targets = targetRepo.getAll();
    if (targets.isEmpty) return const SizedBox.shrink();
    final companies = watchCompanies(context);
    final projectOf = context.read<ProjectRepository>().getById;

    // Calculate hours per project from the statistics entries
    final timeEntryRepo = context.read<TimeEntryRepository>();
    final dates = _getDateRange(_selectedRange, _periodOffset);
    final entries = timeEntryRepo.getByDateRange(dates.$1, dates.$2);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = addCalendarDays(today, 1);

    final hoursPerProject = <String, double>{};
    final todayHoursPerProject = <String, double>{};
    for (final entry in entries) {
      final hours = entry.actualDurationSeconds / 3600.0;
      hoursPerProject.update(entry.projectId, (val) => val + hours, ifAbsent: () => hours);
      if (!entry.startTime.isBefore(today) && entry.startTime.isBefore(tomorrow)) {
        todayHoursPerProject.update(entry.projectId, (val) => val + hours, ifAbsent: () => hours);
      }
    }

    // Include running timer seconds per project
    for (final entry in _runningSecondsPerProject(timerState, dates.$1, dates.$2).entries) {
      hoursPerProject.update(entry.key, (val) => val + entry.value / 3600.0, ifAbsent: () => entry.value / 3600.0);
    }
    for (final entry in _runningSecondsPerProject(timerState, today, tomorrow).entries) {
      todayHoursPerProject.update(entry.key, (val) => val + entry.value / 3600.0, ifAbsent: () => entry.value / 3600.0);
    }

    final progressList = MonthlyTargetCalculator(settingsRepo).progressFor(
      targets,
      monthStart: dates.$1,
      hoursPerProject: hoursPerProject,
      todayHoursPerProject: todayHoursPerProject,
      projectIdsOf: (target) => targetProjectIds(target, companies),
    );

    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: progressList.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final progressItem = progressList[index];
          final target = progressItem.target;
          final workedHours = progressItem.workedHours;
          final progress = progressItem.progress;
          final isComplete = progressItem.isComplete;
          final remainingWorkDays = progressItem.remainingWorkDays;
          final dailyNeeded = progressItem.dailyNeeded;

          return Container(
            width: 280,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isComplete ? Colors.green.withValues(alpha: 0.5) : Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    MonthlyTargetMark(target: target, companies: companies, projectOf: projectOf),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        target.name,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isComplete) ...[const Icon(Icons.check_circle, size: 14, color: Colors.green), const SizedBox(width: 4)],
                    Text(
                      '${workedHours.toStringAsFixed(1)}/${progressItem.targetHours.toStringAsFixed(0)}h',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, color: isComplete ? Colors.green : null),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    color: isComplete ? Colors.green : Theme.of(context).colorScheme.primary,
                  ),
                ),
                if (!isComplete) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        tr('monthly_targets.remaining', args: [progressItem.remainingHours.toStringAsFixed(1)]),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9, fontWeight: FontWeight.w600),
                      ),
                      if (remainingWorkDays > 0) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            tr('monthly_targets.daily_needed', namedArgs: {'hours': dailyNeeded.toStringAsFixed(1), 'days': '$remainingWorkDays'}),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9, color: Theme.of(context).colorScheme.tertiary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDailyChart(BuildContext context, StatisticsLoaded state, TimerState timerState) {
    final locale = context.locale.languageCode;
    final range = state.range;

    // Calculate running timer seconds for the viewed range
    final runningTimersInRange = _getRunningTimersInRange(timerState, state.startDate, state.endDate).where((timer) => state.includesProject(timer.projectId));

    // Build chart data based on range
    List<_ChartBar> bars;

    if (range == 'today') {
      // Show 24 hours
      final timeEntryRepo = context.read<TimeEntryRepository>();
      final entries = timeEntryRepo.getByDateRange(state.startDate, state.endDate);
      final hourlySeconds = List<int>.filled(24, 0);
      for (final entry in entries) {
        if (!state.includesProject(entry.projectId)) continue;
        final hour = entry.startTime.hour;
        hourlySeconds[hour] += entry.actualDurationSeconds;
      }
      // Add running timer seconds to current hour
      final now = DateTime.now();
      for (final t in runningTimersInRange) {
        hourlySeconds[now.hour] += t.elapsedSeconds;
      }
      bars = List.generate(24, (i) => _ChartBar(label: i.toString().padLeft(2, '0'), hours: hourlySeconds[i] / 3600));
    } else if (range == 'week') {
      // Show all 7 days of the week (Mon-Sun)
      final weekStart = state.startDate;
      final dailyMap = <DateTime, double>{};
      for (final ds in state.dailyStatistics) {
        dailyMap[DateTime(ds.date.year, ds.date.month, ds.date.day)] = ds.totalSeconds / 3600;
      }
      // Add running timer seconds to their start day
      for (final t in runningTimersInRange) {
        final dayKey = DateTime(t.startTime.year, t.startTime.month, t.startTime.day);
        dailyMap[dayKey] = (dailyMap[dayKey] ?? 0) + t.elapsedSeconds / 3600;
      }
      bars = List.generate(7, (i) {
        final day = addCalendarDays(weekStart, i);
        final dayKey = DateTime(day.year, day.month, day.day);
        return _ChartBar(label: DateFormat('E', locale).format(day), hours: dailyMap[dayKey] ?? 0);
      });
    } else if (range == 'month') {
      // Show all days of the month
      final daysInMonth = DateTime(state.startDate.year, state.startDate.month + 1, 0).day;
      final dailyMap = <int, double>{};
      for (final ds in state.dailyStatistics) {
        dailyMap[ds.date.day] = ds.totalSeconds / 3600;
      }
      // Add running timer seconds to their start day
      for (final t in runningTimersInRange) {
        final day = t.startTime.day;
        dailyMap[day] = (dailyMap[day] ?? 0) + t.elapsedSeconds / 3600;
      }
      bars = List.generate(daysInMonth, (i) {
        final dayNum = i + 1;
        return _ChartBar(label: '$dayNum', hours: dailyMap[dayNum] ?? 0);
      });
    } else if (range == 'year') {
      // Show 12 months
      final monthlySeconds = List<int>.filled(12, 0);
      for (final ds in state.dailyStatistics) {
        monthlySeconds[ds.date.month - 1] += ds.totalSeconds;
      }
      // Add running timer seconds to their start month
      for (final t in runningTimersInRange) {
        monthlySeconds[t.startTime.month - 1] += t.elapsedSeconds;
      }
      bars = List.generate(12, (i) {
        final monthDate = DateTime(state.startDate.year, i + 1);
        return _ChartBar(label: DateFormat('MMM', locale).format(monthDate), hours: monthlySeconds[i] / 3600);
      });
    } else {
      // Custom range: show daily stats as-is
      if (state.dailyStatistics.isEmpty && runningTimersInRange.isEmpty) {
        return Card(child: Center(child: Text(tr('statistics.no_data'))));
      }
      // Build a map so we can add running timer seconds
      final dailyMap = <String, double>{};
      for (final ds in state.dailyStatistics) {
        dailyMap[DateFormat('d/M', locale).format(ds.date)] = ds.totalSeconds / 3600;
      }
      for (final t in runningTimersInRange) {
        final key = DateFormat('d/M', locale).format(t.startTime);
        dailyMap[key] = (dailyMap[key] ?? 0) + t.elapsedSeconds / 3600;
      }
      bars = state.dailyStatistics.map((ds) {
        final key = DateFormat('d/M', locale).format(ds.date);
        return _ChartBar(label: key, hours: dailyMap[key] ?? 0);
      }).toList();
    }

    if (bars.isEmpty) {
      return Card(child: Center(child: Text(tr('statistics.no_data'))));
    }

    final maxY = bars.map((b) => b.hours).fold(0.0, (a, b) => a > b ? a : b);
    // Get expected daily hours from work schedule settings
    final settingsRepo = context.read<SettingsRepository>();
    double expectedDailyHours;
    if (range == 'today') {
      final dates = _getDateRange(range, _periodOffset);
      expectedDailyHours = settingsRepo.getExpectedHoursForDay(dates.$1.weekday);
    } else {
      // Average of enabled working days
      double totalHours = 0;
      int enabledDays = 0;
      for (int wd = 1; wd <= 7; wd++) {
        final h = settingsRepo.getExpectedHoursForDay(wd);
        if (h > 0) {
          totalHours += h;
          enabledDays++;
        }
      }
      expectedDailyHours = enabledDays > 0 ? totalHours / enabledDays : 0;
    }
    final chartMaxY = [maxY, expectedDailyHours].reduce((a, b) => a > b ? a : b) * 1.2;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('statistics.daily_hours'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            Expanded(
              child: BarChart(
                BarChartData(
                  barTouchData: BarTouchData(enabled: false),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      if (expectedDailyHours > 0 && range != 'year' && range != 'today')
                        HorizontalLine(
                          y: expectedDailyHours,
                          color: Colors.red.withValues(alpha: 0.5),
                          strokeWidth: 2,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: TextStyle(fontSize: 10, color: Colors.red.withValues(alpha: 0.7), fontWeight: FontWeight.w500),
                            labelResolver: (_) => '${expectedDailyHours.toStringAsFixed(1)}h',
                          ),
                        ),
                    ],
                  ),
                  alignment: BarChartAlignment.spaceAround,
                  maxY: chartMaxY,
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index >= 0 && index < bars.length) {
                            // For month with many days, skip some labels
                            if (bars.length > 15 && index % (bars.length > 20 ? 5 : 3) != 0) {
                              return const SizedBox();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(bars[index].label, style: const TextStyle(fontSize: 9)),
                            );
                          }
                          return const SizedBox();
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          return Text('${value.toStringAsFixed(0)}h', style: const TextStyle(fontSize: 10));
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: maxY > 8 ? 4 : 2),
                  barGroups: bars.asMap().entries.map((e) {
                    return BarChartGroupData(
                      x: e.key,
                      barRods: [
                        BarChartRodData(
                          toY: e.value.hours,
                          color: e.value.hours > 0 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                          width: bars.length > 20 ? 8 : (bars.length > 12 ? 14 : 20),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanyChart(BuildContext context, StatisticsLoaded state) {
    final companies = watchCompanies(context);
    final totals = companySeconds(state.projectStatistics, companies).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxSeconds = totals.isEmpty ? 0 : totals.first.value;
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('statistics.hours_by_company'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (totals.isEmpty) ...[const SizedBox(height: 8), Text(tr('statistics.no_data'))],
            for (final total in totals) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text((total.key == null ? null : companies.clientById(total.key!)?.name) ?? tr('common.no_company'), overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  Text(TimeFormatter.formatHumanReadable(total.value)),
                ],
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: maxSeconds > 0 ? (total.value / maxSeconds).clamp(0.0, 1.0) : 0,
                color: companies.colorOfClient(total.key),
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProjectDistribution(BuildContext context, StatisticsLoaded state) {
    if (state.projectStatistics.isEmpty) {
      return Card(child: Center(child: Text(tr('statistics.no_data'))));
    }

    final companies = watchCompanies(context);
    final projectColors = projectCompanyShades(state.projectStatistics, companies);
    return Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final shouldScroll = constraints.maxHeight < 430;
          final distributionContent = _distributionMode == 'projects'
              ? _buildProjectPieChart(context, state, companies, projectColors)
              : _distributionMode == 'tasks'
              ? _buildTasksPerProjectPieCharts(context, state, companies, projectColors)
              : _buildAllTasksPieChart(context, state, companies);

          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(tr('statistics.distribution'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ),
              Row(
                children: [
                  const SizedBox(width: 8),
                  Flexible(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Scale font down proportionally when space is tight, min 9px
                        final fontSize = (constraints.maxWidth / 18).clamp(9.0, 11.0);
                        return SegmentedButton<String>(
                          showSelectedIcon: PlatformUtils.isMobile,
                          segments: [
                            ButtonSegment(
                              value: 'projects',
                              label: Text(
                                tr('statistics.distribution_by_projects'),
                                style: TextStyle(fontSize: fontSize),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            ButtonSegment(
                              value: 'tasks',
                              label: Text(
                                tr('statistics.distribution_by_tasks'),
                                style: TextStyle(fontSize: fontSize),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            ButtonSegment(
                              value: 'all_tasks',
                              label: Text(
                                tr('statistics.distribution_all_tasks'),
                                style: TextStyle(fontSize: fontSize),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ],
                          selected: {_distributionMode},
                          onSelectionChanged: (s) => setState(() => _distributionMode = s.first),
                          style: ButtonStyle(visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          );

          if (shouldScroll) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  SizedBox(height: _distributionScrollHeight(), child: distributionContent),
                ],
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                Expanded(child: distributionContent),
              ],
            ),
          );
        },
      ),
    );
  }

  double _distributionScrollHeight() {
    switch (_distributionMode) {
      case 'tasks':
        return 520;
      case 'all_tasks':
        return 420;
      case 'projects':
      default:
        return 420;
    }
  }

  Widget _buildProjectPieChart(BuildContext context, StatisticsLoaded state, CompanyDirectory companies, Map<String, Color> projectColors) {
    final projectRepo = context.read<ProjectRepository>();
    return Column(
      children: [
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              sections: state.projectStatistics.map((ps) {
                final percentage = state.totalSeconds > 0 ? (ps.totalSeconds / state.totalSeconds * 100) : 0.0;
                return PieChartSectionData(
                  value: ps.totalSeconds.toDouble(),
                  title: '${percentage.toStringAsFixed(0)}%',
                  color: projectColors[ps.projectId]!,
                  radius: 60,
                  titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                );
              }).toList(),
              sectionsSpace: 2,
              centerSpaceRadius: 30,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: state.projectStatistics.length,
            itemBuilder: (context, index) {
              final ps = state.projectStatistics[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    CompanyBar(color: projectColors[ps.projectId]!, height: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ProjectCompanyLabel(projectId: ps.projectId, project: projectRepo.getById(ps.projectId), name: ps.projectName, companies: companies),
                    ),
                    const SizedBox(width: 8),
                    Text(TimeFormatter.formatHumanReadable(ps.totalSeconds), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Build per-project task breakdown: one pie chart per project
  Widget _buildTasksPerProjectPieCharts(BuildContext context, StatisticsLoaded state, CompanyDirectory companies, Map<String, Color> projectColors) {
    final timeEntryRepo = context.read<TimeEntryRepository>();
    final taskRepo = context.read<TaskRepository>();
    final entries = timeEntryRepo.getByDateRange(state.startDate, state.endDate);

    // Group entries by project, then by task
    final Map<String, Map<String, int>> projectTaskSeconds = {};
    for (final entry in entries) {
      if (!state.includesProject(entry.projectId)) continue;
      projectTaskSeconds.putIfAbsent(entry.projectId, () => {});
      projectTaskSeconds[entry.projectId]![entry.taskId] = (projectTaskSeconds[entry.projectId]![entry.taskId] ?? 0) + entry.actualDurationSeconds;
    }

    final projectRepo = context.read<ProjectRepository>();

    // Sort projects by total seconds descending
    final sortedProjects = projectTaskSeconds.entries.toList()..sort((a, b) => b.value.values.fold(0, (s, v) => s + v).compareTo(a.value.values.fold(0, (s, v) => s + v)));

    return ListView.builder(
      itemCount: sortedProjects.length,
      itemBuilder: (context, index) {
        final projectId = sortedProjects[index].key;
        final taskSecondsMap = sortedProjects[index].value;
        final project = projectRepo.getById(projectId);
        final projectColor = projectColors[projectId] ?? companies.colorOfProject(projectId);
        final totalProjectSeconds = taskSecondsMap.values.fold(0, (s, v) => s + v);

        // Build task list sorted by seconds
        final taskEntries = taskSecondsMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

        final taskColors = companyShades(projectColor, taskEntries.length);

        return Padding(
          padding: EdgeInsets.only(bottom: index < sortedProjects.length - 1 ? 20 : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CompanyBar(color: projectColor, height: 24),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ProjectCompanyLabel(projectId: projectId, project: project, name: project?.name ?? 'Unknown', companies: companies),
                  ),
                  const SizedBox(width: 8),
                  Text(TimeFormatter.formatHumanReadable(totalProjectSeconds), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: PieChart(
                        PieChartData(
                          sections: taskEntries.asMap().entries.map((e) {
                            final percentage = totalProjectSeconds > 0 ? (e.value.value / totalProjectSeconds * 100) : 0.0;
                            return PieChartSectionData(
                              value: e.value.value.toDouble(),
                              title: percentage >= 10 ? '${percentage.toStringAsFixed(0)}%' : '',
                              color: taskColors[e.key],
                              radius: 40,
                              titleStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                            );
                          }).toList(),
                          sectionsSpace: 1,
                          centerSpaceRadius: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: taskEntries.asMap().entries.map((e) {
                          final task = taskRepo.getById(e.value.key);
                          final taskName = task?.name ?? 'Unknown';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: taskColors[e.key], shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(taskName, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11), overflow: TextOverflow.ellipsis),
                                ),
                                Text(
                                  TimeFormatter.formatHumanReadable(e.value.value),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Build a single pie chart with all tasks from all projects
  Widget _buildAllTasksPieChart(BuildContext context, StatisticsLoaded state, CompanyDirectory companies) {
    final timeEntryRepo = context.read<TimeEntryRepository>();
    final taskRepo = context.read<TaskRepository>();
    final projectRepo = context.read<ProjectRepository>();
    final entries = timeEntryRepo.getByDateRange(state.startDate, state.endDate);

    final taskSeconds = <({String taskId, String projectId}), int>{};
    for (final entry in entries) {
      if (!state.includesProject(entry.projectId)) continue;
      final key = (taskId: entry.taskId, projectId: entry.projectId);
      taskSeconds.update(key, (seconds) => seconds + entry.actualDurationSeconds, ifAbsent: () => entry.actualDurationSeconds);
    }

    final sortedTasks = taskSeconds.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final totalSeconds = sortedTasks.fold(0, (s, e) => s + e.value);

    // Generate distinct colors
    final colors = _generateDistinctColors(sortedTasks.length);

    return Column(
      children: [
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              sections: sortedTasks.asMap().entries.map((e) {
                final percentage = totalSeconds > 0 ? (e.value.value / totalSeconds * 100) : 0.0;
                return PieChartSectionData(
                  value: e.value.value.toDouble(),
                  title: percentage >= 5 ? '${percentage.toStringAsFixed(0)}%' : '',
                  color: colors[e.key],
                  radius: 60,
                  titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                );
              }).toList(),
              sectionsSpace: 2,
              centerSpaceRadius: 30,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: sortedTasks.length,
            itemBuilder: (context, index) {
              final item = sortedTasks[index];
              final projectId = item.key.projectId;
              final task = taskRepo.getById(item.key.taskId);
              final project = projectRepo.getById(projectId);
              final taskName = task?.name ?? 'Unknown';

              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    CompanyBar(color: companies.colorOfProject(projectId), height: 24),
                    const SizedBox(width: 6),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: colors[index], shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(taskName, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                          _ProjectCompanyLabel(projectId: projectId, project: project, name: project?.name ?? '—', companies: companies),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(TimeFormatter.formatHumanReadable(item.value), style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Generate distinct colors for all-tasks view
  List<Color> _generateDistinctColors(int count) {
    if (count == 0) return [];
    return List.generate(count, (i) {
      final hue = (i * 360 / count) % 360;
      return HSLColor.fromAHSL(1.0, hue, 0.65, 0.50).toColor();
    });
  }
}

class _ProjectCompanyLabel extends StatelessWidget {
  final String projectId;
  final ProjectModel? project;
  final String name;
  final CompanyDirectory companies;

  const _ProjectCompanyLabel({required this.projectId, required this.project, required this.name, required this.companies});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ProjectDot(project: project),
        const SizedBox(width: 4),
        Flexible(
          child: Text(name, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: CompanyChip(client: companies.mainClientOf(projectId), color: companies.colorOfProject(projectId), dense: true),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({required this.title, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _ChartBar {
  final String label;
  final double hours;

  const _ChartBar({required this.label, required this.hours});
}
