import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../core/utils/json_utils.dart';

part 'monthly_hours_target_model.g.dart';

/// What a monthly target counts: all projects of one company, one project, or a hand-picked group.
enum MonthlyTargetKind {
  custom,
  company,
  project;

  static MonthlyTargetKind parse(Object? value) => values.firstWhere((k) => k.name == value, orElse: () => custom);
}

@HiveType(typeId: 6)
class MonthlyHoursTargetModel extends Equatable {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final double targetHours;

  @HiveField(3)
  final List<String> projectIds;

  @HiveField(4)
  final DateTime createdAt;

  /// [MonthlyTargetKind.name]; stored as text so an unknown future kind reads as custom.
  @HiveField(5)
  final String kindName;

  /// The company of a company target.
  @HiveField(6)
  final String? clientId;

  const MonthlyHoursTargetModel({
    required this.id,
    required this.name,
    required this.targetHours,
    required this.projectIds,
    required this.createdAt,
    this.kindName = 'custom',
    this.clientId,
  });

  MonthlyTargetKind get kind => MonthlyTargetKind.parse(kindName);

  MonthlyHoursTargetModel copyWith({String? id, String? name, double? targetHours, List<String>? projectIds, DateTime? createdAt, MonthlyTargetKind? kind, String? clientId}) {
    return MonthlyHoursTargetModel(
      id: id ?? this.id,
      name: name ?? this.name,
      targetHours: targetHours ?? this.targetHours,
      projectIds: projectIds ?? this.projectIds,
      createdAt: createdAt ?? this.createdAt,
      kindName: kind?.name ?? kindName,
      clientId: clientId ?? this.clientId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'targetHours': targetHours,
    'projectIds': projectIds,
    'createdAt': createdAt.toIso8601String(),
    'kind': kindName,
    if (clientId != null) 'clientId': clientId,
  };

  factory MonthlyHoursTargetModel.fromJson(Map<String, dynamic> json) => MonthlyHoursTargetModel(
    id: parseString(json['id']),
    name: parseString(json['name']),
    targetHours: parseDouble(json['targetHours']),
    projectIds: parseStringList(json['projectIds']),
    createdAt: parseDate(json['createdAt']),
    kindName: MonthlyTargetKind.parse(json['kind']).name,
    clientId: json['clientId'] == null || parseString(json['clientId']).isEmpty ? null : parseString(json['clientId']),
  );

  @override
  List<Object?> get props => [id, name, targetHours, projectIds, createdAt, kindName, clientId];
}
