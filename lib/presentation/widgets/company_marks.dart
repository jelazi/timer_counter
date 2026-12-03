import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/client_model.dart';
import '../../data/models/project_model.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';

/// The company directory of the current client state; rebuilds the caller when clients or links change.
CompanyDirectory watchCompanies(BuildContext context) {
  final state = context.watch<ClientBloc>().state;
  return state is ClientLoaded ? state.directory : CompanyDirectory.empty;
}

CompanyDirectory readCompanies(BuildContext context) {
  final state = context.read<ClientBloc>().state;
  return state is ClientLoaded ? state.directory : CompanyDirectory.empty;
}

/// Vertical bar in the colour of the company the work belongs to.
class CompanyBar extends StatelessWidget {
  final Color color;
  final double width;
  final double height;

  const CompanyBar({super.key, required this.color, this.width = 4, this.height = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(width / 2)),
    );
  }
}

/// Company name on a tinted pill in the company colour; "no company" in grey when [client] is null.
class CompanyChip extends StatelessWidget {
  final ClientModel? client;
  final Color color;
  final bool dense;

  const CompanyChip({super.key, required this.client, required this.color, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = Color.lerp(color, theme.colorScheme.onSurface, theme.brightness == Brightness.dark ? 0.15 : 0.35)!;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 8, vertical: dense ? 1 : 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        client?.name ?? '—',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (dense ? theme.textTheme.labelSmall : theme.textTheme.labelMedium)?.copyWith(color: textColor, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Small dot in the project's own colour, shown before the project name.
class ProjectDot extends StatelessWidget {
  final ProjectModel? project;
  final double size;

  const ProjectDot({super.key, required this.project, this.size = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: project != null ? Color(project!.colorValue) : CompanyDirectory.noCompanyColor, shape: BoxShape.circle),
    );
  }
}

/// Projects ordered by main company name, projects without a company last, then by project name.
List<ProjectModel> sortProjectsByCompany(Iterable<ProjectModel> projects, CompanyDirectory companies) {
  String key(ProjectModel p) => companies.mainClientOf(p.id)?.name.toLowerCase() ?? '\u{10FFFF}';
  return projects.toList()..sort((a, b) {
    final byCompany = key(a).compareTo(key(b));
    return byCompany != 0 ? byCompany : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}

/// One-line project label: company bar, project dot, project name and the company chip.
class ProjectWithCompanyLabel extends StatelessWidget {
  final ProjectModel project;
  final CompanyDirectory companies;
  final String? trailingText;

  const ProjectWithCompanyLabel({super.key, required this.project, required this.companies, this.trailingText});

  @override
  Widget build(BuildContext context) {
    final client = companies.mainClientOf(project.id);
    final color = companies.colorOfProject(project.id);
    return Row(
      children: [
        CompanyBar(color: color, width: 3, height: 18),
        const SizedBox(width: 8),
        ProjectDot(project: project),
        const SizedBox(width: 6),
        Flexible(child: Text(trailingText == null ? project.name : '${project.name} · $trailingText', overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 8),
        Flexible(
          child: CompanyChip(client: client, color: color, dense: true),
        ),
      ],
    );
  }
}
