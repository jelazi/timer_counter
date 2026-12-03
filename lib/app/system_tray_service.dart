import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:system_tray/system_tray.dart';
import 'package:window_manager/window_manager.dart';

import '../core/services/dock_service.dart';
import '../data/models/tray_display_settings.dart';

/// Callback signature for starting a timer from the tray menu.
typedef TrayStartTimerCallback = void Function(String projectId, String taskId);

/// Callback signature for stopping a timer from the tray menu.
typedef TrayStopTimerCallback = void Function(String timerId);

/// Callback for "start a pomodoro together with this task's timer";
/// [timerRunning] when that timer already runs.
typedef TrayStartPomodoroWithTimerCallback = void Function(String projectId, String taskId, bool timerRunning);

class TrayMenuAction {
  final String label;
  final VoidCallback? onClicked;

  const TrayMenuAction(this.label, [this.onClicked]);
}

/// The pomodoro block of the tray menu, labels already translated.
class TrayPomodoroMenu {
  final List<TrayMenuAction> actions;
  final String withTimerLabel;

  /// Null while a session runs: a second one cannot be started.
  final TrayStartPomodoroWithTimerCallback? onStartWithTimer;

  const TrayPomodoroMenu({required this.actions, required this.withTimerLabel, this.onStartWithTimer});
}

/// The tray menu's own texts, already translated.
class TrayMenuLabels {
  final String show;
  final String pomodoro;
  final String timer;
  final String stopAll;
  final String startTimer;
  final String quit;

  const TrayMenuLabels({
    this.show = 'Show Timer Counter',
    this.pomodoro = 'Pomodoro',
    this.timer = 'Timer',
    this.stopAll = 'Stop All Timers',
    this.startTimer = 'Start Timer',
    this.quit = 'Quit',
  });
}

/// Info about a project+tasks for the tray menu.
class TrayProjectInfo {
  final String id;
  final String name;
  final List<TrayTaskInfo> tasks;
  final Color companyColor;

  const TrayProjectInfo({
    required this.id,
    required this.name,
    required this.tasks,
    required this.companyColor,
  });
}

class TrayTaskInfo {
  final String id;
  final String name;

  const TrayTaskInfo({required this.id, required this.name});
}

/// Info about a running timer for the tray menu.
class TrayRunningTimerInfo {
  final String id;
  final String projectId;
  final String taskId;
  final String projectName;
  final String taskName;
  final String elapsed;
  final Color companyColor;

  const TrayRunningTimerInfo({
    required this.id,
    required this.projectId,
    required this.taskId,
    required this.projectName,
    required this.taskName,
    required this.elapsed,
    required this.companyColor,
  });
}

/// Info about a recently used project+task for the tray menu.
class TrayRecentTaskInfo {
  final String projectId;
  final String taskId;
  final String projectName;
  final String taskName;
  final Color companyColor;

  const TrayRecentTaskInfo({
    required this.projectId,
    required this.taskId,
    required this.projectName,
    required this.taskName,
    required this.companyColor,
  });
}

Map<String, int> trayMenuCompanyColors(List<MenuItemBase> items, Map<MenuItemBase, int> colors) {
  final result = <String, int>{};
  void collect(List<MenuItemBase> items, String prefix) {
    for (final (index, item) in items.indexed) {
      final path = '$prefix$index';
      final color = colors[item];
      if (color != null) result['$path:${item.label}'] = color;
      if (item is SubMenu) collect(item.children, '$path/');
    }
  }

  if (colors.isNotEmpty) collect(items, '');
  return result;
}

// system_tray loads macOS image paths through rootBundle, so generated PNGs enter its wire payload as base64.
mixin _TrayDotImage on MenuItemBase {
  String? dotImage;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'image': dotImage};
}

class _TrayDotLabel extends MenuItemLabel with _TrayDotImage {
  _TrayDotLabel({required super.label, super.enabled, super.onClicked});
}

class _TrayDotSubMenu extends SubMenu with _TrayDotImage {
  _TrayDotSubMenu({required super.label, required super.children});
}

class SystemTrayService {
  static const _channel = MethodChannel('com.timer_counter/tray');

  final SystemTray _systemTray = SystemTray();
  bool _isInitialized = false;
  String? _lastTitle;
  String? _lastTooltip;
  String? _lastMenuSignature;
  final _menuDots = <int, Future<String?>>{};

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      await _systemTray.initSystemTray(
        title: 'Timer Counter',
        iconPath: _resolveIconPath(),
        toolTip: 'Timer Counter - Time Tracking',
      );

      final menu = Menu();
      await menu.buildFrom([
        MenuItemLabel(label: 'Show', onClicked: (_) => _showWindow()),
        MenuSeparator(),
        MenuItemLabel(label: 'Quit', onClicked: (_) => _quitApp()),
      ]);

      await _systemTray.setContextMenu(menu);

