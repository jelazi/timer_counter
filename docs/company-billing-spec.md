# Company colours, targets and billing — spec

Agreed with the owner on 2026-12-03 (grilling session). "Company" = `ClientModel` (Firma).

## Phase 1 — company colours everywhere (done 2026-12-03, owner check pending)

- Q1 `ClientModel` gets its own colour, editable on the Clients screen. A new company gets a colour no other
  company uses. A project without a company is neutral grey. The project colour stays but is secondary: the
  company colour says who the work belongs to.
- Q2 Every work row (running timer, recent, entries, project picker, statistics): left vertical bar in the
  company colour, a chip with the company name in its colour, a small dot in the project colour before the
  project name. Task colours (`TaskModel.colorValue`) are no longer shown in lists.
- Q3 A time entry always belongs to the project's main (first, by `ProjectClientModel.position`) company.
  Nothing is chosen when starting the timer. Work for another company = a separate project.
- Q4 Projects keep multiple companies; the first is the main one, the others are informational only.
- Q5 Recent list in time tracking stays sorted by time, no grouping; the same task for two companies shows as
  two rows told apart by colour and company name.
- Q14 Entries overview: company filter (multi), optional group-by-company. Statistics: company filter, hours by
  company chart in company colours, project charts in shades of their company colour. Project/task picker
  grouped under company headers.

## Phase 2 — monthly targets (done 2026-12-03, owner check pending)

- Q6 Three target kinds: company (all projects whose main company it is, including later ones), project, custom
  group (today's behaviour). Migration: group whose projects all share one main company and contains all of its
  projects → company target; single-project group → project target; everything else → custom group. Targets
  are shown in the company colour (+ project dot for project targets).

## Phase 3 — billing and report generator (done 2026-12-03, owner check pending)

- Q7 One "Billing" (Fakturace) screen replaces PDF reports + Invoices. Top: invoice list filterable by company
  (colour, number, period, amount, status). "New invoice" wizard: company → period (default last month) →
  projects of that company (preselected from that company's last invoice; a project where the company is not
  main can be added by hand) → invoice details (prefilled from that company's last invoice) → attachments
  (report templates) → preview → save draft / issue. Editing an issued invoice reopens the same wizard prefilled
  from the latest version; saving creates a new version.
- Q8 Manual line items next to hour-based ones; an invoice can have no hours at all (projects step skipped).
  Existing standalone invoices migrate into Billing as issued invoices.
- Q9 States: draft (freely editable/deletable, no versions, no number) and issued (every save = new immutable
  version v1, v2… with timestamp and optional "what changed" note; old versions can be opened and their PDFs
  downloaded). Locked after issue: invoice number, customer company; issue date and DUZP only via explicit
  unlock with a warning; everything else editable. Issued invoices cannot be deleted, only cancelled (storno);
  they stay listed with their versions and the number is never reused.
- Q10 Number assigned at issue time as highest existing + 1 (no gap filling). One series for all companies,
  format `YYYY-NNNNN` and variable symbol unchanged; next number still adjustable in settings.
- Q11 Report types: (1) detailed by day, (2) summary by task, (3) summary by project with amounts, (4) report with
  task merge rules (user-defined "task X reported as Y", replaces the hard-coded Angličtina → Režijní čas),
  (5) CSV/XLSX table. Each can be generated standalone in the Generator or attached to an invoice.
- Q12 Global report templates = type + settings (filename with `{month}`, `{year}`, `{firma}`; show amounts /
  notes / rates; merge rules for type 4). Each company has a default template set preselected in the wizard.
  Today's two reports + invoice become templates and the default set of companies invoiced so far.
- Q13 Each issued version stores the invoice data and the generated PDFs (invoice + attachments) in PocketBase
  (synced) and in a local folder `<root>/<company>/<year>/<number>/v<N>/`, root configurable, default
  `Documents/Timer Counter/Faktury`. Versions are never deleted, not even on storno.
- Q15 iPhone: billing read-only (list, open, share PDFs of any version). Creating/editing only on desktop.

## Order

Phase 1 → 2 → 3 (Q16); data backup before phase 3. Small chunks may go to Codex, always reviewed.

## Release

All three phases ship together with one PocketBase import (decided 2026-12-03). The release guide tells the owner
to back up the server and import the schema changes **before** installing the new app on any device, so one-off
local migrations (e.g. phase 2 target kinds) push their result to a server that already has the new fields.

## Phase 2 — design notes for implementation

- `MonthlyHoursTargetModel` gets `kind` (`custom` | `company` | `project`, default `custom`) and `clientId`
  (company targets). A project target keeps its single project in `projectIds`.
- A target's effective projects: company → every project whose MAIN company is `clientId` (computed live, so new
  projects count); project → `projectIds.first`; custom → `projectIds`.
- One-off migration on start-up (flag in settings): custom target with exactly one project → project target;
  custom target whose projects all share one main company and include all that company's non-archived projects →
  company target; the rest stay custom. Migrated targets are pushed to the server.

## Phase 3 — design notes for implementation

Data (all new invoice fields travel inside the existing `invoices.data` JSON, so `invoices` needs no schema change):
- `StandaloneInvoiceModel` + `status` (`draft` | `issued` | `cancelled`; existing invoices read as `issued`),
  `periodStart` / `periodEnd`, `attachmentTemplateIds`, `currentVersion` (0 = never issued). A draft has
  `invoiceNumber` 0.
- `InvoiceVersionModel` (new box): id, invoiceId, version, createdAt, note, invoice snapshot JSON, file names,
  local folder. Immutable. PocketBase collection `invoice_versions` (item_id, user, invoice_id, version,
  created_at, data JSON, `files` file field, multiple).
- `ReportTemplateModel` (new box): id, name, type (`daily_detail` | `task_summary` | `project_summary` |
  `merged_tasks` | `csv_table`), filename pattern (`{month}` `{year}` `{firma}`), showAmounts / showNotes /
  showRates, merge rules (task name → reported as), isArchived. PocketBase collection `report_templates`
  (item_id, user, data JSON).
- `ClientModel.defaultTemplateIds` → `clients.default_template_ids` (text, comma separated).

Behaviour:
- Issuing a draft: number = max(highest issued number, settings counter) + 1, counter set to it; status issued;
  version 1 created. Saving an issued invoice through the wizard creates version N+1. Every version renders the
  invoice PDF + the selected attachments, writes them to `<root>/<company>/<year>/<number>/v<N>/` and uploads
  them with the version record.
- Cancel (storno): status cancelled, a version is recorded; nothing is deleted.
- Wizard defaults for a company come from its latest invoice: projects (`sourceProjectIds`), line mode, texts,
  due-days, bank details, attachments; period = previous month.
- Seeded templates: "Výkaz po dnech" (daily_detail) and "Výkaz – režijní" (merged_tasks, Angličtina → Režijní
  čas) — the two reports of today — set as default attachments of companies that already have invoices.
