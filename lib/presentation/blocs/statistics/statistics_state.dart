import 'package:equatable/equatable.dart';

class ProjectStatistic extends Equatable {
  final String projectId;
  final String projectName;
  final int colorValue;
  final int totalSeconds;
  final double revenue;
  final bool isBillable;

  const ProjectStatistic({
    required this.projectId,
    required this.projectName,
    required this.colorValue,
    required this.totalSeconds,
    required this.revenue,
    required this.isBillable,
  });

  @override
  List<Object?> get props => [projectId, projectName, colorValue, totalSeconds, revenue, isBillable];
}

class DailyStatistic extends Equatable {
  final DateTime date;
  final int totalSeconds;
  final double revenue;

  const DailyStatistic({required this.date, required this.totalSeconds, required this.revenue});

  @override
  List<Object?> get props => [date, totalSeconds, revenue];
}

abstract class StatisticsState extends Equatable {
  const StatisticsState();

  @override
  List<Object?> get props => [];
}

class StatisticsInitial extends StatisticsState {
  const StatisticsInitial();
}

class StatisticsLoading extends StatisticsState {
  const StatisticsLoading();
}

class StatisticsLoaded extends StatisticsState {
  final DateTime startDate;
  final DateTime endDate;
  final String range;
  final int totalSeconds;
  final int billableSeconds;
  final int nonBillableSeconds;
  final double totalRevenue;
  final double averageDailySeconds;
  final List<ProjectStatistic> projectStatistics;
  final List<DailyStatistic> dailyStatistics;
  final List<String> filteredProjectIds;
  final Set<String?> filteredCompanyIds;
  final Set<String>? companyProjectIds;

  StatisticsLoaded({
    required this.startDate,
    required this.endDate,
    required this.range,
    required this.totalSeconds,
    required this.billableSeconds,
    required this.nonBillableSeconds,
    required this.totalRevenue,
    required this.averageDailySeconds,
    required List<ProjectStatistic> projectStatistics,
    required List<DailyStatistic> dailyStatistics,
    List<String> filteredProjectIds = const [],
    Set<String?> filteredCompanyIds = const {},
    Set<String>? companyProjectIds,
  }) : projectStatistics = List.unmodifiable(projectStatistics),
       dailyStatistics = List.unmodifiable(dailyStatistics),
       filteredProjectIds = List.unmodifiable(filteredProjectIds),
       filteredCompanyIds = Set.unmodifiable(filteredCompanyIds),
       companyProjectIds = companyProjectIds == null ? null : Set.unmodifiable(companyProjectIds);

  bool includesProject(String projectId) => (filteredProjectIds.isEmpty || filteredProjectIds.contains(projectId)) && (companyProjectIds?.contains(projectId) ?? true);

  @override
  List<Object?> get props => [
    startDate,
    endDate,
    range,
    totalSeconds,
    billableSeconds,
    nonBillableSeconds,
    totalRevenue,
    averageDailySeconds,
    projectStatistics,
    dailyStatistics,
    filteredProjectIds,
    filteredCompanyIds,
    companyProjectIds,
  ];
}

class StatisticsError extends StatisticsState {
  final String message;
  const StatisticsError(this.message);

  @override
  List<Object?> get props => [message];
}
