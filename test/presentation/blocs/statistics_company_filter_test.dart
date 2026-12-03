import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timer_counter/data/models/project_model.dart';
import 'package:timer_counter/data/models/time_entry_model.dart';
import 'package:timer_counter/data/repositories/project_repository.dart';
import 'package:timer_counter/data/repositories/settings_repository.dart';
import 'package:timer_counter/data/repositories/time_entry_repository.dart';
import 'package:timer_counter/presentation/blocs/statistics/statistics_bloc.dart';
import 'package:timer_counter/presentation/blocs/statistics/statistics_event.dart';
import 'package:timer_counter/presentation/blocs/statistics/statistics_state.dart';

class _Entries extends Mock implements TimeEntryRepository {}

class _Projects extends Mock implements ProjectRepository {}

class _Settings extends Mock implements SettingsRepository {}

void main() {
  final start = DateTime(2026, 12, 1);
  final end = DateTime(2026, 12, 2);
  final load = LoadStatistics(startDate: start, endDate: end);
  late _Entries entries;
  late _Projects projects;
  late _Settings settings;

  setUp(() {
    entries = _Entries();
    projects = _Projects();
    settings = _Settings();
    when(() => settings.getPdfReportProjectIds()).thenReturn(['p1', 'p2']);
    when(() => settings.setPdfReportProjectIds(any())).thenAnswer((_) async {});
    when(() => projects.getAll()).thenReturn(<ProjectModel>[]);
    when(() => entries.getByDateRange(start, end)).thenReturn([
      TimeEntryModel(id: 'e1', projectId: 'p1', taskId: 'task', startTime: start, createdAt: start, durationSeconds: 100),
      TimeEntryModel(id: 'e2', projectId: 'p2', taskId: 'task', startTime: start, createdAt: start, durationSeconds: 200),
      TimeEntryModel(id: 'e3', projectId: 'p3', taskId: 'task', startTime: start, createdAt: start, durationSeconds: 300),
    ]);
  });

  StatisticsBloc build() => StatisticsBloc(timeEntryRepository: entries, projectRepository: projects, settingsRepository: settings);

  Matcher loaded(int seconds, Set<String?> companyIds, List<String> projectIds, Set<String> resultIds) => isA<StatisticsLoaded>()
      .having((state) => state.totalSeconds, 'seconds', seconds)
      .having((state) => state.dailyStatistics.fold<int>(0, (sum, day) => sum + day.totalSeconds), 'daily seconds', seconds)
      .having((state) => state.filteredCompanyIds, 'company selection', companyIds)
      .having((state) => state.filteredProjectIds, 'project selection', projectIds)
      .having((state) => state.projectStatistics.map((project) => project.projectId).toSet(), 'projects in statistics', resultIds)
      .having((state) => {'p1', 'p2', 'p3'}.where(state.includesProject).toSet(), 'effective project filter', resultIds);

  blocTest<StatisticsBloc, StatisticsState>(
    'intersects both filters and only saves explicit project selections',
    build: build,
    act: (bloc) => bloc
      ..add(load)
      ..add(FilterStatisticsCompanies(companyIds: {'client', null}, matchingProjectIds: {'p1', 'p3'}))
      ..add(const FilterStatisticsProjects(['p2']))
      ..add(FilterStatisticsCompanies(companyIds: const {}, matchingProjectIds: const {})),
    expect: () => [
      const StatisticsLoading(),
      loaded(300, {}, ['p1', 'p2'], {'p1', 'p2'}),
      loaded(100, {'client', null}, ['p1', 'p2'], {'p1'}),
      loaded(0, {'client', null}, ['p2'], {}),
      loaded(200, {}, ['p2'], {'p2'}),
    ],
    verify: (_) {
      verify(() => settings.getPdfReportProjectIds()).called(1);
      verify(() => settings.setPdfReportProjectIds(['p2'])).called(1);
      verifyNoMoreInteractions(settings);
    },
  );

  blocTest<StatisticsBloc, StatisticsState>(
    'retains a company selection with no matching projects when a range loads',
    build: build,
    act: (bloc) {
      final selectedIds = <String?>{'client'};
      final matchingIds = <String>{};
      bloc.add(FilterStatisticsCompanies(companyIds: selectedIds, matchingProjectIds: matchingIds));
      selectedIds.clear();
      matchingIds.add('p1');
      bloc.add(load);
    },
    expect: () => [
      const StatisticsLoading(),
      loaded(0, {'client'}, ['p1', 'p2'], {}),
    ],
    verify: (bloc) {
      final state = bloc.state as StatisticsLoaded;
      expect(() => state.filteredCompanyIds.add(null), throwsUnsupportedError);
      verifyNever(() => settings.setPdfReportProjectIds(any()));
    },
  );
}
