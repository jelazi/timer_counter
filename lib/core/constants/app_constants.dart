class AppConstants {
  AppConstants._();

  static const String appName = 'Timer Counter';
  static const String appVersion = '1.0.0';

  // Hive Box Names
  static const String categoriesBox = 'categories';
  static const String projectsBox = 'projects';
  static const String tasksBox = 'tasks';
  static const String timeEntriesBox = 'time_entries';
  static const String settingsBox = 'settings';
  static const String runningTimersBox = 'running_timers';
  static const String monthlyHoursTargetsBox = 'monthly_hours_targets';
  static const String standaloneInvoicesBox = 'standalone_invoices';
  static const String clientsBox = 'clients';
  static const String projectClientsBox = 'project_clients';
  static const String invoiceVersionsBox = 'invoice_versions';
  static const String reportTemplatesBox = 'report_templates';
  static const String pomodoroBox = 'pomodoro';
  static const String pomodoroSessionsBox = 'pomodoro_sessions';

  // Settings Keys
  static const String themeMode = 'theme_mode';
  static const String language = 'language';
  static const String timeFormat = 'time_format';
  static const String currency = 'currency';
  static const String dailyWorkingHours = 'daily_working_hours';
  static const String weeklyWorkingDays = 'weekly_working_days';
  static const String simultaneousTimers = 'simultaneous_timers';
  static const String showSeconds = 'show_seconds';
  static const String roundTime = 'round_time';
  static const String roundToMinutes = 'round_to_minutes';
  static const String launchAtStartup = 'launch_at_startup';
  static const String minimizeToTray = 'minimize_to_tray';
  static const String remindStart = 'remind_start';
  static const String remindStartInterval = 'remind_start_interval';
  static const String remindStartUrgency = 'remind_start_urgency';
  static const String remindStop = 'remind_stop';
  static const String remindStopInterval = 'remind_stop_interval';
  static const String remindStopUrgency = 'remind_stop_urgency';
  static const String remindBreak = 'remind_break';
  static const String remindBreakInterval = 'remind_break_interval';
  static const String remindBreakUrgency = 'remind_break_urgency';
  static const String remindBreakAfter = 'remind_break_after';

  // Reminder defaults
  static const int defaultReminderInterval = 15; // minutes
  static const int defaultReminderUrgency = 2; // 1=gentle, 2=normal, 3=firm
  static const int defaultBreakAfter = 90; // minutes
  static const List<int> reminderIntervalOptions = [5, 10, 15, 20, 30, 60];
  static const List<int> breakAfterOptions = [30, 45, 60, 90, 120];
  static const String lastProjectId = 'last_project_id';
  static const String lastTaskId = 'last_task_id';
  static const String recentTasks = 'recent_tasks';
  static const String allowOverlapTimes = 'allow_overlap_times';

  // Invoice Settings Keys
  static const String invoiceSuppliers = 'invoice_suppliers';
  static const String invoiceCustomers = 'invoice_customers';
  static const String invoiceSelectedSupplierIndex = 'invoice_selected_supplier_index';
  static const String invoiceSelectedCustomerIndex = 'invoice_selected_customer_index';
  static const String invoiceDescription = 'invoice_description';
  static const String invoiceBankName = 'invoice_bank_name';
  static const String invoiceBankCode = 'invoice_bank_code';
  static const String invoiceSwift = 'invoice_swift';
  static const String invoiceAccountNumber = 'invoice_account_number';
  static const String invoiceIban = 'invoice_iban';
  static const String invoiceIssuerName = 'invoice_issuer_name';
  static const String invoiceIssuerEmail = 'invoice_issuer_email';
  static const String invoiceReportFilename = 'invoice_report_filename';
  static const String invoiceReportRezijniFilename = 'invoice_report_rezijni_filename';
  static const String invoiceInvoiceFilename = 'invoice_invoice_filename';

  // The account's own billing identity (synced as one record)
  static const String supplierProfile = 'supplier_profile';

  // Which parts of the menu bar title and tray menu this device shows
  static const String trayDisplay = 'tray_display';

  // Whether the "create clients from invoices" preview was already offered on this device
  static const String clientMigrationOffered = 'client_migration_offered';
  static const String targetKindsMigrated = 'target_kinds_migrated';
  static const String reportTemplatesSeeded = 'report_templates_seeded';
  static const String invoiceArchiveRoot = 'invoice_archive_root';

  // Invoice Numbering
  static const String invoiceNumberCounter = 'invoice_number_counter';

  // PDF Report Project Filter
  static const String pdfReportProjectIds = 'pdf_report_project_ids';

  // Work Schedule (per weekday)
  static const String workSchedulePrefix = 'work_schedule';

  // Day Overrides (per date: 'off' = vacation/holiday, 'work' = extra work day)
  static const String dayOverridePrefix = 'day_override';

  // Work Contexts — a monthly target that carries its own schedule, day
  // overrides and per-month hour goals.
  //
  // These prefixes deliberately do not start with `work_schedule` or
  // `day_override`: the global keys are scanned by prefix and synced to
  // PocketBase, and an older app version must not mistake context data for
  // global data.
  static const String contextSchedulePrefix = 'context_schedule';
  static const String contextScheduleOwnSuffix = 'own';
  static const String contextDayOverridePrefix = 'context_day_override';
  static const String contextMonthTargetPrefix = 'context_month_target';

  /// Separator between context id and date/month in composite keys.
  static const String contextKeySeparator = '|';

  // Local Snapshot Backups
  static const String snapshotFrequency = 'snapshot_frequency';
  static const String snapshotRetentionDays = 'snapshot_retention_days';
  static const String lastSnapshotDate = 'last_snapshot_date';

  static const String defaultSnapshotFrequency = 'daily';
  static const int defaultSnapshotRetentionDays = 30;
  static const List<int> snapshotRetentionOptions = [7, 14, 30, 60, 90];

  // PocketBase Sync Keys
  static const String pocketBaseUrl = 'pocketbase_url';
  static const String pocketBaseEmail = 'pocketbase_email';
  static const String pocketBasePassword = 'pocketbase_password';
  static const String pocketBaseAuthToken = 'pocketbase_auth_token';
  static const String pocketBaseAuthModel = 'pocketbase_auth_model';
  static const String pocketBaseEnabled = 'pocketbase_enabled';
  static const String pocketBaseLastSync = 'pocketbase_last_sync';

  /// PocketBase user id the local Hive store currently belongs to.
  /// Signing in as a different account must not inherit the previous one's data.
  static const String pocketBaseOwnerId = 'pocketbase_owner_id';

  /// Which records the server is known to hold, and local changes not sent yet.
  static const String pocketBaseSyncLedger = 'pocketbase_sync_ledger';

  // Default Values
  static const double defaultDailyWorkingHours = 8.0;
  static const int defaultWeeklyWorkingDays = 5;
  static const String defaultCurrency = 'CZK';
  static const int defaultRoundToMinutes = 5;

  // Project Colors
  static const List<int> projectColors = [
    0xFF4CAF50, // Green
    0xFF2196F3, // Blue
    0xFFF44336, // Red
    0xFFFF9800, // Orange
    0xFF9C27B0, // Purple
    0xFF00BCD4, // Cyan
    0xFFFF5722, // Deep Orange
    0xFF607D8B, // Blue Grey
    0xFFE91E63, // Pink
    0xFF3F51B5, // Indigo
    0xFF009688, // Teal
    0xFFFFC107, // Amber
  ];

  // Window dimensions
  static const double minWindowWidth = 900;
  static const double minWindowHeight = 600;
  static const double defaultWindowWidth = 1200;
  static const double defaultWindowHeight = 800;
}
