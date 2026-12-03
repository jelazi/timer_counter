import 'package:flutter/material.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/project_model.dart';

class MonthlyTargetProjectChips extends StatelessWidget {
  final List<ProjectModel> projects;
  final CompanyDirectory companies;
  final Set<String> selectedProjectIds;
  final ValueChanged<Set<String>> onChanged;

  const MonthlyTargetProjectChips({super.key, required this.projects, required this.companies, required this.selectedProjectIds, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 200),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: projects.map((project) {
            final color = companies.colorOfProject(project.id);
            return FilterChip(
              key: ValueKey(project.id),
              label: Text(project.name),
              selected: selectedProjectIds.contains(project.id),
              selectedColor: color.withValues(alpha: 0.3),
              avatar: CircleAvatar(backgroundColor: color, radius: 6),
              onSelected: (selected) {
                final ids = {...selectedProjectIds};
                if (selected) {
                  ids.add(project.id);
                } else {
                  ids.remove(project.id);
                }
                onChanged(ids);
              },
            );
          }).toList(),
        ),
      ),
    );
  }
}
