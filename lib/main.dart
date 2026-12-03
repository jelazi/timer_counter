import 'dart:io' show Platform;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'app/desktop_window_handler.dart';
import 'app/system_tray_service.dart';
import 'core/constants/app_constants.dart';
import 'core/services/backup_service.dart';
import 'core/services/billing_defaults.dart';
import 'core/services/daily_snapshot_service.dart';
import 'core/services/deletion_journal_service.dart';
import 'core/services/dock_service.dart';
import 'core/services/monthly_target_scope.dart';
import 'core/services/pocketbase_config.dart';
import 'core/services/pocketbase_sync_service.dart';
import 'core/services/pomodoro_alerts_service.dart';
import 'core/services/snapshot_diff_service.dart';
import 'core/services/work_reminder_service.dart';
import 'core/utils/company_directory.dart';
import 'core/utils/platform_utils.dart';
import 'data/models/category_model.dart';
import 'data/models/client_model.dart';
import 'data/models/invoice_version_model.dart';
import 'data/models/monthly_hours_target_model.dart';
import 'data/models/project_client_model.dart';
import 'data/models/project_model.dart';
import 'data/models/report_template_model.dart';
import 'data/models/running_timer_model.dart';
import 'data/models/standalone_invoice_model.dart';
import 'data/models/task_model.dart';
import 'data/models/time_entry_model.dart';
import 'data/repositories/category_repository.dart';
import 'data/repositories/client_repository.dart';
import 'data/repositories/invoice_version_repository.dart';
import 'data/repositories/monthly_hours_target_repository.dart';
import 'data/repositories/pomodoro_repository.dart';
import 'data/repositories/project_client_repository.dart';
import 'data/repositories/project_repository.dart';
import 'data/repositories/report_template_repository.dart';
import 'data/repositories/running_timer_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/standalone_invoice_repository.dart';
import 'data/repositories/task_repository.dart';
import 'data/repositories/time_entry_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  await initializeDateFormatting();

  // Force portrait orientation on mobile devices.
  if (PlatformUtils.isMobile) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  }

  // Use bundled fonts — don't fetch from network.
  GoogleFonts.config.allowRuntimeFetching = false;

  // ── Hive ────────────────────────────────────────────────────────────────
  await Hive.initFlutter('timer_counter');

  // Register Hive Adapters
  Hive.registerAdapter(CategoryModelAdapter());
  Hive.registerAdapter(ProjectModelAdapter());
  Hive.registerAdapter(TaskModelAdapter());
  Hive.registerAdapter(TimeEntryModelAdapter());
  Hive.registerAdapter(RunningTimerModelAdapter());
  Hive.registerAdapter(MonthlyHoursTargetModelAdapter());
  Hive.registerAdapter(InvoiceLineItemAdapter());
  Hive.registerAdapter(StandaloneInvoiceModelAdapter());
  Hive.registerAdapter(ClientModelAdapter());
  Hive.registerAdapter(ProjectClientModelAdapter());
  Hive.registerAdapter(InvoiceVersionModelAdapter());
  Hive.registerAdapter(ReportTemplateModelAdapter());

  // Create & Initialize Repositories
  final categoryRepository = CategoryRepository();
  await categoryRepository.init();
  final projectRepository = ProjectRepository();
  await projectRepository.init();
  final taskRepository = TaskRepository();
  await taskRepository.init();
  final timeEntryRepository = TimeEntryRepository();
  await timeEntryRepository.init();
  final runningTimerRepository = RunningTimerRepository();
  await runningTimerRepository.init();
  final settingsRepository = SettingsRepository();
  await settingsRepository.init();
  final monthlyHoursTargetRepository = MonthlyHoursTargetRepository();
  await monthlyHoursTargetRepository.init();
  final standaloneInvoiceRepository = StandaloneInvoiceRepository();
  await standaloneInvoiceRepository.init();
  final clientRepository = ClientRepository();
  await clientRepository.init();
  final projectClientRepository = ProjectClientRepository();
  await projectClientRepository.init();
  final pomodoroRepository = PomodoroRepository();
  await pomodoroRepository.init();
  final invoiceVersionRepository = InvoiceVersionRepository();
  await invoiceVersionRepository.init();
  final reportTemplateRepository = ReportTemplateRepository();
  await reportTemplateRepository.init();

  // ── Deletion Journal ───────────────────────────────────────────────────
  // Attached before anything can delete, so no deletion goes unrecorded.
  final deletionJournal = DeletionJournalService(settingsRepository: settingsRepository);
  await deletionJournal.init();
  categoryRepository.attachJournal(deletionJournal);
  projectRepository.attachJournal(deletionJournal);
  taskRepository.attachJournal(deletionJournal);
  timeEntryRepository.attachJournal(deletionJournal);
  monthlyHoursTargetRepository.attachJournal(deletionJournal);
  standaloneInvoiceRepository.attachJournal(deletionJournal);
  clientRepository.attachJournal(deletionJournal);
  projectClientRepository.attachJournal(deletionJournal);
  reportTemplateRepository.attachJournal(deletionJournal);

  final backupService = BackupService(
    timeEntryRepository: timeEntryRepository,
    projectRepository: projectRepository,
    taskRepository: taskRepository,
    categoryRepository: categoryRepository,
    settingsRepository: settingsRepository,
    runningTimerRepository: runningTimerRepository,
    monthlyTargetRepository: monthlyHoursTargetRepository,
    standaloneInvoiceRepository: standaloneInvoiceRepository,
    clientRepository: clientRepository,
    projectClientRepository: projectClientRepository,
    reportTemplateRepository: reportTemplateRepository,
    invoiceVersionRepository: invoiceVersionRepository,
  );

  final snapshotService = DailySnapshotService(backupService: backupService, settingsRepository: settingsRepository);
  await snapshotService.init();

  final snapshotDiffService = SnapshotDiffService(
    categoryRepository: categoryRepository,
    projectRepository: projectRepository,
    taskRepository: taskRepository,
    timeEntryRepository: timeEntryRepository,
    monthlyTargetRepository: monthlyHoursTargetRepository,
    standaloneInvoiceRepository: standaloneInvoiceRepository,
  );

  // ── Local snapshot — MUST run before sync ──────────────────────────────
  // Sync reconciliation can delete local records. Capturing the last-known-good
  // state first means a bad sync always has an intact snapshot to recover from;
  // snapshotting afterwards would just record the damage.
  await snapshotService.takeSnapshotIfDue();

  // ── PocketBase Sync Service ────────────────────────────────────────────
  // Desktop/mobile: try to auto sign-in from bundled config / settings override.
  // Web: build the service without credentials — user signs in via LoginScreen.
  final pocketBaseSyncService = await _initPocketBaseSyncService(
    categoryRepository: categoryRepository,
    projectRepository: projectRepository,
    taskRepository: taskRepository,
    timeEntryRepository: timeEntryRepository,
    runningTimerRepository: runningTimerRepository,
    monthlyHoursTargetRepository: monthlyHoursTargetRepository,
    settingsRepository: settingsRepository,
    clientRepository: clientRepository,
    projectClientRepository: projectClientRepository,
    standaloneInvoiceRepository: standaloneInvoiceRepository,
    pomodoroRepository: pomodoroRepository,
    invoiceVersionRepository: invoiceVersionRepository,
    reportTemplateRepository: reportTemplateRepository,
    deletionJournal: deletionJournal,
  );

  if (!settingsRepository.getTargetKindsMigrated()) {
    final changed = migrateTargetKinds(
      monthlyHoursTargetRepository.getAll(),
      CompanyDirectory(clientRepository.getAll(), projectClientRepository.getAll()),
      projectRepository.getAll(),
    );
    for (final target in changed) {
      await monthlyHoursTargetRepository.update(target);
      await pocketBaseSyncService?.pushMonthlyTarget(target);
    }
    await settingsRepository.setTargetKindsMigrated(true);
  }

  if (!settingsRepository.getReportTemplatesSeeded()) {
    if (reportTemplateRepository.getAll().isEmpty) {
      for (final template in seedTemplates(
        reportPattern: settingsRepository.getInvoiceReportFilename(),
        overheadPattern: settingsRepository.getInvoiceReportRezijniFilename(),
        now: DateTime.now(),
      )) {
        await reportTemplateRepository.add(template);
        await pocketBaseSyncService?.pushReportTemplate(template);
      }
    }
    for (final client in clientsWithSeededDefaults(clientRepository.getAll(), standaloneInvoiceRepository.getAll())) {
      await clientRepository.update(client);
      await pocketBaseSyncService?.pushClient(client);
    }
    await settingsRepository.setReportTemplatesSeeded(true);
  }

  // ── Desktop Window Manager & System Tray ───────────────────────────────
  SystemTrayService? systemTrayService;
  if (PlatformUtils.isDesktop) {
    systemTrayService = await _initDesktopShell(settingsRepository: settingsRepository);
    if (settingsRepository.getTrayDisplay().hideDockIcon) await DockService.setHideDockIcon(true);
  }

  // ── Work Reminder Notifications (macOS only) ───────────────────────────
  if (!kIsWeb && Platform.isMacOS) {
    final workReminderService = WorkReminderService(settingsRepo: settingsRepository, timerRepo: runningTimerRepository, timeEntryRepo: timeEntryRepository);
    workReminderService.start();
  }

  final pomodoroAlerts = DefaultPomodoroAlerts(repository: pomodoroRepository);

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('cs')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      child: TymeApp(
        categoryRepository: categoryRepository,
        projectRepository: projectRepository,
        taskRepository: taskRepository,
        timeEntryRepository: timeEntryRepository,
        runningTimerRepository: runningTimerRepository,
        settingsRepository: settingsRepository,
        monthlyHoursTargetRepository: monthlyHoursTargetRepository,
        standaloneInvoiceRepository: standaloneInvoiceRepository,
        clientRepository: clientRepository,
        projectClientRepository: projectClientRepository,
        pomodoroRepository: pomodoroRepository,
        invoiceVersionRepository: invoiceVersionRepository,
        reportTemplateRepository: reportTemplateRepository,
        pomodoroAlerts: pomodoroAlerts,
        systemTrayService: systemTrayService,
        pocketBaseSyncService: pocketBaseSyncService,
        backupService: backupService,
        snapshotService: snapshotService,
        snapshotDiffService: snapshotDiffService,
        deletionJournal: deletionJournal,
      ),
    ),
  );
}

