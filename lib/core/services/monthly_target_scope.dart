import '../../data/models/monthly_hours_target_model.dart';
import '../../data/models/project_model.dart';
import '../utils/company_directory.dart';
import 'monthly_target_calculator.dart';

/// Which projects' hours count towards a monthly target.
///
/// A company target is resolved live from the project ↔ company links, so a project added to the company later
/// counts without editing the target.
Set<String> targetProjectIds(MonthlyHoursTargetModel target, CompanyDirectory companies) => switch (target.kind) {
  MonthlyTargetKind.company => target.clientId == null ? const {} : companies.projectIdsOfClient(target.clientId!),
  MonthlyTargetKind.project => target.projectIds.take(1).toSet(),
  MonthlyTargetKind.custom => target.projectIds.toSet(),
};

/// The one-off conversion of the old project-group targets into company and project targets.
///
/// A group with one project becomes a project target; a group whose projects all have the same main company and
/// cover all of that company's active projects becomes a company target; anything else stays a custom group.
/// Returns only the targets that change.
List<MonthlyHoursTargetModel> migrateTargetKinds(List<MonthlyHoursTargetModel> targets, CompanyDirectory companies, List<ProjectModel> projects) {
  final activeIds = {
    for (final p in projects)
      if (!p.isArchived) p.id,
  };
  final changed = <MonthlyHoursTargetModel>[];
  for (final target in targets) {
    if (target.kind != MonthlyTargetKind.custom || target.projectIds.isEmpty) continue;
    final ids = target.projectIds.toSet();
    if (ids.length == 1) {
      changed.add(target.copyWith(kind: MonthlyTargetKind.project, projectIds: [ids.first]));
      continue;
    }
    final owners = {for (final id in ids) companies.mainClientOf(id)?.id};
    if (owners.length != 1 || owners.first == null) continue;
    final clientId = owners.first!;
    final companyActive = companies.projectIdsOfClient(clientId).intersection(activeIds);
    if (companyActive.isNotEmpty && ids.containsAll(companyActive)) {
      changed.add(target.copyWith(kind: MonthlyTargetKind.company, clientId: clientId));
    }
  }
  return changed;
}

/// Sum of the targets' daily needs, or null when targets share projects (e.g. a company target and one of its
/// project targets) and a sum would count the same hours twice.
double? combinedDailyNeed(Iterable<MonthlyTargetProgress> progress, CompanyDirectory companies) {
  final seen = <String>{};
  for (final item in progress) {
    final ids = targetProjectIds(item.target, companies);
    if (ids.any(seen.contains)) return null;
    seen.addAll(ids);
  }
  return progress.fold<double>(0, (sum, item) => sum + item.dailyNeeded);
}
