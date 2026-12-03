import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/utils/company_directory.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/project_client_model.dart';
import 'package:timer_counter/presentation/blocs/statistics/company_statistics.dart';
import 'package:timer_counter/presentation/blocs/statistics/statistics_state.dart';

void main() {
  final date = DateTime(2026, 12, 3);
  const firstColor = Color(0xFF0055AA);
  const secondColor = Color(0xFFEE5500);
  final companies = CompanyDirectory(
    [
      ClientModel(id: 'first', name: 'First', createdAt: date, colorValue: firstColor.toARGB32()),
      ClientModel(id: 'second', name: 'Second', createdAt: date, colorValue: secondColor.toARGB32()),
    ],
    [
      ProjectClientModel(id: 'secondary', projectId: 'a', clientId: 'second', position: 1, createdAt: date),
      ProjectClientModel(id: 'primary', projectId: 'a', clientId: 'first', createdAt: date),
      ProjectClientModel(id: 'same-company', projectId: 'b', clientId: 'first', createdAt: date),
      ProjectClientModel(id: 'other-company', projectId: 'c', clientId: 'second', createdAt: date),
    ],
  );
  ProjectStatistic project(String id, int seconds) => ProjectStatistic(projectId: id, projectName: id, colorValue: 0xFFFF00FF, totalSeconds: seconds, revenue: 0, isBillable: true);

  test('aggregates time under main companies and keeps unassigned time', () {
    final projects = [project('a', 100), project('b', 200), project('c', 50), project('unassigned', 25), project('missing', 10)];
    expect(companySeconds(projects, companies), {'first': 300, 'second': 50, null: 35});
    expect(companySeconds([], companies), isEmpty);
  });

  test('assigns stable distinct shades within a company and preserves singleton colors', () {
    final projects = [project('b', 200), project('a', 100), project('c', 50), project('unassigned', 25)];
    final colors = projectCompanyShades(projects, companies);
    expect(colors, projectCompanyShades(projects.reversed, companies));
    expect(colors['a'], isNot(colors['b']));
    for (final id in ['a', 'b']) {
      expect(HSLColor.fromColor(colors[id]!).hue, closeTo(HSLColor.fromColor(firstColor).hue, 1));
    }
    expect(colors['c'], secondColor);
    expect(colors['unassigned'], CompanyDirectory.noCompanyColor);
  });

  test('keeps shade steps distinct for very light and dark company colors', () {
    for (final color in [Colors.black, Colors.white]) {
      final shades = companyShades(color, 5);
      expect(shades.toSet(), hasLength(5));
      expect(shades.map((shade) => shade.toARGB32()), orderedEquals(shades.map((shade) => shade.toARGB32()).toList()..sort()));
    }
  });
}