/// Build the PocketBase sync service and, on non-web platforms, attempt an
/// automatic sign-in using the bundled config or settings override.
///
/// On web, only the server URL is resolved (via `--dart-define` or bundled
/// config); credentials must always be entered by the user on the login screen.
/// Returns `null` if no PocketBase URL is configured at all.
Future<PocketBaseSyncService?> _initPocketBaseSyncService({
  required CategoryRepository categoryRepository,
  required ProjectRepository projectRepository,
  required TaskRepository taskRepository,
  required TimeEntryRepository timeEntryRepository,
  required RunningTimerRepository runningTimerRepository,
  required MonthlyHoursTargetRepository monthlyHoursTargetRepository,
  required SettingsRepository settingsRepository,
  required ClientRepository clientRepository,
  required ProjectClientRepository projectClientRepository,
  required StandaloneInvoiceRepository standaloneInvoiceRepository,
  required PomodoroRepository pomodoroRepository,
  required InvoiceVersionRepository invoiceVersionRepository,
  required ReportTemplateRepository reportTemplateRepository,
  required DeletionJournalService deletionJournal,
}) async {
  PocketBaseSyncService? service;

  if (kIsWeb) {
    final url = await PocketBaseConfig.resolveServerUrl(settingsRepository);
    if (url == null) {
      debugPrint('[PocketBase] No server URL configured for web build. Pass --dart-define=POCKETBASE_URL=...');
      return null;
    }
    service = PocketBaseSyncService(
      serverUrl: url,
      categoryRepo: categoryRepository,
      projectRepo: projectRepository,
      taskRepo: taskRepository,
      timeEntryRepo: timeEntryRepository,
      runningTimerRepo: runningTimerRepository,
      monthlyTargetRepo: monthlyHoursTargetRepository,
      settingsRepo: settingsRepository,
      clientRepo: clientRepository,
      projectClientRepo: projectClientRepository,
      invoiceRepo: standaloneInvoiceRepository,
      pomodoroRepo: pomodoroRepository,
      versionRepo: invoiceVersionRepository,
      templateRepo: reportTemplateRepository,
    )..attachJournal(deletionJournal);
    // If a token was persisted (e.g. AsyncAuthStore in the future), listeners
    // could be started here. For now we always require explicit login on web.
    return service;
  }

  final pbConfig = await PocketBaseConfig.loadEffective(settingsRepository);
  if (pbConfig == null) return null;

  service = PocketBaseSyncService(
    serverUrl: pbConfig.url,
    categoryRepo: categoryRepository,
    projectRepo: projectRepository,
    taskRepo: taskRepository,
    timeEntryRepo: timeEntryRepository,
    runningTimerRepo: runningTimerRepository,
    monthlyTargetRepo: monthlyHoursTargetRepository,
    settingsRepo: settingsRepository,
    clientRepo: clientRepository,
    projectClientRepo: projectClientRepository,
    invoiceRepo: standaloneInvoiceRepository,
    pomodoroRepo: pomodoroRepository,
    versionRepo: invoiceVersionRepository,
    templateRepo: reportTemplateRepository,
  )..attachJournal(deletionJournal);

  final error = await service.signIn(pbConfig.email, pbConfig.password);
  if (error == null) {
    await service.startListeners();
    final (action, result) = await service.smartFirstSync();
    debugPrint('[PocketBase] Smart first sync: $action, ${result?.total ?? 0} items');
    // On a cold start of an already-synced install, real-time subscriptions
    // alone miss anything changed while the app was closed. Pull the current
    // remote state once so the UI starts up with fresh data.
    if (action == SmartSyncAction.alreadySynced) {
      final catchUp = await service.downloadAll();
      debugPrint('[PocketBase] Startup catch-up: ${catchUp.total} items${catchUp.hasError ? ' (error: ${catchUp.error})' : ''}');
    }
  } else {
    debugPrint('[PocketBase] Auto sign-in failed: $error');
  }
  return service;
}

