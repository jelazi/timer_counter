import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../core/utils/json_utils.dart';

part 'invoice_version_model.g.dart';

/// One immutable archived state of an issued invoice, with the PDFs rendered for it.
@HiveType(typeId: 11)
class InvoiceVersionModel extends Equatable {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String invoiceId;

  @HiveField(2)
  final int version;

  @HiveField(3)
  final DateTime createdAt;

  /// What changed, as the user wrote it; empty for the first version.
  @HiveField(4)
  final String note;

  /// The invoice exactly as it was saved ([StandaloneInvoiceModel.toJson]).
  @HiveField(5)
  final Map<String, dynamic> invoiceJson;

  /// File names of the rendered PDFs/CSVs; the invoice PDF first.
  @HiveField(6)
  final List<String> fileNames;

  /// Folder on this device holding the files; empty when they exist only on the server.
  @HiveField(7)
  final String localDir;

  const InvoiceVersionModel({
    required this.id,
    required this.invoiceId,
    required this.version,
    required this.createdAt,
    this.note = '',
    this.invoiceJson = const {},
    this.fileNames = const [],
    this.localDir = '',
  });

  InvoiceVersionModel copyWith({String? localDir}) => InvoiceVersionModel(
    id: id,
    invoiceId: invoiceId,
    version: version,
    createdAt: createdAt,
    note: note,
    invoiceJson: invoiceJson,
    fileNames: fileNames,
    localDir: localDir ?? this.localDir,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'invoiceId': invoiceId,
    'version': version,
    'createdAt': createdAt.toIso8601String(),
    'note': note,
    'invoiceJson': invoiceJson,
    'fileNames': fileNames,
    'localDir': localDir,
  };

  factory InvoiceVersionModel.fromJson(Map<String, dynamic> json) => InvoiceVersionModel(
    id: parseString(json['id']),
    invoiceId: parseString(json['invoiceId']),
    version: parseInt(json['version']),
    createdAt: parseDate(json['createdAt']),
    note: parseString(json['note']),
    invoiceJson: parseMap(json['invoiceJson']),
    fileNames: parseStringList(json['fileNames']),
    localDir: parseString(json['localDir']),
  );

  @override
  List<Object?> get props => [id, invoiceId, version, createdAt, note, invoiceJson, fileNames, localDir];
}
