import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/services/time_invoice_builder.dart';
import '../../data/models/standalone_invoice_model.dart';
import 'billing_invoice_summary.dart';

typedef InvoiceWizardStoredLines = ({InvoiceLineMode mode, List<InvoiceLineItem> hours, List<InvoiceLineItem> manual});

InvoiceWizardStoredLines restoreInvoiceWizardLines(StandaloneInvoiceModel invoice, List<ProjectBillingLine> projects) {
  if (!invoice.isTimeBased) return (mode: InvoiceLineMode.perProject, hours: [], manual: invoice.lineItems.toList());

  var best = <int>{};
  var bestScore = 0;
  var mode = InvoiceLineMode.perProject;
  for (final candidate in InvoiceLineMode.values) {
    final matches = <int>{};
    var score = 0;
    for (final proposed in TimeInvoiceBuilder.build(projects, candidate)) {
      final unmatched = invoice.lineItems.indexed.where((entry) => !matches.contains(entry.$1));
      final exact = unmatched.where((entry) => entry.$2 == proposed).firstOrNull;
      final match = exact ?? unmatched.where((entry) => entry.$2.description == proposed.description && entry.$2.unit == proposed.unit).firstOrNull;
      if (match == null) continue;
      matches.add(match.$1);
      score += exact == null ? 1 : 2;
    }
    if (score > bestScore) {
      best = matches;
      bestScore = score;
      mode = candidate;
    }
  }

  // Older invoices store the final items without their source or grouping mode.
  if (best.isEmpty) {
    final combined = invoice.lineItems.indexWhere((line) => line.unit == 'ks' && RegExp(r'\([\d.,]+ hod\)$').hasMatch(line.description));
    if (combined >= 0) {
      best.add(combined);
      mode = InvoiceLineMode.single;
    } else {
      best.addAll(invoice.lineItems.indexed.where((entry) => entry.$2.unit == 'hod').map((entry) => entry.$1).take(invoice.sourceProjectIds.length));
    }
  }

  return (
    mode: mode,
    hours: [
      for (final (index, line) in invoice.lineItems.indexed)
        if (best.contains(index)) line,
    ],
    manual: [
      for (final (index, line) in invoice.lineItems.indexed)
        if (!best.contains(index)) line,
    ],
  );
}

class InvoiceWizardLineDialog extends StatefulWidget {
  final InvoiceLineItem? line;

  const InvoiceWizardLineDialog({super.key, this.line});

  @override
  State<InvoiceWizardLineDialog> createState() => _InvoiceWizardLineDialogState();
}

class _InvoiceWizardLineDialogState extends State<InvoiceWizardLineDialog> {
  final _form = GlobalKey<FormState>();
  late InvoiceLineItem _line = widget.line ?? InvoiceLineItem(unit: billingText('piece_unit'));

  double? _parse(String? value) => double.tryParse((value ?? '').trim().replaceAll(',', '.'));

  Widget _numberField(String label, double value, ValueChanged<double> onSaved, {bool discount = false}) {
    return TextFormField(
      decoration: InputDecoration(labelText: billingText(label)),
      initialValue: value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value',
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      validator: (value) {
        final number = _parse(value);
        if (number == null || !number.isFinite || (discount && (number < 0 || number > 100))) return billingText(discount ? 'invalid_discount' : 'invalid_number');
        return null;
      },
      onSaved: (value) => onSaved(_parse(value)!),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(billingText(widget.line == null ? 'add_item' : 'edit_item')),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: _line.description,
                decoration: InputDecoration(labelText: billingText('description')),
                validator: (value) => value == null || value.trim().isEmpty ? billingText('required') : null,
                onSaved: (value) => _line = _line.copyWith(description: value!.trim()),
              ),
              _numberField('quantity', _line.quantity, (value) => _line = _line.copyWith(quantity: value)),
              TextFormField(
                initialValue: _line.unit,
                decoration: InputDecoration(labelText: billingText('unit')),
                onSaved: (value) => _line = _line.copyWith(unit: value!.trim()),
              ),
              _numberField('unit_price', _line.unitPrice, (value) => _line = _line.copyWith(unitPrice: value)),
              _numberField('discount', _line.discountPercent, (value) => _line = _line.copyWith(discountPercent: value), discount: true),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            _form.currentState!.save();
            Navigator.pop(context, _line);
          },
          child: Text(tr('common.save')),
        ),
      ],
    );
  }
}
