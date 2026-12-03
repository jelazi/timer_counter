# Development Log

## 2026-12-03 (part 7) — fix: only the task name in the menu bar title is coloured

### What was done

- Owner feedback: the fully coloured menu bar title was unpleasant to read; the tray menu colours are fine.
- `SystemTrayService.updateTitle(coloredText:)` passes the task name (when the title shows it); `app.dart` sends
  `first.taskName`. `AppDelegate.setTrayTitle(coloredText:)` draws only that prefix of the timer text in the company
  colour; elapsed time, today's total and the pomodoro stay in the label colour. The app icon is no longer recoloured
  (`tintedTrayIcon` and its cache removed). The tray menu is unchanged.

### Current state

- `flutter analyze --no-pub`: no issues. `TZ=Europe/Prague flutter test --no-pub`: 260 passed.
  `flutter build macos --release`: built; installed into `/Applications`, `codesign --verify` OK, running.
- Not seen with a running timer yet (owner check).

## 2026-12-03 (part 6) — feat: company colours in the menu bar and tray menu, hide Dock icon, previews of issued invoices

### What was done

- Codex (reviewed), menu bar and tray: `setTitle` takes `trailingColor`; the running timer's text is drawn in its
  project's company colour (`readableCompanyColor` blends towards the label colour until it has 4.5:1 contrast on
  the light/dark menu bar) and the app icon is recoloured with it; tray menu items of running timers, recent tasks
  and projects (with their tasks) get a coloured dot (generated PNGs passed as the plugin's base64 image) and
  coloured text (`setMenuColors`, applied on `NSMenu.didBeginTrackingNotification` by item path + title).
  `lib/app/app.dart` passes the colours and refreshes the tray when companies change.
- Codex (reviewed), Dock: `TrayDisplaySettings.hideDockIcon` (default false, old JSON → false), switch
  „Skrýt ikonu v Docku“ (macOS only) in `tray_display_settings_section.dart`, applied at start-up in `main.dart` and
  on change via `DockService`; showing the window from the tray keeps the accessory policy when hidden.
- Codex (reviewed), billing previews: eye button „Zobrazit fakturu“ on every invoice row and in the invoice detail
  (latest archived invoice PDF, local copy first, else download; drafts and legacy invoices are rendered to a temp
  file, nothing is archived), eye icons on archived version files, a „Reporty“ section with a preview per template for
  invoices without versions, and „Uložit do archivu“ for legacy issued invoices (stores the current state as v1 via
  `IssueInvoice`, number unchanged, after a confirm dialog).

### What was fixed

- Codex's tray icon handling turned the app icon into a template and the menu bar showed a solid white disc instead
  of the clock (seen on a screenshot after install). The original colour icon is kept now; with a running timer
  `tintedTrayIcon(_, argb:)` repaints the ring and hands in the company colour on the white face (cached per colour).
- Codex's `billing_previews_test.dart` failed: providers sat inside the first route (the pushed detail could not see
  `ClientBloc`), the archive confirm waited for a bloc result the test only sent later, and `pageBack` looked for an
  English "Back" tooltip. Providers moved above `MaterialApp`, the confirm is pumped without settling, back pops the
  navigator.
- In the preview run Codex worked around the blocked Flutter launcher by calling the cached tool directly (it was told
  not to); it left no files behind.

### Current state

- `flutter analyze --no-pub`: no issues. `TZ=Europe/Prague flutter test --no-pub`: 260 passed.
  `flutter build macos --release`: built; installed into `/Applications` twice (container backup
  `~/Documents/timer_counter_container_backup_2026-12-03_20-51-03/` before the first), `codesign --verify` OK.
- Menu bar screenshot after the fix: the blue clock icon with "0:00 | 08:01" (no timer running).
- Not seen yet: the coloured icon/text with a running timer, the coloured tray menu, hiding the Dock icon, the
  previews — they need the owner (starting a timer would create real entries).

### Pending / next steps

- Owner check: start a timer (coloured icon/text), open the tray menu, toggle „Skrýt ikonu v Docku“, open invoice
  no. 3–10 with the eye, archive one of them as v1.
- `CompanyChip` without a company: show "Bez firmy" instead of "—".
- Windows and iPhone builds, version bump.

## 2026-12-03 (part 5) — new version installed on the Mac

### What was done

