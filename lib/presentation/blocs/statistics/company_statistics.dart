import 'package:flutter/material.dart';

import '../../../core/utils/company_directory.dart';
import 'statistics_state.dart';

Map<String?, int> companySeconds(Iterable<ProjectStatistic> projects, CompanyDirectory companies) {
  final totals = <String?, int>{};
  for (final project in projects) {
    final companyId = companies.mainClientOf(project.projectId)?.id;
    totals.update(companyId, (seconds) => seconds + project.totalSeconds, ifAbsent: () => project.totalSeconds);
  }
  return totals;
}

Map<String, Color> projectCompanyShades(Iterable<ProjectStatistic> projects, CompanyDirectory companies) {
  final projectIdsByCompany = <String?, List<String>>{};
  for (final project in projects) {
    final companyId = companies.mainClientOf(project.projectId)?.id;
    projectIdsByCompany.putIfAbsent(companyId, () => []).add(project.projectId);
  }

  final colors = <String, Color>{};
  for (final group in projectIdsByCompany.entries) {
    final projectIds = group.value..sort();
    final shades = companyShades(companies.colorOfClient(group.key), projectIds.length);
    for (var index = 0; index < projectIds.length; index++) {
      colors[projectIds[index]] = shades[index];
    }
  }
  return colors;
}

List<Color> companyShades(Color color, int count) {
  if (count == 0) return const [];
  if (count == 1) return [color];
  final hsl = HSLColor.fromColor(color);
  final middle = hsl.lightness.clamp(0.36, 0.64);
  return List.generate(count, (index) {
    final lightness = middle + (index / (count - 1) - 0.5) * 0.32;
    return hsl.withLightness(lightness).toColor();
  });
}
