import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/utils/company_directory.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/project_client_model.dart';

void main() {
  ClientModel client(String id, {int? color, DateTime? at}) => ClientModel(id: id, name: id, createdAt: at ?? DateTime(2026, 1, 1), colorValue: color);

  ProjectClientModel link(String projectId, String clientId, {int position = 0, DateTime? at}) =>
      ProjectClientModel(id: '$projectId-$clientId', projectId: projectId, clientId: clientId, position: position, createdAt: at ?? DateTime(2026, 1, 1));

  group('work belongs to the main company', () {
    test('the first company in the project order owns the project and gives it its colour', () {
      final companies = CompanyDirectory(
        [client('medutech', color: 0xFF1E88E5), client('skolka', color: 0xFFE53935)],
        [link('artemis', 'skolka', position: 1), link('artemis', 'medutech', position: 0)],
      );

      expect(companies.mainClientOf('artemis')?.id, 'medutech');
      expect(companies.clientsOf('artemis').map((c) => c.id), ['medutech', 'skolka']);
      expect(companies.colorOfProject('artemis'), const Color(0xFF1E88E5));
    });

    test('a project without a company, or linked only to a deleted one, is grey', () {
      final companies = CompanyDirectory([client('medutech')], [link('ghost', 'deleted')]);

      expect(companies.mainClientOf('solo'), isNull);
      expect(companies.mainClientOf('ghost'), isNull);
      expect(companies.colorOfProject('solo'), CompanyDirectory.noCompanyColor);
      expect(companies.colorOfProject('ghost'), CompanyDirectory.noCompanyColor);
    });
  });

  group('company colours', () {
    test('companies without a chosen colour take unused palette colours in creation order', () {
      final first = CompanyDirectory.palette[0];
      final colors = CompanyDirectory.resolveColors([
        client('newer', at: DateTime(2026, 6, 1)),
        client('chosen', color: first.toARGB32()),
        client('older', at: DateTime(2026, 1, 1)),
      ]);

      expect(colors['chosen'], first);
      expect(colors['older'], CompanyDirectory.palette[1]);
      expect(colors['newer'], CompanyDirectory.palette[2]);
    });

    test('the derived colours do not depend on the order the clients come in', () {
      final a = client('a', at: DateTime(2026, 1, 1));
      final b = client('b', at: DateTime(2026, 2, 1));

      expect(CompanyDirectory.resolveColors([a, b]), CompanyDirectory.resolveColors([b, a]));
    });

    test('a new company is offered a colour nobody uses yet', () {
      final clients = [client('a', color: CompanyDirectory.palette[0].toARGB32()), client('b')];

      expect(CompanyDirectory.suggestColor(clients), CompanyDirectory.palette[2]);
    });

    test('with every palette colour taken the suggestion still returns a palette colour', () {
      final clients = [for (final c in CompanyDirectory.palette) client('${c.toARGB32()}', color: c.toARGB32())];

      expect(CompanyDirectory.palette, contains(CompanyDirectory.suggestColor(clients)));
    });
  });
}
