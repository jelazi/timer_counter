import 'package:equatable/equatable.dart';

abstract class StatisticsEvent extends Equatable {
  const StatisticsEvent();

  @override
  List<Object?> get props => [];
}

class LoadStatistics extends StatisticsEvent {
  final DateTime startDate;
  final DateTime endDate;
  final String range;

  const LoadStatistics({required this.startDate, required this.endDate, this.range = 'custom'});

  @override
  List<Object?> get props => [startDate, endDate, range];
}

class ChangeStatisticsRange extends StatisticsEvent {
  final String range; // 'today', 'week', 'month', 'custom'

  const ChangeStatisticsRange(this.range);

  @override
  List<Object?> get props => [range];
}

class FilterStatisticsProjects extends StatisticsEvent {
  final List<String> projectIds;

  const FilterStatisticsProjects(this.projectIds);

  @override
  List<Object?> get props => [projectIds];
}

class FilterStatisticsCompanies extends StatisticsEvent {
  final Set<String?> companyIds;
  final Set<String> matchingProjectIds;

  FilterStatisticsCompanies({required Set<String?> companyIds, required Set<String> matchingProjectIds})
    : companyIds = Set.unmodifiable(companyIds),
      matchingProjectIds = Set.unmodifiable(matchingProjectIds);

  @override
  List<Object?> get props => [companyIds, matchingProjectIds];
}
