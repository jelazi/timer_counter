// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoice_version_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class InvoiceVersionModelAdapter extends TypeAdapter<InvoiceVersionModel> {
  @override
  final typeId = 11;

  @override
  InvoiceVersionModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read()};
    return InvoiceVersionModel(
      id: fields[0] as String,
      invoiceId: fields[1] as String,
      version: (fields[2] as num).toInt(),
      createdAt: fields[3] as DateTime,
      note: fields[4] == null ? '' : fields[4] as String,
      invoiceJson: fields[5] == null ? const {} : (fields[5] as Map).cast<String, dynamic>(),
      fileNames: fields[6] == null ? const [] : (fields[6] as List).cast<String>(),
      localDir: fields[7] == null ? '' : fields[7] as String,
    );
  }

  @override
  void write(BinaryWriter writer, InvoiceVersionModel obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.invoiceId)
      ..writeByte(2)
      ..write(obj.version)
      ..writeByte(3)
      ..write(obj.createdAt)
      ..writeByte(4)
      ..write(obj.note)
      ..writeByte(5)
      ..write(obj.invoiceJson)
      ..writeByte(6)
      ..write(obj.fileNames)
      ..writeByte(7)
      ..write(obj.localDir);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) => identical(this, other) || other is InvoiceVersionModelAdapter && runtimeType == other.runtimeType && typeId == other.typeId;
}