- `flutter build macos --release` (62.1 MB), app quit, container backup
  `~/Documents/timer_counter_container_backup_2026-12-03_20-16-56/` (29 MB), installed into
  `/Applications/Timer Counter.app`, `codesign --verify --deep` OK, launched. Version still 1.0.12+13 in pubspec.

### Current state

- First start ran both one-off steps: `settings.hive` holds `target_kinds_migrated` and
  `report_templates_seeded`; `report_templates.hive` holds `tpl-daily-detail` and `tpl-overhead`; clients got the
  seeded default attachments; the targets box now has company targets (checked with `strings` on the Hive files).
- Window screenshot: recent tasks show company stripes and names, the project picker shows the company, today's
  entries have company chips (Medutech s.r.o. in red) and project dots, the daily need lists "Artemis - měsíc cíl"
  with its company colour; the sidebar shows one „Fakturace“ entry.
- Noticed: a project without a company shows "Bez firmy" in recent tasks but a "—" chip in the entry rows
  (`CompanyChip` with no client).

### Pending / next steps

- Owner check of billing (wizard, issue, correction, cancel, archive folder) and the report generator on the Mac.
- `CompanyChip` without a company: show "Bez firmy" instead of "—".
- Windows build and the iPhone; version bump for the release.

## 2026-12-03 (part 4) — billing schema imported on the live server

### What was done

- The owner backed up the server and imported `pocketbase/pb_schema_billing_addon.json` (merge ON) on
  `http://timer.91.98.132.127.sslip.io`.

### What was fixed

- The first import attempt offered to delete `monthly_targets.id` and `clients.id`: PocketBase lists the system
  `id` field among the collection fields and the addon did not contain it. The owner cancelled; the addon now
  carries the standard id field (`text3208210256`, 15 chars `[a-z0-9]`, primary key) in all four collections, and
  the second import went through without deletions.

### Current state

- Anonymous checks against the live server: `invoice_versions`, `report_templates`, `clients`, `monthly_targets`
  answer 200 (a missing collection 404); filters on `clients.color_value`, `clients.default_template_ids`,
  `monthly_targets.kind`, `monthly_targets.client_id`, `invoice_versions.invoice_id`, `invoice_versions.files`,
  `report_templates.data` answer 200, a filter on a non-existent field 400.

### Pending / next steps

- Install the new version on the Mac first (target migration and template seeding run on its first start), then
  Windows and the iPhone; owner check of colours, targets and billing.
- `pocketbase/pb_schema.json` still has no explicit `id` fields; any future addon built from it must add them.

## 2026-12-03 (part 3) — feat: billing with invoice versions and a report generator (company/billing redesign, phase 3)

### What was done

- Design notes for phase 3 added to `docs/company-billing-spec.md` (data, issuing, versions, defaults, seeding).
- Models: `StandaloneInvoiceModel` + `statusName` (`InvoiceStatus` draft/issued/cancelled; missing → issued),
  `periodStart`/`periodEnd`, `attachmentTemplateIds`, `currentVersion` (HiveFields 21–25, travel in
  `invoices.data`); new `InvoiceVersionModel` (typeId 11) and `ReportTemplateModel` (typeId 12, `ReportType`
  dailyDetail/taskSummary/projectSummary/mergedTasks/csvTable); `ClientModel.defaultTemplateIds` (HiveField 12).
  Adapters regenerated (hand-written null-safe reads of the target adapter restored again).
- Repositories `InvoiceVersionRepository`, `ReportTemplateRepository`; `StandaloneInvoiceRepository.nextIssueNumber`
  (max of highest issued number and the settings counter + 1, no gap filling).
- `core/services/report_generator.dart` (`ReportGenerator`, `ReportScope`, task/project totals, CSV table, file
  names with `{month}` `{year}` `{firma}`); `PdfReportService` takes `taskRenames` (the old Angličtina →
  Režijní čas rule is now `overheadMergeRules`).
- `core/services/invoice_archive_service.dart` (`InvoiceArchiveService`): save/delete draft, issue (number on first
  issue, version N+1 later, number and customer locked), cancel (storno version), files rendered per version into
  `<root>/<company>/<year>/<number>/v<N>/` (root from settings, default `Documents/Timer Counter/Faktury`).
- `core/services/billing_defaults.dart`: wizard defaults from the company's latest invoice, seeded templates
  "Výkaz po dnech" / "Výkaz – režijní" with fixed ids, default attachments for already invoiced companies;
  seeding runs once at start-up in `main.dart`.
