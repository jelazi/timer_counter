import 'package:flutter/material.dart';

import '../../core/services/monthly_target_scope.dart';
import '../../core/utils/company_directory.dart';
import '../../data/models/monthly_hours_target_model.dart';
import '../../data/models/project_model.dart';
import 'company_marks.dart';

class MonthlyTargetMark extends StatelessWidget {
  final MonthlyHoursTargetModel target;
  final CompanyDirectory companies;
  final ProjectModel? Function(String) projectOf;

  const MonthlyTargetMark({super.key, required this.target, required this.companies, required this.projectOf});

  @override
  Widget build(BuildContext context) {
    final projectId = target.kind == MonthlyTargetKind.project ? targetProjectIds(target, companies).firstOrNull : null;
    final color = switch (target.kind) {
      MonthlyTargetKind.company => companies.colorOfClient(target.clientId),
      MonthlyTargetKind.project => projectId == null ? CompanyDirectory.noCompanyColor : companies.colorOfProject(projectId),
      MonthlyTargetKind.custom => CompanyDirectory.noCompanyColor,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CompanyBar(color: color, height: 16),
        if (target.kind == MonthlyTargetKind.project) ...[const SizedBox(width: 4), ProjectDot(project: projectId == null ? null : projectOf(projectId))],
      ],
    );
  }
}
