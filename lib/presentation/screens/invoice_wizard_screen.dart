import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/billing_defaults.dart';
import '../../core/services/pdf_report_service.dart';
import '../../core/services/time_invoice_builder.dart';
import '../../core/utils/company_directory.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/client_model.dart';
import '../../data/models/invoice_settings.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import '../../data/repositories/project_client_repository.dart';
import '../../data/repositories/project_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/repositories/time_entry_repository.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_event.dart';
import '../blocs/billing/billing_state.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';
import '../widgets/billing_files.dart';
import '../widgets/billing_invoice_summary.dart';
import '../widgets/company_marks.dart';
import '../widgets/invoice_wizard_lines.dart';
import '../widgets/invoice_wizard_period.dart';
import '../widgets/invoice_wizard_projects.dart';
import '../widgets/report_template_picker.dart';

enum _Step { company, period, projects, details, attachments, preview }

enum _DateField {
  issue('issue_date'),
  due('due_date'),
  tax('tax_date');

  final String label;
  const _DateField(this.label);
}

class InvoiceWizardScreen extends StatefulWidget {
  final StandaloneInvoiceModel? existingInvoice;

  const InvoiceWizardScreen({super.key, this.existingInvoice});

  @override
  State<InvoiceWizardScreen> createState() => _InvoiceWizardScreenState();
}

class _InvoiceWizardScreenState extends State<InvoiceWizardScreen> {
  late final _projects = context.read<ProjectRepository>();
  late final _links = context.read<ProjectClientRepository>();
  late final _pdf = PdfReportService(timeEntryRepo: context.read<TimeEntryRepository>(), projectRepo: _projects, taskRepo: context.read<TaskRepository>());
  late final _today = DateUtils.dateOnly(DateTime.now());

  late StandaloneInvoiceModel _draft;
  late DateTimeRange _period;
  late Set<String> _projectIds;
  late Set<String> _templateIds;
  List<InvoiceLineItem> _hourLines = [];
  List<InvoiceLineItem> _manualLines = [];
  InvoiceLineMode _mode = InvoiceLineMode.perProject;
  _Step _step = _Step.company;
  bool _manualOnly = false;
  bool _unlockDates = false;
  bool _dueDateEdited = false;
  bool _saving = false;
  int _dueDays = 14;
  String _versionNote = '';

  bool get _canEdit => widget.existingInvoice == null ? canCreateInvoice(context) : PlatformUtils.isDesktop && !widget.existingInvoice!.isCancelled;
  bool get _correction => widget.existingInvoice?.isIssued == true;
  List<_Step> get _steps => [
    for (final step in _Step.values)
      if (step != _Step.projects || !_manualOnly) step,
  ];

  @override
  void initState() {
    super.initState();
    final invoice = widget.existingInvoice;
    _period = invoice == null ? invoiceMonth(DateTime(_today.year, _today.month - 1)) : _periodOf(invoice);
    _draft =
        invoice ??
        StandaloneInvoiceModel(
          id: const Uuid().v4(),
          invoiceNumber: 0,
          issueDate: _today,
          dueDate: _plusDays(_today, _dueDays),
          taxDate: _period.end,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          statusName: InvoiceStatus.draft.name,
        );
    _projectIds = _draft.sourceProjectIds.toSet();
    _templateIds = _draft.attachmentTemplateIds.toSet();
    if (invoice != null) {
      final stored = _restoreLines(invoice);
      _mode = stored.mode;
      _hourLines = stored.hours;
      _manualLines = stored.manual;
      _manualOnly = !invoice.isTimeBased;
      _dueDateEdited = true;
    }
  }

  static DateTimeRange _periodOf(StandaloneInvoiceModel invoice) {
    final fallback = invoiceMonth(invoice.taxDate);
    return DateTimeRange(start: DateUtils.dateOnly(invoice.periodStart ?? fallback.start), end: DateUtils.dateOnly(invoice.periodEnd ?? fallback.end));
  }

  static DateTime _plusDays(DateTime date, int days) => DateTime(date.year, date.month, date.day + days);

  static DateTime _endOfDay(DateTime date) => DateTime(date.year, date.month, date.day, 23, 59, 59);

  double _hours(String id, DateTimeRange period) => _pdf.getInvoiceTotals(period.start, _endOfDay(period.end), projectIds: [id]).totalHours;

