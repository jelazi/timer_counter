import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/services/earnings.dart';
import '../../core/services/monthly_target_calculator.dart';
import '../../core/services/monthly_target_scope.dart';
import '../../core/utils/calendar_day.dart';
import '../../core/utils/company_directory.dart';
import '../../core/utils/time_formatter.dart';
import '../../data/models/project_model.dart';
import '../../data/models/task_model.dart';
import '../../data/repositories/monthly_hours_target_repository.dart';
import '../../data/repositories/project_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/repositories/time_entry_repository.dart';
import '../blocs/settings/settings_bloc.dart';
import '../blocs/settings/settings_state.dart';
import '../blocs/timer/timer_bloc.dart';
import '../blocs/timer/timer_event.dart';
import '../blocs/timer/timer_state.dart';
import '../widgets/company_marks.dart';
import '../widgets/desktop/pane_header.dart';
import '../widgets/monthly_target_mark.dart';
import '../widgets/pomodoro_card.dart';
import '../widgets/time_entry_list_item.dart';

class TimeTrackingScreen extends StatefulWidget {
  const TimeTrackingScreen({super.key});

  @override
  State<TimeTrackingScreen> createState() => _TimeTrackingScreenState();
}

class _TimeTrackingScreenState extends State<TimeTrackingScreen> {
  ProjectModel? _selectedProject;
  TaskModel? _selectedTask;
  List<TaskModel> _tasks = [];
  bool _initialized = false;

  void _initSelection() {
    if (_initialized) return;
    _initialized = true;

    final settingsRepo = context.read<SettingsRepository>();
    final projectRepo = context.read<ProjectRepository>();
    final taskRepo = context.read<TaskRepository>();

    final lastProjectId = settingsRepo.getLastProjectId();
    final lastTaskId = settingsRepo.getLastTaskId();

    if (lastProjectId != null) {
      final project = projectRepo.getById(lastProjectId);
      if (project != null && !project.isArchived) {
        _selectedProject = project;
        _tasks = taskRepo.getByProject(project.id);
        if (lastTaskId != null && _tasks.isNotEmpty) {
          try {
            _selectedTask = _tasks.firstWhere((t) => t.id == lastTaskId);
          } catch (_) {
            _selectedTask = _tasks.first;
          }
        } else if (_tasks.isNotEmpty) {
          _selectedTask = _tasks.first;
        }
      }
    }

    if (_selectedProject == null) {
      final projects = projectRepo.getActive();
      if (projects.isNotEmpty) {
        _selectedProject = projects.first;
        _tasks = taskRepo.getByProject(projects.first.id);
        if (_tasks.isNotEmpty) _selectedTask = _tasks.first;
      }
    }
  }

  void _loadTasks(String projectId) {
    final taskRepo = context.read<TaskRepository>();
    setState(() {
      _tasks = taskRepo.getByProject(projectId);
      if (_selectedTask != null && !_tasks.any((t) => t.id == _selectedTask!.id)) {
        _selectedTask = _tasks.isNotEmpty ? _tasks.first : null;
      }
    });
  }

  void _startTimer() {
    if (_selectedProject == null || _selectedTask == null) return;
    final settingsRepo = context.read<SettingsRepository>();
    settingsRepo.setLastProjectId(_selectedProject!.id);
    settingsRepo.setLastTaskId(_selectedTask!.id);
    settingsRepo.addRecentTask(_selectedProject!.id, _selectedTask!.id);
    context.read<TimerBloc>().add(StartTimer(projectId: _selectedProject!.id, taskId: _selectedTask!.id));
  }

  void _stopTimer(String timerId) {
    context.read<TimerBloc>().add(StopTimer(timerId));
  }

  void _switchTimer() {
    if (_selectedProject == null || _selectedTask == null) return;
    final settingsRepo = context.read<SettingsRepository>();
    settingsRepo.setLastProjectId(_selectedProject!.id);
    settingsRepo.setLastTaskId(_selectedTask!.id);
    settingsRepo.addRecentTask(_selectedProject!.id, _selectedTask!.id);
    context.read<TimerBloc>().add(StartTimer(projectId: _selectedProject!.id, taskId: _selectedTask!.id));
  }

