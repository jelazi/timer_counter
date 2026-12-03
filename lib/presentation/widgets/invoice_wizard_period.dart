import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'billing_invoice_summary.dart';

DateTimeRange invoiceMonth(DateTime month) => DateTimeRange(start: DateTime(month.year, month.month), end: DateTime(month.year, month.month + 1, 0));

class InvoiceWizardPeriod extends StatelessWidget {
  final DateTimeRange period;
  final ValueChanged<DateTimeRange> onChanged;

  const InvoiceWizardPeriod({super.key, required this.period, required this.onChanged});

  Future<void> _pickMonth(BuildContext context) async {
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthDialog(month: period.start),
    );
    if (context.mounted && selected != null) onChanged(invoiceMonth(selected));
  }

  Future<void> _pickRange(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(math.min(1900, period.start.year)),
      lastDate: DateTime(math.max(2100, period.end.year), 12, 31),
      initialDateRange: period,
      helpText: billingText('custom_period'),
    );
    if (context.mounted && range != null) onChanged(range);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(billingPeriod(context, period.start, period.end), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(onPressed: () => _pickMonth(context), icon: const Icon(Icons.calendar_month_outlined), label: Text(billingText('select_month'))),
            OutlinedButton.icon(onPressed: () => _pickRange(context), icon: const Icon(Icons.date_range_outlined), label: Text(billingText('custom_period'))),
          ],
        ),
      ],
    );
  }
}

class _MonthDialog extends StatefulWidget {
  final DateTime month;

  const _MonthDialog({required this.month});

  @override
  State<_MonthDialog> createState() => _MonthDialogState();
}

class _MonthDialogState extends State<_MonthDialog> {
  late int _month = widget.month.month;
  late int _year = widget.month.year;

  @override
  Widget build(BuildContext context) {
    final monthFormat = DateFormat.LLLL(context.locale.languageCode);
    return AlertDialog(
      title: Text(billingText('select_month')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _month,
            isExpanded: true,
            decoration: InputDecoration(labelText: billingText('month')),
            items: [for (var month = 1; month <= 12; month++) DropdownMenuItem(value: month, child: Text(monthFormat.format(DateTime(_year, month))))],
            onChanged: (month) => setState(() => _month = month!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _year,
            decoration: InputDecoration(labelText: billingText('year')),
            items: [for (var year = math.max(2100, widget.month.year); year >= math.min(1900, widget.month.year); year--) DropdownMenuItem(value: year, child: Text('$year'))],
            onChanged: (year) => setState(() => _year = year!),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, DateTime(_year, _month)), child: Text(tr('common.ok'))),
      ],
    );
  }
}