- Sync: `invoice_versions` (record + PDFs in the `files` field, multipart create, retried from the local folder,
  download via file token; `localDir` stays per device) and `report_templates`; `clients.default_template_ids`;
  real-time subscriptions; uploadAll/downloadAll/clear. Backups include templates and versions (versions only added).
- `BillingBloc` (event/state/bloc) provided app-wide; `InvoiceArchiveService` provided in `app.dart`.
- Schema: `pocketbase/pb_schema.json` gets `clients.default_template_ids`, `invoice_versions` (no update/delete
  rule, protected multi-file field) and `report_templates`; local `pocketbase/pb_schema_billing_addon.json` holds
  the four changed/new collections for one merge import; `docs/POCKETBASE_SETUP.md` explains it (EN/CS).
- Codex part A (reviewed): `SummaryReportPdf` layouts, `ReportGeneratorScreen`, `ReportTemplatesScreen`,
  `report_template_dialog.dart` (merge rules editor), `report_template_picker.dart`, default attachments in the client
  form. Codex part B (reviewed): `BillingScreen` (company filter, status badges, read-only on phones),
  `InvoiceDetailScreen` (versions, open/share files, preview, issue/correct/cancel/delete draft),
  `InvoiceWizardScreen` + `invoice_wizard_{period,projects,lines}.dart` (company → period → projects → details →
  attachments → preview; corrections keep number/company and lock dates behind a warning toggle),
  `billing_files.dart`, `billing_invoice_summary.dart`; navigation: one „Fakturace“ entry replaces „PDF reporty“ and
  „Faktury“ (old screens kept in the code, unreachable).

### What was fixed

- Codex's summary PDF used `DateFormat` with a locale, which failed without `initializeDateFormatting` (tests); the
  period is formatted by hand now. Codex removed the navigation doc comment; a correct one is back.

### Current state

- `flutter analyze --no-pub`: no issues. `TZ=Europe/Prague flutter test --no-pub`: 256 passed (new: invoice archive
  service 14, BillingBloc 3, template/version sync incl. file upload/download and offline retry 3, summary PDFs,
  template dialog, billing screen, wizard defaults). `flutter build macos --debug`: built.
- Codex's sandbox could not run the Flutter SDK in either run; all verification above is mine.
- Not exercised in the running app yet.

### Pending / next steps

- Release: back up the server, import `pocketbase/pb_schema_billing_addon.json` with merge ON, then install the new
  version on every device (macOS, Windows, iPhone).
- Owner check: colours, targets, the billing wizard (issue, correct, cancel), the report generator, archived folder.
- Later: delete the unreachable old screens (`pdf_reports_screen.dart`, `standalone_invoices_screen.dart`,
  `standalone_invoice_form_screen.dart`) and `StandaloneInvoiceBloc` once billing is confirmed.

## 2026-12-03 (part 2) — feat: monthly targets per company and per project (company/billing redesign, phase 2)

### What was done

- Release decision recorded in `docs/company-billing-spec.md`: all three phases ship with one PocketBase import,
  done before the new app is installed on any device.
- `MonthlyHoursTargetModel`: `kindName` (HiveField 5, `MonthlyTargetKind` custom/company/project, unknown → custom)
  and `clientId` (HiveField 6); adapter regenerated keeping the hand-written null-safe reads. Sync fields
  `monthly_targets.kind` / `client_id`; `pocketbase/pb_schema.json` gets both text fields (not on the server yet).
