import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/client_model.dart';
import '../../data/models/report_template_model.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_state.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';
import 'report_template_picker.dart';

/// Create or edit a client. Returns the saved [ClientModel], or null when cancelled.
class ClientFormDialog extends StatefulWidget {
  final ClientModel? client;
  final Color initialColor;
  final List<ReportTemplateModel> activeTemplates;

  const ClientFormDialog({super.key, this.client, required this.initialColor, this.activeTemplates = const []});

  static Future<ClientModel?> show(BuildContext context, {ClientModel? client}) {
    final clientState = context.read<ClientBloc>().state;
    final initialColor = switch (clientState) {
      ClientLoaded(:final directory) when client != null => directory.colorOfClient(client.id),
      ClientLoaded(:final clients) => CompanyDirectory.suggestColor(clients),
      _ => CompanyDirectory.palette.first,
    };
    final billingState = context.read<BillingBloc>().state;
    final activeTemplates = billingState is BillingLoaded ? billingState.activeTemplates : const <ReportTemplateModel>[];
    return showDialog<ClientModel>(
      context: context,
      builder: (_) => ClientFormDialog(client: client, initialColor: initialColor, activeTemplates: activeTemplates),
    );
  }

  @override
  State<ClientFormDialog> createState() => _ClientFormDialogState();
}

class _ClientFormDialogState extends State<ClientFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _ico;
  late final TextEditingController _dic;
  late final TextEditingController _address1;
  late final TextEditingController _address2;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _notes;
  late Color _color;
  late final Set<String> _defaultTemplateIds;

  @override
  void initState() {
    super.initState();
    final c = widget.client;
    _color = widget.initialColor;
    _defaultTemplateIds = c?.defaultTemplateIds.toSet() ?? {};
    _name = TextEditingController(text: c?.name ?? '');
    _ico = TextEditingController(text: c?.ico ?? '');
    _dic = TextEditingController(text: c?.dic ?? '');
    _address1 = TextEditingController(text: c?.addressLine1 ?? '');
    _address2 = TextEditingController(text: c?.addressLine2 ?? '');
    _email = TextEditingController(text: c?.email ?? '');
    _phone = TextEditingController(text: c?.phone ?? '');
    _notes = TextEditingController(text: c?.notes ?? '');
  }

  @override
  void dispose() {
    for (final c in [_name, _ico, _dic, _address1, _address2, _email, _phone, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final base = widget.client ?? ClientModel(id: const Uuid().v4(), name: '', createdAt: DateTime.now());
    Navigator.pop(
      context,
      base.copyWith(
        name: _name.text.trim(),
        ico: _ico.text.trim(),
        dic: _dic.text.trim(),
        addressLine1: _address1.text.trim(),
        addressLine2: _address2.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        notes: _notes.text.trim(),
        colorValue: _color.toARGB32(),
        defaultTemplateIds: _defaultTemplateIds.toList(),
      ),
    );
  }

  Widget _field(TextEditingController controller, String labelKey, {bool required = false, int maxLines = 1}) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: tr(labelKey)),
      validator: required ? (v) => (v == null || v.trim().isEmpty) ? tr('clients.name_required') : null : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 10);
    return AlertDialog(
      title: Text(tr(widget.client == null ? 'clients.add' : 'clients.edit')),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(_name, 'clients.name', required: true),
                gap,
                Row(
                  children: [
                    Expanded(child: _field(_ico, 'clients.ico')),
                    const SizedBox(width: 10),
                    Expanded(child: _field(_dic, 'clients.dic')),
                  ],
                ),
                gap,
                _field(_address1, 'clients.address1'),
                gap,
                _field(_address2, 'clients.address2'),
                gap,
                Row(
                  children: [
                    Expanded(child: _field(_email, 'clients.email')),
                    const SizedBox(width: 10),
                    Expanded(child: _field(_phone, 'clients.phone')),
                  ],
                ),
                gap,
                _field(_notes, 'clients.notes', maxLines: 3),
                const SizedBox(height: 16),
                _ColorPicker(selected: _color, onChanged: (c) => setState(() => _color = c)),
                const SizedBox(height: 16),
                ReportTemplatePicker(
                  label: tr('clients.default_report_attachments'),
                  templates: widget.activeTemplates,
                  selectedIds: _defaultTemplateIds,
                  onChanged: (id, selected) => setState(() {
                    if (selected) {
                      _defaultTemplateIds.add(id);
                    } else {
                      _defaultTemplateIds.remove(id);
                    }
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: _save, child: Text(tr('common.save'))),
      ],
    );
  }
}

class _ColorPicker extends StatelessWidget {
  final Color selected;
  final ValueChanged<Color> onChanged;

  const _ColorPicker({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('clients.color'), style: theme.textTheme.labelLarge),
        const SizedBox(height: 2),
        Text(tr('clients.color_hint'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final color in CompanyDirectory.palette)
              InkWell(
                key: ValueKey('client-color-${color.toARGB32()}'),
                onTap: () => onChanged(color),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: selected.toARGB32() == color.toARGB32() ? theme.colorScheme.onSurface : Colors.transparent, width: 3),
                  ),
                  child: selected.toARGB32() == color.toARGB32() ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