      _systemTray.registerSystemTrayEventHandler((eventName) {
        if (eventName == kSystemTrayEventClick) {
          _systemTray.popUpContextMenu();
        } else if (eventName == kSystemTrayEventRightClick) {
          _systemTray.popUpContextMenu();
        }
      });

      _isInitialized = true;
    } catch (error, stackTrace) {
      debugPrint('[SystemTray] Initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  String _resolveIconPath() {
    if (Platform.isMacOS) return 'assets/icons/app_icon.png';
    final cwd = Directory.current.path;
    final executableDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[];

    if (Platform.isWindows) {
      candidates
        ..add(
          _join(executableDir, [
            'data',
            'flutter_assets',
            'assets',
            'icons',
            'app_icon.ico',
          ]),
        )
        ..add(_join(executableDir, ['assets', 'icons', 'app_icon.ico']))
        ..add(_join(cwd, ['assets', 'icons', 'app_icon.ico']))
        ..add(_join(cwd, ['windows', 'runner', 'resources', 'app_icon.ico']));
    }

    candidates
      ..add(
        _join(executableDir, [
          'data',
          'flutter_assets',
          'assets',
          'icons',
          'app_icon.png',
        ]),
      )
      ..add(_join(executableDir, ['assets', 'icons', 'app_icon.png']))
      ..add(_join(cwd, ['assets', 'icons', 'app_icon.png']))
      ..add(_join(cwd, ['assets', 'icons', 'app_icon.jpg']));

    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        return candidate;
      }
    }

    // Last fallback keeps previous behavior for environments with custom layout.
    return Platform.isWindows
        ? 'windows/runner/resources/app_icon.ico'
        : 'assets/icons/app_icon.png';
  }

  String _join(String root, List<String> parts) {
    return [root, ...parts].join(Platform.pathSeparator);
  }

  Future<void> _showWindow() async {
    await DockService.showInDock();
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _quitApp() async {
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  Future<void> updateTooltip(String tooltip) async {
    if (!_isInitialized || tooltip == _lastTooltip) return;
    _lastTooltip = tooltip;
    await _systemTray.setToolTip(tooltip);
  }

  /// On macOS the app icon sits between [pomodoroPart] and [timerPart]; elsewhere, or when that fails, [title] is
  /// shown next to the icon.
  /// [coloredText] (the task name at the start of [timerPart]) is drawn in [trailingColor] on macOS; the rest of the
  /// title keeps the menu bar's label colour.
  Future<void> updateTitle(String title, {String pomodoroPart = '', String timerPart = '', Color? trailingColor, String coloredText = ''}) async {
    final argb = Platform.isMacOS ? trailingColor?.toARGB32() : null;
    final key = '$title\u0000$pomodoroPart\u0000$timerPart\u0000$argb\u0000$coloredText';
    if (!_isInitialized || key == _lastTitle) return;
    _lastTitle = key;
    if (Platform.isMacOS) {
      try {
        if (await _channel.invokeMethod<bool>('setTitle', {'leading': pomodoroPart, 'trailing': timerPart, 'trailingColor': argb, 'coloredText': coloredText}) == true) return;
      } catch (_) {}
    }
    await _systemTray.setTitle(title);
  }

  /// Build a rich tray menu with the pomodoro, running timers, recent tasks and
  /// project/task quick-start; each block can be switched off in [display].
  Future<void> updateMenu({
    required List<TrayRunningTimerInfo> runningTimers,
    required List<TrayRecentTaskInfo> recentTasks,
    required List<TrayProjectInfo> projects,
    required VoidCallback onStopAll,
    required TrayStopTimerCallback onStopTimer,
    required TrayStartTimerCallback onStartTimer,
    TrayDisplaySettings display = const TrayDisplaySettings(),
    TrayPomodoroMenu? pomodoro,
    TrayMenuLabels labels = const TrayMenuLabels(),
  }) async {
    if (!_isInitialized) return;
    final isMacOS = Platform.isMacOS;
    final colors = <MenuItemBase, int>{};

    MenuItemLabel companyItem(String label, Color color, {bool enabled = true, MenuItemSelectedCallback? onClicked}) {
      if (!isMacOS) return MenuItemLabel(label: label, enabled: enabled, onClicked: onClicked);
      final item = _TrayDotLabel(label: label, enabled: enabled, onClicked: onClicked);
      colors[item] = color.toARGB32();
      return item;
    }

    final menuItems = <MenuItemBase>[
      MenuItemLabel(
        label: labels.show,
        onClicked: (_) => _showWindow(),
      ),
      MenuSeparator(),
    ];

    final runningPairs = runningTimers
        .map((t) => '${t.projectId}:${t.taskId}')
        .toSet();

    if (pomodoro != null && display.menuPomodoro) {
      menuItems.add(MenuItemLabel(label: '🍅  ${labels.pomodoro}', enabled: false));
      for (final action in pomodoro.actions) {
        menuItems.add(
          MenuItemLabel(
            label: action.label,
            enabled: action.onClicked != null,
            onClicked: action.onClicked == null ? null : (_) => action.onClicked!(),
          ),
        );
      }
      if (display.menuPomodoroWithTimer && pomodoro.onStartWithTimer != null && recentTasks.isNotEmpty) {
        final subMenu = SubMenu(label: pomodoro.withTimerLabel, children: []);
        for (final recent in recentTasks) {
          final isRunning = runningPairs.contains('${recent.projectId}:${recent.taskId}');
          subMenu.children.add(
            companyItem(
              '${recent.projectName} / ${recent.taskName}',
              recent.companyColor,
              onClicked: (_) => pomodoro.onStartWithTimer!(recent.projectId, recent.taskId, isRunning),
            ),
          );
        }
        menuItems.add(subMenu);
      }
      menuItems.add(MenuSeparator());
    }

    final showRunning = runningTimers.isNotEmpty && display.menuRunningTimers;
    final showRecent = recentTasks.isNotEmpty && display.menuRecentTasks;
    final showStart = projects.any((p) => p.tasks.isNotEmpty) && display.menuStartTimer;
    if (showRunning || showRecent || showStart) {
      menuItems.add(MenuItemLabel(label: '⏱️  ${labels.timer}', enabled: false));
    }

    if (showRunning) {
      for (final timer in runningTimers) {
        menuItems.add(
          companyItem(
            '▶ ${timer.projectName} / ${timer.taskName}  (${timer.elapsed})',
            timer.companyColor,
            onClicked: (_) => onStopTimer(timer.id),
          ),
        );
      }
      menuItems.add(
        MenuItemLabel(label: '⏹ ${labels.stopAll}', onClicked: (_) => onStopAll()),
      );
    }

    if (showRecent) {
      for (final recent in recentTasks) {
        final isRunning = runningPairs.contains(
          '${recent.projectId}:${recent.taskId}',
        );
        menuItems.add(
          companyItem(
            isMacOS ? '★ ${recent.projectName} / ${recent.taskName}' : '★ ${recent.taskName}',
            recent.companyColor,
            enabled: !isRunning,
            onClicked: isRunning
                ? null
                : (_) => onStartTimer(recent.projectId, recent.taskId),
          ),
        );
      }
    }

    if (showStart) {
      menuItems.add(MenuItemLabel(label: '${labels.startTimer}:', enabled: false));
      for (final project in projects) {
        if (project.tasks.isEmpty) continue;
        final subMenu = isMacOS ? _TrayDotSubMenu(label: project.name, children: []) : SubMenu(label: project.name, children: []);
        if (subMenu is _TrayDotSubMenu) colors[subMenu] = project.companyColor.toARGB32();
        for (final task in project.tasks) {
          subMenu.children.add(
            companyItem(
              task.name,
              project.companyColor,
              onClicked: (_) => onStartTimer(project.id, task.id),
            ),
          );
        }
        menuItems.add(subMenu);
      }
    }
    if (showRunning || showRecent || showStart) menuItems.add(MenuSeparator());

    menuItems.add(MenuItemLabel(label: labels.quit, onClicked: (_) => _quitApp()));

    // The menu is refreshed every second; rebuilding the native menu only when
    // it changed keeps an open menu from flickering.
    final menuColors = trayMenuCompanyColors(menuItems, colors);
    final signature = '${_signature(menuItems)}$menuColors';
    if (signature == _lastMenuSignature) return;
    _lastMenuSignature = signature;

    if (isMacOS) {
      await Future.wait(colors.entries.map((entry) async {
        (entry.key as _TrayDotImage).dotImage = await _menuDots.putIfAbsent(entry.value, () => _createMenuDot(entry.value));
      }));
      if (signature != _lastMenuSignature) return;
    }

    final menu = Menu();
    if (!await menu.buildFrom(menuItems)) {
      if (signature == _lastMenuSignature) _lastMenuSignature = null;
      return;
    }
    if (isMacOS) {
      if (signature != _lastMenuSignature) return;
      try {
        await _channel.invokeMethod<void>('setMenuColors', menuColors);
      } catch (_) {}
      if (signature != _lastMenuSignature) return;
    }
    await _systemTray.setContextMenu(menu);
  }

  static Future<String?> _createMenuDot(int argb) async {
    try {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawCircle(const Offset(18, 18), 9, ui.Paint()..color = Color(argb));
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(36, 36);
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          return png == null ? null : base64Encode(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  static String _signature(List<MenuItemBase> items) {
    final buffer = StringBuffer();
    for (final item in items) {
      if (item is SubMenu) {
        buffer.write('[${item.label}:${_signature(item.children)}]');
      } else if (item is MenuItemLabel) {
        buffer.write('${item.label}|${item.enabled}|${item.onClicked != null};');
      } else {
        buffer.write('-;');
      }
    }
    return buffer.toString();
  }

  Future<void> destroy() async {
    if (!_isInitialized) return;
    await _systemTray.destroy();
    _isInitialized = false;
  }
}
