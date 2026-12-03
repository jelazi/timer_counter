// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'report_template_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ReportTemplateModelAdapter extends TypeAdapter<ReportTemplateModel> {
  @override
  final typeId = 12;

  @override
  ReportTemplateModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read()};
    return ReportTemplateModel(
      id: fields[0] as String,
      name: fields[1] as String,
      typeName: fields[2] as String,
      filenamePattern: fields[3] as String,
      showAmounts: fields[4] == null ? false : fields[4] as bool,
      showNotes: fields[5] == null ? false : fields[5] as bool,
      showRates: fields[6] == null ? false : fields[6] as bool,
      mergeRules: fields[7] == null ? const {} : (fields[7] as Map).cast<String, String>(),
      isArchived: fields[8] == null ? false : fields[8] as bool,
      createdAt: fields[9] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, ReportTemplateModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.typeName)
      ..writeByte(3)
      ..write(obj.filenamePattern)
      ..writeByte(4)
      ..write(obj.showAmounts)
      ..writeByte(5)
      ..write(obj.showNotes)
      ..writeByte(6)
      ..write(obj.showRates)
      ..writeByte(7)
      ..write(obj.mergeRules)
      ..writeByte(8)
      ..write(obj.isArchived)
      ..writeByte(9)
      ..write(obj.createdAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) => identical(this, other) || other is ReportTemplateModelAdapter && runtimeType == other.runtimeType && typeId == other.typeId;
}