  void _selectRecentTask(String projectId, String taskId) {
    final projectRepo = context.read<ProjectRepository>();
    final taskRepo = context.read<TaskRepository>();
    final project = projectRepo.getById(projectId);
    final task = taskRepo.getById(taskId);
    if (project == null || task == null || project.isArchived) return;
    setState(() {
      _selectedProject = project;
      _tasks = taskRepo.getByProject(project.id);
      _selectedTask = task;
    });
  }

  Widget _buildRecentTasksChips(BuildContext context, TimerRunning timerState) {
    final settingsRepo = context.read<SettingsRepository>();
    final projectRepo = context.read<ProjectRepository>();
    final taskRepo = context.read<TaskRepository>();
    final recentPairs = settingsRepo.getRecentTasks();
    final companies = watchCompanies(context);

    // Collect running project+task pairs
    final runningPairs = timerState.runningTimers.map((t) => '${t.projectId}:${t.taskId}').toSet();

    // Filter out invalid/archived entries
    final validRecent = <({ProjectModel project, TaskModel task})>[];
    for (final pair in recentPairs) {
      final project = projectRepo.getById(pair['projectId'] ?? '');
      final task = taskRepo.getById(pair['taskId'] ?? '');
      if (project != null && task != null && !project.isArchived) {
        validRecent.add((project: project, task: task));
      }
    }

    if (validRecent.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('time_tracking.recent_tasks'), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final r in validRecent)
                _RecentTaskChip(
                  project: r.project,
                  task: r.task,
                  companies: companies,
                  isRunning: runningPairs.contains('${r.project.id}:${r.task.id}'),
                  isSelected: _selectedProject?.id == r.project.id && _selectedTask?.id == r.task.id,
                  onPressed: () => _selectRecentTask(r.project.id, r.task.id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  _ButtonMode _getButtonMode(TimerRunning timerState) {
    if (timerState.runningTimers.isEmpty) return _ButtonMode.start;
    final runningTimer = timerState.runningTimers.first;
    if (_selectedProject?.id == runningTimer.projectId && _selectedTask?.id == runningTimer.taskId) {
      return _ButtonMode.stop;
    }
    return _ButtonMode.switchTimer;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TimerBloc, TimerState>(
      builder: (context, timerState) {
        return BlocBuilder<SettingsBloc, SettingsState>(
          builder: (context, settingsState) {
            if (timerState is TimerRunning) {
              _initSelection();
              return _buildContent(context, timerState, settingsState);
            }
            return const Center(child: CircularProgressIndicator());
          },
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, TimerRunning timerState, SettingsState settingsState) {
    final companies = watchCompanies(context);
    final projects = sortProjectsByCompany(context.read<ProjectRepository>().getActive(), companies);
    final buttonMode = _getButtonMode(timerState);
    final isRunning = timerState.runningTimers.isNotEmpty;

    final isMobile = MediaQuery.of(context).size.width < 600;

    final dateLabel = DateFormat('EEEE, d MMMM yyyy', context.locale.languageCode).format(DateTime.now());

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isMobile) PaneHeader(title: tr('time_tracking.title'), subtitle: dateLabel, actions: [if (isRunning) _buildRunningBadge(context, timerState, settingsState)]),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(isMobile ? 16 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  if (isMobile) ...[
                    Text(tr('time_tracking.title'), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('EEEE, d MMMM yyyy', context.locale.languageCode).format(DateTime.now()),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                    ),
                    if (isRunning) ...[const SizedBox(height: 8), _buildRunningBadge(context, timerState, settingsState)],
                    const SizedBox(height: 16),
                  ],
                  // Recent tasks quick-select
                  _buildRecentTasksChips(context, timerState),
                  // Project/Task selector card
                  Card(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 12),
                      child: isMobile
                          ? Column(
                              children: [
                                DropdownButtonFormField<ProjectModel>(
                                  decoration: InputDecoration(
                                    labelText: tr('time_tracking.select_project'),
                                    prefixIcon: const Icon(Icons.folder_outlined),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  ),
                                  isExpanded: true,
                                  initialValue: _selectedProject,
                                  items: [
                                    for (final project in projects)
                                      DropdownMenuItem(
                                        value: project,
                                        child: ProjectWithCompanyLabel(project: project, companies: companies),
                                      ),
                                  ],
                                  onChanged: (project) {
                                    setState(() => _selectedProject = project);
                                    if (project != null) _loadTasks(project.id);
                                  },
                                ),
                                const SizedBox(height: 8),
                                DropdownButtonFormField<TaskModel>(
                                  decoration: InputDecoration(
                                    labelText: tr('time_tracking.select_task'),
                                    prefixIcon: const Icon(Icons.task_outlined),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  ),
                                  isExpanded: true,
                                  initialValue: _selectedTask,
                                  items: _tasks.map((task) => DropdownMenuItem(value: task, child: Text(task.name))).toList(),
                                  onChanged: (task) => setState(() => _selectedTask = task),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(width: double.infinity, height: 48, child: _buildActionButton(buttonMode, timerState)),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: DropdownButtonFormField<ProjectModel>(
                                    decoration: InputDecoration(
                                      labelText: tr('time_tracking.select_project'),
                                      prefixIcon: const Icon(Icons.folder_outlined),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    ),
                                    isExpanded: true,
                                    initialValue: _selectedProject,
                                    items: [
                                      for (final project in projects)
                                        DropdownMenuItem(
                                          value: project,
                                          child: ProjectWithCompanyLabel(project: project, companies: companies),
                                        ),
                                    ],
                                    onChanged: (project) {
                                      setState(() => _selectedProject = project);
                                      if (project != null) _loadTasks(project.id);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 3,
                                  child: DropdownButtonFormField<TaskModel>(
                                    decoration: InputDecoration(
                                      labelText: tr('time_tracking.select_task'),
                                      prefixIcon: const Icon(Icons.task_outlined),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    ),
                                    isExpanded: true,
                                    initialValue: _selectedTask,
                                    items: _tasks.map((task) => DropdownMenuItem(value: task, child: Text(task.name))).toList(),
                                    onChanged: (task) => setState(() => _selectedTask = task),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SizedBox(height: 34, child: _buildActionButton(buttonMode, timerState)),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isMobile) ...[
                    // Cards scroll with entries on mobile
                    Expanded(
                      child: timerState.todayEntries.isEmpty
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const PomodoroCard(),
                                if (isRunning) ...[_buildRunningTimerCard(context, timerState, settingsState), const SizedBox(height: 16)],
                                _buildTotalTodayCard(context, timerState, settingsState),
                                const SizedBox(height: 16),
                                Expanded(
                                  child: Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.timer_off_outlined, size: 64, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
                                        const SizedBox(height: 16),
                                        Text(
                                          tr('time_tracking.no_entries_today'),
                                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : ListView(
                              children: [
                                const PomodoroCard(),
                                if (isRunning) ...[_buildRunningTimerCard(context, timerState, settingsState), const SizedBox(height: 16)],
                                _buildTotalTodayCard(context, timerState, settingsState),
                                const SizedBox(height: 16),
                                Text(tr('time_tracking.today'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                                const SizedBox(height: 12),
                                ...timerState.todayEntries.map((entry) {
                                  final projectRepo = context.read<ProjectRepository>();
                                  final taskRepo = context.read<TaskRepository>();
                                  final project = projectRepo.getById(entry.projectId);
                                  final task = taskRepo.getById(entry.taskId);
                                  return TimeEntryListItem(entry: entry, project: project, task: task, showSeconds: settingsState.showSeconds);
                                }),
                              ],
                            ),
                    ),
                  ] else ...[
                    const PomodoroCard(),
                    if (isRunning) ...[_buildRunningTimerCard(context, timerState, settingsState), const SizedBox(height: 16)],
                    _buildTotalTodayCard(context, timerState, settingsState),
                    const SizedBox(height: 24),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('time_tracking.today'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 12),
                          Expanded(
                            child: timerState.todayEntries.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.timer_off_outlined, size: 64, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
                                        const SizedBox(height: 16),
                                        Text(
                                          tr('time_tracking.no_entries_today'),
                                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
                                        ),
                                      ],
                                    ),
                                  )
                                : TimeEntryGroup(
                                    child: ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: timerState.todayEntries.length,
                                      itemBuilder: (context, index) {
                                        final entry = timerState.todayEntries[index];
                                        final projectRepo = context.read<ProjectRepository>();
                                        final taskRepo = context.read<TaskRepository>();
                                        final project = projectRepo.getById(entry.projectId);
                                        final task = taskRepo.getById(entry.taskId);
                                        return TimeEntryListItem(
                                          entry: entry,
                                          project: project,
                                          task: task,
                                          showSeconds: settingsState.showSeconds,
                                          isLast: index == timerState.todayEntries.length - 1,
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRunningBadge(BuildContext context, TimerRunning timerState, SettingsState settingsState) {
    final timer = timerState.runningTimers.first;
    final projectRepo = context.read<ProjectRepository>();
    final taskRepo = context.read<TaskRepository>();
    final project = projectRepo.getById(timer.projectId);
    final task = taskRepo.getById(timer.taskId);
    final companies = watchCompanies(context);
    final client = companies.mainClientOf(timer.projectId);
    final projectColor = companies.colorOfProject(timer.projectId);

    final isMobile = MediaQuery.of(context).size.width < 600;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 12, vertical: isMobile ? 8 : 4),
      decoration: BoxDecoration(
        color: projectColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: projectColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 6, spreadRadius: 1)],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  project?.name ?? 'Unknown',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: projectColor),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [task?.name ?? '', client?.name ?? tr('common.no_company')].where((t) => t.isNotEmpty).join(' · '),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            TimeFormatter.formatDuration(timer.elapsedSeconds, showSeconds: settingsState.showSeconds),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: [const FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(_ButtonMode mode, TimerRunning timerState) {
    switch (mode) {
      case _ButtonMode.start:
        return FilledButton.icon(
          onPressed: (_selectedProject != null && _selectedTask != null) ? _startTimer : null,
          icon: const Icon(Icons.play_arrow),
          label: Text(tr('time_tracking.start_timer')),
        );
      case _ButtonMode.stop:
        return FilledButton.icon(
          onPressed: () => _stopTimer(timerState.runningTimers.first.id),
          icon: const Icon(Icons.stop),
          label: Text(tr('time_tracking.stop_timer')),
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
        );
      case _ButtonMode.switchTimer:
        return FilledButton.icon(
          onPressed: (_selectedProject != null && _selectedTask != null) ? _switchTimer : null,
          icon: const Icon(Icons.swap_horiz),
          label: Text(tr('time_tracking.switch_timer')),
          style: FilledButton.styleFrom(backgroundColor: Colors.orange),
        );
    }
  }

  Widget _buildRunningTimerCard(BuildContext context, TimerRunning timerState, SettingsState settingsState) {
    final timer = timerState.runningTimers.first;
    final projectRepo = context.read<ProjectRepository>();
    final taskRepo = context.read<TaskRepository>();
    final project = projectRepo.getById(timer.projectId);
    final task = taskRepo.getById(timer.taskId);
    final companies = watchCompanies(context);
    final projectColor = companies.colorOfProject(timer.projectId);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: projectColor, width: 4)),
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 8, spreadRadius: 2)],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ProjectDot(project: project),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          project?.name ?? 'Unknown Project',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: CompanyChip(client: companies.mainClientOf(timer.projectId), color: projectColor, dense: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    task?.name ?? 'Unknown Task',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Text(
              TimeFormatter.formatDuration(timer.elapsedSeconds, showSeconds: settingsState.showSeconds),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold, fontFeatures: [const FontFeature.tabularFigures()]),
            ),
            const SizedBox(width: 16),
            IconButton.filled(
              onPressed: () => _stopTimer(timer.id),
              icon: const Icon(Icons.stop),
              style: IconButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalTodayCard(BuildContext context, TimerRunning timerState, SettingsState settingsState) {
    final settingsRepo = context.read<SettingsRepository>();
    final expectedHours = settingsRepo.getTodayExpectedHours();
    final workedSeconds = timerState.totalTodaySeconds;
    final expectedSeconds = (expectedHours * 3600).round();
    final remainingSeconds = expectedSeconds - workedSeconds;
    final isOvertime = remainingSeconds < 0;

    final companies = watchCompanies(context);
    final monthlyProgress = _calculateMonthlyProgress(context, companies).where((item) => item.dailyNeeded > 0);

    final iconWidget = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
      child: Icon(Icons.today, color: Theme.of(context).colorScheme.primary, size: 24),
    );

    final totalTodayColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('time_tracking.total_today'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6))),
        const SizedBox(height: 4),
        Text(
          TimeFormatter.formatDuration(timerState.totalTodaySeconds, showSeconds: settingsState.showSeconds),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );

    final remainingColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isOvertime ? tr('time_tracking.overtime') : tr('time_tracking.remaining_today'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
        ),
        const SizedBox(height: 4),
        Text(
          TimeFormatter.formatDuration(remainingSeconds.abs(), showSeconds: false),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: isOvertime ? Colors.orange : (remainingSeconds < 3600 ? Colors.green : null)),
        ),
      ],
    );

    final expectedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('time_tracking.expected_today'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6))),
        const SizedBox(height: 4),
        Text('${expectedHours.toStringAsFixed(1)}h', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500)),
      ],
    );

    final progressWidget = SizedBox(
      width: 50,
      height: 50,
      child: CircularProgressIndicator(
        value: expectedSeconds > 0 ? (workedSeconds / expectedSeconds).clamp(0.0, 1.0) : 0,
        strokeWidth: 5,
        backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
        color: isOvertime ? Colors.orange : Theme.of(context).colorScheme.primary,
      ),
    );

    final divider = Container(width: 1, height: 40, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2));

    final projectOf = context.read<ProjectRepository>().getById;
    final monthlyNeeds = _buildMonthlyDailyNeeds(context, monthlyProgress, companies, projectOf, expectedHours);
    final runningEarned = Earnings.ofRunning(timerState.runningTimers, projectOf);
    final todayEarned = Earnings.ofEntries(timerState.todayEntries, projectOf) + runningEarned;
    final monthEarned = Earnings.ofEntries(context.read<TimeEntryRepository>().getThisMonth(), projectOf) + runningEarned;
    final currency = settingsRepo.getCurrency();
    final locale = context.locale.toString();
    final earnedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('earnings.today'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6))),
        const SizedBox(height: 4),
        Text(
          Earnings.format(todayEarned, currency, locale),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 2),
        Text(
          '${tr('earnings.this_month')}: ${Earnings.format(monthEarned, currency, locale)}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500, fontSize: 11),
        ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 500;

            if (isCompact) {
              // Compact 2-row layout for narrow screens (phones)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      iconWidget,
                      const SizedBox(width: 16),
                      Expanded(child: totalTodayColumn),
                      if (expectedHours > 0) ...[const SizedBox(width: 12), progressWidget],
                    ],
                  ),
                  if (expectedHours > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const SizedBox(width: 64),
                        Expanded(child: remainingColumn),
                        const SizedBox(width: 16),
                        Expanded(child: expectedColumn),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const SizedBox(width: 64),
                      Expanded(child: earnedColumn),
                    ],
                  ),
                  monthlyNeeds,
                ],
              );
            }

            // Wide layout (tablets / desktop) — original design
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    iconWidget,
                    const SizedBox(width: 16),
                    totalTodayColumn,
                    const SizedBox(width: 24),
                    divider,
                    const SizedBox(width: 24),
                    earnedColumn,
                    if (expectedHours > 0) ...[
                      const SizedBox(width: 24),
                      divider,
                      const SizedBox(width: 24),
                      remainingColumn,
                      const SizedBox(width: 24),
                      expectedColumn,
                      const Spacer(),
                      progressWidget,
                    ],
                  ],
                ),
                monthlyNeeds,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMonthlyDailyNeeds(
    BuildContext context,
    Iterable<MonthlyTargetProgress> progress,
    CompanyDirectory companies,
    ProjectModel? Function(String) projectOf,
    double expectedHours,
  ) {
    if (progress.isEmpty) return const SizedBox.shrink();
    final dailyNeeded = combinedDailyNeed(progress, companies);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dailyNeeded != null)
            Text(
              tr('time_tracking.needed_per_day_month', namedArgs: {'hours': dailyNeeded.toStringAsFixed(1)}),
              style: theme.textTheme.bodySmall?.copyWith(
                color: dailyNeeded > expectedHours ? Colors.orange : theme.colorScheme.tertiary,
                fontWeight: FontWeight.w500,
                fontSize: 11,
              ),
            ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 12,
              children: [
                for (final item in progress)
                  Row(
                    spacing: 6,
                    children: [
                      MonthlyTargetMark(target: item.target, companies: companies, projectOf: projectOf),
                      Text('${item.target.name} · ${item.dailyNeeded.toStringAsFixed(1)}h', style: theme.textTheme.bodySmall),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<MonthlyTargetProgress> _calculateMonthlyProgress(BuildContext context, CompanyDirectory companies) {
    final targetRepo = context.read<MonthlyHoursTargetRepository>();
    final timeEntryRepo = context.read<TimeEntryRepository>();
    final settingsRepo = context.read<SettingsRepository>();
    final targets = targetRepo.getAll();
    if (targets.isEmpty) return const [];

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = addCalendarDays(today, 1);

    // Get all entries for this month
    final monthEntries = timeEntryRepo.getByDateRange(monthStart, monthEnd);
    final hoursPerProject = <String, double>{};
    final todayHoursPerProject = <String, double>{};
    for (final entry in monthEntries) {
      final hours = entry.actualDurationSeconds / 3600.0;
      hoursPerProject.update(entry.projectId, (val) => val + hours, ifAbsent: () => hours);
      if (!entry.startTime.isBefore(today) && entry.startTime.isBefore(tomorrow)) {
        todayHoursPerProject.update(entry.projectId, (val) => val + hours, ifAbsent: () => hours);
      }
    }

    // Include running timer seconds per project
    final timerState = context.read<TimerBloc>().state;
    if (timerState is TimerRunning) {
      for (final t in timerState.runningTimers) {
        if (!t.startTime.isBefore(monthStart) && t.startTime.isBefore(monthEnd)) {
          final hours = t.elapsedSeconds / 3600.0;
          hoursPerProject.update(t.projectId, (val) => val + hours, ifAbsent: () => hours);
          if (!t.startTime.isBefore(today) && t.startTime.isBefore(tomorrow)) {
            todayHoursPerProject.update(t.projectId, (val) => val + hours, ifAbsent: () => hours);
          }
        }
      }
    }

    return MonthlyTargetCalculator(settingsRepo).progressFor(
      targets,
      monthStart: monthStart,
      hoursPerProject: hoursPerProject,
      todayHoursPerProject: todayHoursPerProject,
      projectIdsOf: (target) => targetProjectIds(target, companies),
    );
  }
}

enum _ButtonMode { start, stop, switchTimer }

class _RecentTaskChip extends StatelessWidget {
  final ProjectModel project;
  final TaskModel task;
  final CompanyDirectory companies;
  final bool isRunning;
  final bool isSelected;
  final VoidCallback onPressed;

  const _RecentTaskChip({required this.project, required this.task, required this.companies, required this.isRunning, required this.isSelected, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = companies.colorOfProject(project.id);
    final client = companies.mainClientOf(project.id);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.35);
    return Opacity(
      opacity: isRunning ? 0.5 : 1,
      child: Material(
        color: color.withValues(alpha: isSelected ? 0.18 : 0.07),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: isSelected ? color : color.withValues(alpha: 0.35), width: isSelected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isRunning ? null : onPressed,
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: color),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.name,
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: isSelected ? FontWeight.bold : FontWeight.w600, color: isRunning ? muted : null),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            client?.name ?? tr('common.no_company'),
                            style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 6),
                          ProjectDot(project: project, size: 6),
                          const SizedBox(width: 4),
                          Text(project.name, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurface.withValues(alpha: 0.6))),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
