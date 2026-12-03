import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/data/models/tray_display_settings.dart';

void main() {
  test('Dock visibility is copied, persisted in JSON, and included in equality', () {
    const defaults = TrayDisplaySettings(titleTodayTotal: false);
    final hidden = defaults.copyWith(hideDockIcon: true);
    final json = jsonDecode(jsonEncode(hidden.toJson())) as Map<String, dynamic>;

    expect(json['hideDockIcon'], isTrue);
    expect(TrayDisplaySettings.fromJson(json), hidden);
    expect(hidden, isNot(defaults));
    expect(hidden.copyWith(hideDockIcon: false), defaults);
  });

  test('old tray display JSON keeps the Dock icon visible by default', () {
    final settings = TrayDisplaySettings.fromJson({'menuRecentTasks': false});

    expect(settings.hideDockIcon, isFalse);
    expect(settings.menuRecentTasks, isFalse);
  });
}