  List<ProjectBillingLine> _projectLines(Iterable<String> ids, DateTimeRange period, String? clientId) => ids.map((id) {
    final project = _projects.getById(id);
    return ProjectBillingLine(
      projectId: id,
      projectName: project?.name ?? id,
      hours: _hours(id, period),
      hourlyRate: project?.hourlyRate ?? 0,
      description: clientId == null ? '' : _links.find(id, clientId)?.serviceDescription ?? '',
    );
  }).toList();

  InvoiceWizardStoredLines _restoreLines(StandaloneInvoiceModel invoice) =>
      restoreInvoiceWizardLines(invoice, invoice.isTimeBased ? _projectLines(invoice.sourceProjectIds, _periodOf(invoice), invoice.clientId) : const []);

  void _refreshHours() {
    _hourLines = _manualOnly ? [] : TimeInvoiceBuilder.build(_projectLines(_projectIds, _period, _draft.clientId), _mode);
  }

  void _selectCompany(ClientModel company, BillingLoaded state) {
    if (_draft.clientId == company.id) return;
    final defaults = invoiceDefaultsFor(company, state.invoices, _today);
    final profile = context.read<SettingsRepository>().getEffectiveSupplierProfile();
    final previous = defaults.previous;
    final activeIds = state.activeTemplates.map((template) => template.id).toSet();
    setState(() {
      _period = DateTimeRange(start: defaults.periodStart, end: DateUtils.dateOnly(defaults.periodEnd));
      _projectIds = defaults.projectIds.toSet();
      _templateIds = defaults.attachmentTemplateIds.where(activeIds.contains).toSet();
      _mode = previous == null ? InvoiceLineMode.perProject : _restoreLines(previous).mode;
      _dueDays = defaults.dueDays;
      _dueDateEdited = false;
      _draft = _draft.copyWith(
        clientId: company.id,
        customerJson: company.toInvoiceParty().toJson(),
        supplierJson: profile.party.toJson(),
        periodStart: _period.start,
        periodEnd: _endOfDay(_period.end),
        issueDate: _today,
        dueDate: _plusDays(_today, _dueDays),
        taxDate: _period.end,
        bankName: previous?.bankName ?? profile.bankName,
        bankCode: previous?.bankCode ?? profile.bankCode,
        swift: previous?.swift ?? profile.swift,
        accountNumber: previous?.accountNumber ?? profile.accountNumber,
        iban: previous?.iban ?? profile.iban,
        issuerName: previous?.issuerName ?? profile.issuerName,
        issuerEmail: previous?.issuerEmail ?? profile.issuerEmail,
        notes: previous?.notes ?? '',
      );
      _refreshHours();
    });
  }

  void _setPeriod(DateTimeRange period) {
    if (period == _period) return;
    setState(() {
      _period = period;
      _draft = _draft.copyWith(periodStart: period.start, periodEnd: _endOfDay(period.end), taxDate: _correction ? null : period.end);
      _refreshHours();
    });
  }

  void _setProject(String id, bool selected) {
    setState(() {
      if (selected) {
        _projectIds.add(id);
      } else {
        _projectIds.remove(id);
      }
      _refreshHours();
    });
  }

  StandaloneInvoiceModel get _invoice {
    final hours = _manualOnly ? const <InvoiceLineItem>[] : _hourLines;
    return _draft.copyWith(
      sourceProjectIds: _manualOnly && _templateIds.isEmpty ? const [] : _projectIds.toList(),
      attachmentTemplateIds: _templateIds.toList(),
      lineItems: [...hours, ..._manualLines],
      invoiceType: hours.isEmpty ? 'standalone' : 'time_based',
      updatedAt: DateTime.now(),
    );
  }

