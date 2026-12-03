import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/services/monthly_target_calculator.dart';
import 'package:timer_counter/core/services/monthly_target_scope.dart';
import 'package:timer_counter/core/utils/company_directory.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/monthly_hours_target_model.dart';
import 'package:timer_counter/data/models/project_client_model.dart';
import 'package:timer_counter/data/models/project_model.dart';

void main() {
  final created = DateTime(2026, 1, 1);
  ProjectModel project(String id, {bool archived = false}) => ProjectModel(id: id, name: id, colorValue: 0, isArchived: archived, createdAt: created);
  ProjectClientModel link(String projectId, String clientId, {int position = 0}) =>
      ProjectClientModel(id: '$projectId-$clientId', projectId: projectId, clientId: clientId, position: position, createdAt: created);
  MonthlyHoursTargetModel target(String id, List<String> projectIds, {MonthlyTargetKind kind = MonthlyTargetKind.custom, String? clientId}) =>
      MonthlyHoursTargetModel(id: id, name: id, targetHours: 100, projectIds: projectIds, createdAt: created, kindName: kind.name, clientId: clientId);

  final companies = CompanyDirectory(
    [ClientModel(id: 'medutech', name: 'Medutech', createdAt: created), ClientModel(id: 'skolka', name: 'Školka', createdAt: created)],
    [
      link('artemis', 'medutech'),
      link('ostatni', 'medutech'),
      link('stary', 'medutech'),
      link('web', 'skolka'),
      link('sdileny', 'skolka'),
      link('sdileny', 'medutech', position: 1),
    ],
  );
  final projects = [project('artemis'), project('ostatni'), project('stary', archived: true), project('web'), project('sdileny'), project('bez-firmy')];

  group('which projects a target counts', () {
    test('a company target counts every project whose main company it is, archived ones included', () {
      expect(targetProjectIds(target('t', const [], kind: MonthlyTargetKind.company, clientId: 'medutech'), companies), {'artemis', 'ostatni', 'stary'});
    });

    test('a project that only lists the company second does not count for it', () {
      expect(targetProjectIds(target('t', const [], kind: MonthlyTargetKind.company, clientId: 'medutech'), companies), isNot(contains('sdileny')));
    });

    test('a project target counts its one project, a custom group its list', () {
      expect(targetProjectIds(target('t', const ['web', 'artemis'], kind: MonthlyTargetKind.project), companies), {'web'});
      expect(targetProjectIds(target('t', const ['web', 'artemis']), companies), {'web', 'artemis'});
    });

    test('a company target without a company counts nothing', () {
      expect(targetProjectIds(target('t', const ['web'], kind: MonthlyTargetKind.company), companies), isEmpty);
    });
  });

  group('converting the old project-group targets', () {
    test('one project becomes a project target', () {
      final changed = migrateTargetKinds(
        [
          target('t', const ['web']),
        ],
        companies,
        projects,
      );

      expect(changed.single.kind, MonthlyTargetKind.project);
      expect(changed.single.projectIds, ['web']);
    });

    test("all of a company's active projects become a company target", () {
      final changed = migrateTargetKinds(
        [
          target('t', const ['artemis', 'ostatni']),
        ],
        companies,
        projects,
      );

      expect(changed.single.kind, MonthlyTargetKind.company);
      expect(changed.single.clientId, 'medutech');
    });

    test('a group missing one of the company projects, mixing companies, or without a company stays custom', () {
      final changed = migrateTargetKinds(
        [
          target('part', const ['web', 'artemis', 'ostatni']),
          target('mixed', const ['artemis', 'web']),
          target('none', const ['bez-firmy', 'artemis']),
          target('missing', const ['artemis', 'stary']),
        ],
        companies,
        projects,
      );

      expect(changed, isEmpty);
    });

    test('targets that already have a kind are left alone', () {
      expect(
        migrateTargetKinds(
          [
            target('t', const ['web'], kind: MonthlyTargetKind.project),
          ],
          companies,
          projects,
        ),
        isEmpty,
      );
    });
  });

  test('kind and company survive JSON (backups, snapshots); an unknown kind reads as custom', () {
    final company = target('t', const [], kind: MonthlyTargetKind.company, clientId: 'medutech');

    expect(MonthlyHoursTargetModel.fromJson(company.toJson()), company);
    expect(MonthlyHoursTargetModel.fromJson({...company.toJson(), 'kind': 'future'}).kind, MonthlyTargetKind.custom);
    expect(
      MonthlyHoursTargetModel.fromJson({
        'id': 'old',
        'name': 'old',
        'targetHours': 10,
        'projectIds': ['a'],
        'createdAt': '2026-01-01',
      }).kind,
      MonthlyTargetKind.custom,
    );
  });

  group('combined daily need', () {
    MonthlyTargetProgress progress(MonthlyHoursTargetModel t, double needPerDay) =>
        MonthlyTargetProgress(target: t, targetHours: needPerDay * 10, workedHours: 0, remainingWorkDays: 10);

    test('separate targets add up', () {
      final need = combinedDailyNeed([
        progress(target('a', const ['web'], kind: MonthlyTargetKind.project), 2),
        progress(target('b', const ['artemis']), 3),
      ], companies);

      expect(need, 5);
    });

    test('a company target and one of its projects are not summed', () {
      final need = combinedDailyNeed([
        progress(target('a', const [], kind: MonthlyTargetKind.company, clientId: 'medutech'), 6),
        progress(target('b', const ['artemis'], kind: MonthlyTargetKind.project), 2),
      ], companies);

      expect(need, isNull);
    });
  });
}