- `core/services/monthly_target_scope.dart`: `targetProjectIds` (company → live set of projects whose main company
  it is, via new `CompanyDirectory.projectIdsOfClient`; project → one; custom → its list), `migrateTargetKinds`
  (one project → project target; all of one company's active projects → company target; rest stays custom) and
  `combinedDailyNeed` (null when targets share projects, so a company target and its project target are not
  summed). `MonthlyTargetCalculator.progressFor(projectIdsOf:)`.
- `main.dart`: one-off migration after the start-up sync (flag `target_kinds_migrated` in settings), changed targets
  are pushed.
- Codex (reviewed): `widgets/monthly_target_dialog.dart` (kind selector Firma / Projekt / Vlastní skupina, company
  and project pickers with colours, name defaults to the company/project), `monthly_target_mark.dart`,
  `monthly_target_project_chips.dart`; target list in settings shows kind, project count and colour mark; target
  progress in time tracking, overview, statistics and the work context screen counts `targetProjectIds`; the work
  context screen edits projects only for custom groups; time tracking lists the daily need per target; new
  `monthly_targets.*` translations; `test/presentation/monthly_target_dialog_test.dart`.

### What was fixed

- Codex summed all targets into one "Měsíc: Xh/den"; with a company target plus its project target that counted
  the same hours twice. The total is now hidden when targets overlap (`combinedDailyNeed`).

### Current state

- `flutter analyze --no-pub`: no issues. `TZ=Europe/Prague flutter test --no-pub`: 228 passed (new
  `monthly_target_scope_test`, a calculator resolver test, target kind sync round trip, the dialog test).
- Codex's sandbox again could not run the Flutter SDK; formatting, analyze and tests were run by me.
- Not run in the app yet.

### Pending / next steps

- Phase 3 (billing, report generator, invoice versions), then the combined import guide and release.
- Owner check: create a company target and a project target, look at time tracking / overview / statistics.

## 2026-12-03 — feat: company colours across the app (company/billing redesign, phase 1)

### What was done

- Owner interview (grilling) on making it clear which company each piece of work belongs to and on reworking
  billing; all 16 decisions written to `docs/company-billing-spec.md` (phase 1 colours, phase 2 targets,
  phase 3 billing + report generator + invoice versions).
- `ClientModel.colorValue` (HiveField 11, nullable); adapter regenerated (other adapters restored). Sync field
  `clients.color_value` (0 = not chosen) in `_clientToMap` / `_clientFromMap`; `pocketbase/pb_schema.json` and the
  local `pb_schema_clients_addon.json` get the `color_value` number field (not applied to the server yet).
- `core/utils/company_directory.dart` — `CompanyDirectory`: main company of a project (first link by
  `ProjectClientModel.ordered`, moved from the repository into the model), `colorOfProject` / `colorOfClient`,
  grey for no company; companies without a chosen colour get an unused palette colour by creation order (same on
  every device, nothing written); `suggestColor` for a new company. `ClientLoaded.directory` caches it.
- `widgets/company_marks.dart` — `watchCompanies` / `readCompanies`, `CompanyBar`, `CompanyChip`, `ProjectDot`,
  `ProjectWithCompanyLabel`, `sortProjectsByCompany`.
- Time tracking: recent tasks are cards with a company-colour stripe, task name, company name and project dot
  (still in time order); project pickers (time tracking, start timer dialog) sorted by company with company bar,
  project dot and company chip; running badge/card in the company colour with the company name. Home sidebar
  timer card, `TimeEntryListItem` (mobile + desktop row) use company bar + chip + project dot; task colours are no
  longer shown there. Tray menu labels are `Company · Project`, projects sorted by company.
- Clients: colour picker in `ClientFormDialog` (initial colour resolved by `show` in the caller's context), colour
  bar in the clients list. New keys `clients.color`, `clients.color_hint`.
- Codex (separate worktree, reviewed): time entries overview — company filter chips (incl. „Bez firmy“), optional
  group-by-company inside days, company marks on rows; statistics — `FilterStatisticsCompanies` event/state
  (intersects with the persisted project filter, company selection not persisted), „Hodiny podle firem“ chart,
  project charts in shades of the company colour (`blocs/statistics/company_statistics.dart`); keys
  `statistics.company_filter`, `statistics.hours_by_company`, `time_entries.company_filter`,
  `time_entries.group_by_company`, `time_entries.no_entries_company_filter`, `common.no_company`.

### What was fixed

- Codex's sandbox could not run the Flutter SDK; I fixed one analyzer error in its test (`fold<int>`), ran format
  (width 180, the project's width), analyze and tests myself.

### Current state

- `flutter analyze --no-pub`: no issues. `TZ=Europe/Prague flutter test --no-pub`: 214 passed (new:
  `company_directory_test`, client colour sync round trip, `client_colour_test`, `client_form_colour_test`,
  Codex's `company_statistics_test`, `statistics_company_filter_test`).
- Not run in the app yet; nothing installed.

### Pending / next steps

- Owner: import `pocketbase/pb_schema_clients_addon.json` again (adds `clients.color_value`) after a server backup;
  until then client colours stay local and the derived palette colours are used on other devices.
- Owner check in the app: colours on time tracking, overview, statistics, clients; pick colours for the companies.
- Phase 2 (company/project monthly targets), then phase 3 (billing).