  Future<void> _pickDate(_DateField field, DateTime date) async {
    final lockedYear = _correction && field == _DateField.issue ? widget.existingInvoice!.issueDate.year : null;
    final selected = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(lockedYear ?? math.min(1900, date.year)),
      lastDate: DateTime(lockedYear ?? math.max(2100, date.year), 12, 31),
      helpText: billingText(field.label),
    );
    if (!mounted || selected == null) return;
    setState(() {
      switch (field) {
        case _DateField.issue:
          _draft = _draft.copyWith(issueDate: selected, dueDate: _dueDateEdited ? null : _plusDays(selected, _dueDays));
        case _DateField.due:
          _draft = _draft.copyWith(dueDate: selected);
          _dueDateEdited = true;
        case _DateField.tax:
          _draft = _draft.copyWith(taxDate: selected);
      }
    });
  }

  Future<void> _editLine({int? index, bool hours = false}) async {
    final lines = hours ? _hourLines : _manualLines;
    final line = await showDialog<InvoiceLineItem>(
      context: context,
      builder: (_) => InvoiceWizardLineDialog(line: index == null ? null : lines[index]),
    );
    if (!mounted || line == null) return;
    setState(() {
      if (index == null) {
        lines.add(line);
      } else {
        lines[index] = line;
      }
    });
  }

  void _move(int offset) {
    FocusScope.of(context).unfocus();
    final steps = _steps;
    setState(() => _step = steps[steps.indexOf(_step) + offset]);
  }

  void _submit({required bool issue, required BillingLoaded state}) {
    final bloc = context.read<BillingBloc>();
    if (_saving || !_canEdit || state.busy) return;
    final invoice = _invoice;
    if (issue) {
      final problem = billingAttachmentProblem(invoice, state.templates);
      if (problem != null) {
        showBillingError(context, problem);
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    bloc.add(issue ? IssueInvoice(invoice, note: _versionNote.trim()) : SaveInvoiceDraft(invoice));
  }

  void _onBillingState(BuildContext context, BillingState state) {
    if (!_saving || state is! BillingLoaded || state.busy) return;
    if (state.error case final error?) {
      setState(() => _saving = false);
      showBillingError(context, error);
    } else if (state.lastSaved case final saved? when saved.id == _draft.id) {
      setState(() => _saving = false);
      Navigator.of(context).pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientState = context.watch<ClientBloc>().state;
    final companies = clientState is ClientLoaded ? clientState.directory : CompanyDirectory.empty;
    final clients = clientState is ClientLoaded ? clientState.clients : const <ClientModel>[];
    return BlocConsumer<BillingBloc, BillingState>(
      listener: _onBillingState,
      builder: (context, state) {
        final loaded = state is BillingLoaded ? state : null;
        final busy = _saving || loaded?.busy == true;
        final steps = _steps;
        return PopScope(
          canPop: !busy,
          child: Scaffold(
            appBar: AppBar(
              title: Text(switch (widget.existingInvoice?.status) {
                InvoiceStatus.issued => '${billingText('correct_invoice')} · ${widget.existingInvoice!.invoiceNumberFormatted}',
                InvoiceStatus.draft => billingText('edit_draft'),
                _ => billingText('new_invoice'),
              }),
            ),
            body: !_canEdit
                ? Center(child: Text(billingText('read_only')))
                : loaded == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinearProgressIndicator(value: busy ? null : (steps.indexOf(_step) + 1) / steps.length),
                      Expanded(
                        child: AbsorbPointer(
                          absorbing: busy,
                          child: ListView(
                            key: ValueKey(_step),
                            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                            children: [
                              Text(billingText(_step.name), style: Theme.of(context).textTheme.headlineSmall),
                              const SizedBox(height: 12),
                              _stepContent(loaded, companies, clients),
                            ],
                          ),
                        ),
                      ),
                      SafeArea(top: false, child: _controls(loaded, busy)),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _stepContent(BillingLoaded state, CompanyDirectory companies, List<ClientModel> clients) => switch (_step) {
    _Step.company => _companyStep(state, companies, clients),
    _Step.period => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InvoiceWizardPeriod(period: _period, onChanged: _setPeriod),
        _manualOnlyChoice(),
      ],
    ),
    _Step.projects => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_manualOnlyChoice(), _projectPicker(companies, showHours: true)]),
    _Step.details => _details(),
    _Step.attachments => _attachments(state, companies),
    _Step.preview => _preview(state, companies),
  };

  Widget _manualOnlyChoice() => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(billingText('manual_only')),
    value: _manualOnly,
    onChanged: (value) => setState(() {
      _manualOnly = value ?? false;
      if (_manualOnly && _step == _Step.projects) _step = _Step.details;
      if (!_manualOnly && _hourLines.isEmpty) _refreshHours();
    }),
  );

  Widget _companyStep(BillingLoaded state, CompanyDirectory companies, List<ClientModel> clients) {
    if (_correction) {
      return Row(
        children: [
          CompanyBar(color: companies.colorOfClient(_draft.clientId), height: 24),
          const SizedBox(width: 8),
          Expanded(child: Text(billingCompanyName(_draft, companies))),
          const Icon(Icons.lock_outline),
        ],
      );
    }
    final choices = clients.where((client) => !client.isArchived || client.id == _draft.clientId);
    if (choices.isEmpty) return Text(billingText('no_companies'));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final client in choices)
          ChoiceChip(
            key: ValueKey(client.id),
            avatar: CircleAvatar(radius: 5, backgroundColor: companies.colorOfClient(client.id)),
            label: Text(client.name),
            selected: _draft.clientId == client.id,
            selectedColor: companies.colorOfClient(client.id).withValues(alpha: 0.22),
            onSelected: (_) => _selectCompany(client, state),
          ),
      ],
    );
  }

  Widget _projectPicker(CompanyDirectory companies, {bool showHours = false}) => InvoiceWizardProjects(
    companies: companies,
    projects: _projects.getAll(),
    clientId: _draft.clientId,
    selected: _projectIds,
    hours: showHours ? (id) => _hours(id, _period) : null,
    onChanged: _setProject,
  );

  Widget _dateButton(_DateField field, DateTime date, {bool enabled = true}) => OutlinedButton.icon(
    onPressed: enabled ? () => _pickDate(field, date) : null,
    icon: Icon(enabled ? Icons.calendar_today_outlined : Icons.lock_outline),
    label: Text('${billingText(field.label)} · ${DateFormat.yMd(context.locale.languageCode).format(date)}'),
  );

  Widget _textField(String field, String value, ValueChanged<String> onChanged, {int lines = 1}) => TextFormField(
    initialValue: value,
    decoration: InputDecoration(labelText: billingText(field)),
    onChanged: onChanged,
    maxLines: lines,
  );

  Widget _details() {
    final style = Theme.of(context).textTheme.titleMedium;
    final datesEditable = !_correction || _unlockDates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_manualOnly) ...[
          Text(billingText('hour_items'), style: style),
          const SizedBox(height: 8),
          SegmentedButton<InvoiceLineMode>(
            segments: [
              ButtonSegment(value: InvoiceLineMode.perProject, label: Text(billingText('per_project'))),
              ButtonSegment(value: InvoiceLineMode.single, label: Text(billingText('single_line'))),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) => setState(() {
              if (selection.single == _mode) return;
              _mode = selection.single;
              _refreshHours();
            }),
          ),
          if (_hourLines.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(billingText('no_hours'))),
          for (var index = 0; index < _hourLines.length; index++)
            BillingLineTile(
              line: _hourLines[index],
              actions: IconButton(
                tooltip: billingText('edit_item'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editLine(index: index, hours: true),
              ),
            ),
          const SizedBox(height: 16),
        ],
        Text(billingText('manual_items'), style: style),
        for (var index = 0; index < _manualLines.length; index++)
          BillingLineTile(
            line: _manualLines[index],
            actions: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: billingText('edit_item'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editLine(index: index),
                ),
                IconButton(tooltip: billingText('remove_item'), icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _manualLines.removeAt(index))),
              ],
            ),
          ),
        TextButton.icon(onPressed: _editLine, icon: const Icon(Icons.add), label: Text(billingText('add_item'))),
        const SizedBox(height: 16),
        if (_correction) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(billingText('unlock_dates')),
            value: _unlockDates,
            onChanged: (value) => setState(() => _unlockDates = value),
          ),
          if (_unlockDates)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(billingText('unlock_warning'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _dateButton(_DateField.issue, _draft.issueDate, enabled: datesEditable),
            _dateButton(_DateField.due, _draft.dueDate),
            _dateButton(_DateField.tax, _draft.taxDate, enabled: datesEditable),
          ],
        ),
        const SizedBox(height: 12),
        _textField('notes', _draft.notes, (value) => _draft = _draft.copyWith(notes: value), lines: 3),
        _supplierFields(),
        Text(billingText('payment'), style: style),
        _textField('bank_name', _draft.bankName, (value) => _draft = _draft.copyWith(bankName: value)),
        _textField('account_number', _draft.accountNumber, (value) => _draft = _draft.copyWith(accountNumber: value)),
        _textField('bank_code', _draft.bankCode, (value) => _draft = _draft.copyWith(bankCode: value)),
        _textField('iban', _draft.iban, (value) => _draft = _draft.copyWith(iban: value)),
        _textField('swift', _draft.swift, (value) => _draft = _draft.copyWith(swift: value)),
        const SizedBox(height: 12),
        Text(billingText('issuer'), style: style),
        _textField('issuer_name', _draft.issuerName, (value) => _draft = _draft.copyWith(issuerName: value)),
        _textField('issuer_email', _draft.issuerEmail, (value) => _draft = _draft.copyWith(issuerEmail: value)),
      ],
    );
  }

  Widget _supplierFields() {
    final supplier = InvoiceParty.fromJson(_draft.supplierJson);
    void update(InvoiceParty Function(InvoiceParty) change) {
      _draft = _draft.copyWith(supplierJson: change(InvoiceParty.fromJson(_draft.supplierJson)).toJson());
    }

    return ExpansionTile(
      title: Text(billingText('supplier')),
      tilePadding: EdgeInsets.zero,
      children: [
        _textField('supplier_name', supplier.name, (value) => update((party) => party.copyWith(name: value))),
        _textField('address_line_1', supplier.addressLine1, (value) => update((party) => party.copyWith(addressLine1: value))),
        _textField('address_line_2', supplier.addressLine2, (value) => update((party) => party.copyWith(addressLine2: value))),
        _textField('company_id', supplier.ico, (value) => update((party) => party.copyWith(ico: value))),
        _textField('tax_id', supplier.dic, (value) => update((party) => party.copyWith(dic: value))),
        _textField('phone', supplier.phone, (value) => update((party) => party.copyWith(phone: value))),
        _textField('email', supplier.email, (value) => update((party) => party.copyWith(email: value))),
      ],
    );
  }

  Widget _attachments(BillingLoaded state, CompanyDirectory companies) {
    final active = state.activeTemplates;
    final inactiveIds = _templateIds.difference(active.map((template) => template.id).toSet());
    final problem = billingAttachmentProblem(_invoice, state.templates);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportTemplatePicker(
          label: billingText('select_attachments'),
          templates: active,
          selectedIds: _templateIds,
          onChanged: (id, selected) => setState(() {
            if (selected) {
              _templateIds.add(id);
            } else {
              _templateIds.remove(id);
            }
          }),
        ),
        for (final id in inactiveIds) _inactiveTemplate(id, state.templates),
        if (problem != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(problem)),
        if (_manualOnly && _templateIds.isNotEmpty)
          ExpansionTile(
            title: Text(billingText('attachment_projects')),
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: _projectIds.isEmpty,
            children: [_projectPicker(companies)],
          ),
      ],
    );
  }

  Widget _inactiveTemplate(String id, List<ReportTemplateModel> templates) {
    final template = templates.where((template) => template.id == id).firstOrNull;
    return CheckboxListTile(
      key: ValueKey(id),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(template?.name ?? tr('billing.unknown_template', namedArgs: {'id': id})),
      subtitle: Text(billingText(template == null ? 'unavailable_template' : 'archived_template')),
      value: true,
      onChanged: (_) => setState(() => _templateIds.remove(id)),
    );
  }

  Widget _preview(BillingLoaded state, CompanyDirectory companies) {
    final invoice = _invoice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BillingInvoiceSummary(invoice: invoice, companies: companies, projects: _projects, templates: state.templates),
        const SizedBox(height: 16),
        if (!_correction) Text(billingText('number_on_issue')),
        BillingPdfPreviewButton(invoice: invoice, enabled: invoice.lineItems.isNotEmpty),
        if (_correction) _textField('correction_note', _versionNote, (value) => _versionNote = value, lines: 2),
      ],
    );
  }

  Widget _controls(BillingLoaded state, bool busy) {
    final isPreview = _step == _Step.preview;
    final companyReady = _correction || _draft.clientId != null;
    final hasLines = _manualLines.isNotEmpty || (!_manualOnly && _hourLines.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          if (_step != _Step.company) TextButton(onPressed: busy ? null : () => _move(-1), child: Text(billingText('back'))),
          if (!isPreview)
            FilledButton(onPressed: busy || (_step == _Step.company && !companyReady) ? null : () => _move(1), child: Text(billingText('continue')))
          else ...[
            if (!_correction)
              OutlinedButton(
                onPressed: busy ? null : () => _submit(issue: false, state: state),
                child: Text(billingText('save_draft')),
              ),
            FilledButton(
              onPressed: busy || !hasLines ? null : () => _submit(issue: true, state: state),
              child: Text(billingText(_correction ? 'save_version' : 'issue_invoice')),
            ),
          ],
        ],
      ),
    );
  }
}