/// Initialize window manager, system tray, launch-at-startup, and the close-
/// to-tray handler. Only called on desktop platforms.
Future<SystemTrayService> _initDesktopShell({required SettingsRepository settingsRepository}) async {
  await windowManager.ensureInitialized();

  final windowOptions = WindowOptions(
    size: Size(AppConstants.defaultWindowWidth, AppConstants.defaultWindowHeight),
    minimumSize: Size(AppConstants.minWindowWidth, AppConstants.minWindowHeight),
    center: true,
    backgroundColor: Colors.transparent,
    titleBarStyle: Platform.isWindows ? TitleBarStyle.normal : TitleBarStyle.hidden,
    title: 'Timer Counter',
  );

  // Prevent close BEFORE showing — ensures X hides to tray.
  await windowManager.setPreventClose(true);

  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  // Setup launch at startup.
  String appPath = Platform.resolvedExecutable;
  // On macOS, use the .app bundle path instead of the inner executable.
  if (Platform.isMacOS) {
    final contentsIndex = appPath.indexOf('/Contents/');
    if (contentsIndex != -1) {
      appPath = appPath.substring(0, contentsIndex);
    }
  }
  launchAtStartup.setup(appName: 'Timer Counter', appPath: appPath);

  // System Tray.
  final systemTrayService = SystemTrayService();
  await systemTrayService.initialize();

  // Desktop window handler (close-to-tray, minimize-to-tray).
  DesktopWindowHandler(settingsRepo: settingsRepository);

  return systemTrayService;
}
