import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../core/utils/json_utils.dart';

part 'report_template_model.g.dart';

enum ReportType {
  /// Days × tasks table of the period (the original monthly report).
  dailyDetail,

  /// Hours per task over the period.
  taskSummary,

  /// Hours and amounts per project over the period.
  projectSummary,

  /// [dailyDetail] with tasks renamed by the template's merge rules (the original "režijní" report).
  mergedTasks,

  /// Every entry of the period as a CSV table.
  csvTable;

  static ReportType parse(Object? value) => values.firstWhere((t) => t.name == value, orElse: () => dailyDetail);

  bool get isCsv => this == csvTable;
}

/// A saved report recipe: which report, how its file is named and what it shows.
@HiveType(typeId: 12)
class ReportTemplateModel extends Equatable {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  /// [ReportType.name]; an unknown type reads as [ReportType.dailyDetail].
  @HiveField(2)
  final String typeName;

  /// File name without extension; `{month}`, `{year}` and `{firma}` are filled in.
  @HiveField(3)
  final String filenamePattern;

  @HiveField(4)
  final bool showAmounts;

  @HiveField(5)
  final bool showNotes;

  @HiveField(6)
  final bool showRates;

  /// Task name → name it is reported under (only [ReportType.mergedTasks]).
  @HiveField(7)
  final Map<String, String> mergeRules;

  @HiveField(8)
  final bool isArchived;

  @HiveField(9)
  final DateTime createdAt;

  const ReportTemplateModel({
    required this.id,
    required this.name,
    required this.typeName,
    required this.filenamePattern,
    this.showAmounts = false,
    this.showNotes = false,
    this.showRates = false,
    this.mergeRules = const {},
    this.isArchived = false,
    required this.createdAt,
  });

  ReportType get type => ReportType.parse(typeName);

  ReportTemplateModel copyWith({
    String? name,
    ReportType? type,
    String? filenamePattern,
    bool? showAmounts,
    bool? showNotes,
    bool? showRates,
    Map<String, String>? mergeRules,
    bool? isArchived,
  }) => ReportTemplateModel(
    id: id,
    name: name ?? this.name,
    typeName: type?.name ?? typeName,
    filenamePattern: filenamePattern ?? this.filenamePattern,
    showAmounts: showAmounts ?? this.showAmounts,
    showNotes: showNotes ?? this.showNotes,
    showRates: showRates ?? this.showRates,
    mergeRules: mergeRules ?? this.mergeRules,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': typeName,
    'filenamePattern': filenamePattern,
    'showAmounts': showAmounts,
    'showNotes': showNotes,
    'showRates': showRates,
    'mergeRules': mergeRules,
    'isArchived': isArchived,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ReportTemplateModel.fromJson(Map<String, dynamic> json) => ReportTemplateModel(
    id: parseString(json['id']),
    name: parseString(json['name']),
    typeName: ReportType.parse(json['type']).name,
    filenamePattern: parseString(json['filenamePattern']),
    showAmounts: parseBool(json['showAmounts']),
    showNotes: parseBool(json['showNotes']),
    showRates: parseBool(json['showRates']),
    mergeRules: parseMap(json['mergeRules']).map((k, v) => MapEntry(k, parseString(v))),
    isArchived: parseBool(json['isArchived']),
    createdAt: parseDate(json['createdAt']),
  );

  @override
  List<Object?> get props => [id, name, typeName, filenamePattern, showAmounts, showNotes, showRates, mergeRules, isArchived, createdAt];
}
