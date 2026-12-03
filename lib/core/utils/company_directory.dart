import 'package:flutter/material.dart';

import '../../data/models/client_model.dart';
import '../../data/models/project_client_model.dart';

/// Who each project's work belongs to and which colour marks it.
///
/// A project belongs to its main company: the first one in the project's client order.
/// A company without a chosen colour gets a stable palette colour by creation order, so every device
/// derives the same one without writing anything.
class CompanyDirectory {
  static const palette = <Color>[
    Color(0xFF1E88E5),
    Color(0xFFE53935),
    Color(0xFF43A047),
    Color(0xFFFB8C00),
    Color(0xFF8E24AA),
    Color(0xFF00897B),
    Color(0xFFD81B60),
    Color(0xFF6D4C41),
    Color(0xFF3949AB),
    Color(0xFFC0CA33),
  ];

  static const noCompanyColor = Color(0xFF9E9E9E);

  final Map<String, ClientModel> _clients;
  final Map<String, Color> _colors;
  final Map<String, List<String>> _clientIdsByProject;

  CompanyDirectory._(this._clients, this._colors, this._clientIdsByProject);

  static final empty = CompanyDirectory._(const {}, const {}, const {});

  factory CompanyDirectory(List<ClientModel> clients, List<ProjectClientModel> links) {
    final byId = {for (final c in clients) c.id: c};
    final byProject = <String, List<String>>{};
    for (final link in ProjectClientModel.ordered(links)) {
      if (!byId.containsKey(link.clientId)) continue;
      byProject.putIfAbsent(link.projectId, () => []).add(link.clientId);
    }
    return CompanyDirectory._(byId, resolveColors(clients), byProject);
  }

  /// Chosen colours as they are; the rest take unused palette colours in creation order.
  static Map<String, Color> resolveColors(List<ClientModel> clients) {
    final colors = <String, Color>{};
    final used = <int>{};
    for (final c in clients) {
      if (c.colorValue != null) {
        colors[c.id] = Color(c.colorValue!);
        used.add(c.colorValue!);
      }
    }
    final unset = clients.where((c) => c.colorValue == null).toList()
      ..sort((a, b) {
        final byDate = a.createdAt.compareTo(b.createdAt);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    var cursor = 0;
    for (final c in unset) {
      colors[c.id] = _nextFree(used, cursor);
      used.add(colors[c.id]!.toARGB32());
      cursor++;
    }
    return colors;
  }

  /// A palette colour no company uses yet, for a newly created company.
  static Color suggestColor(List<ClientModel> clients) {
    final used = resolveColors(clients).values.map((c) => c.toARGB32()).toSet();
    return _nextFree(used, 0);
  }

  static Color _nextFree(Set<int> used, int cursor) {
    for (final color in palette) {
      if (!used.contains(color.toARGB32())) return color;
    }
    return palette[cursor % palette.length];
  }

  ClientModel? clientById(String clientId) => _clients[clientId];

  ClientModel? mainClientOf(String projectId) {
    final ids = _clientIdsByProject[projectId];
    return ids == null || ids.isEmpty ? null : _clients[ids.first];
  }

  List<ClientModel> clientsOf(String projectId) => [for (final id in _clientIdsByProject[projectId] ?? const <String>[]) _clients[id]!];

  /// Projects whose main company is [clientId].
  Set<String> projectIdsOfClient(String clientId) => {
    for (final entry in _clientIdsByProject.entries)
      if (entry.value.isNotEmpty && entry.value.first == clientId) entry.key,
  };

  Color colorOfClient(String? clientId) => clientId == null ? noCompanyColor : _colors[clientId] ?? noCompanyColor;

  /// The colour that marks work on [projectId]: its main company's, grey without one.
  Color colorOfProject(String projectId) => colorOfClient(mainClientOf(projectId)?.id);
}
