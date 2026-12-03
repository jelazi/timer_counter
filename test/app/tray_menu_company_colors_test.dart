import 'package:flutter_test/flutter_test.dart';
import 'package:system_tray/system_tray.dart';
import 'package:timer_counter/app/system_tray_service.dart';

void main() {
  test('company colors follow each menu row, including duplicate titles and submenu children', () {
    final show = MenuItemLabel(label: 'Show');
    final firstRecent = MenuItemLabel(label: 'Review');
    final secondRecent = MenuItemLabel(label: 'Review');
    final task = MenuItemLabel(label: 'Show');
    final project = SubMenu(label: 'Company · Project', children: [task]);
    final items = [show, MenuSeparator(), firstRecent, secondRecent, project];

    expect(trayMenuCompanyColors(items, {firstRecent: 0xFF1E88E5, secondRecent: 0xFFE53935, project: 0xFF9E9E9E, task: 0xFF9E9E9E}), {
      '2:Review': 0xFF1E88E5,
      '3:Review': 0xFFE53935,
      '4:Company · Project': 0xFF9E9E9E,
      '4/0:Show': 0xFF9E9E9E,
    });
    expect(trayMenuCompanyColors(items, {}), isEmpty);
  });
}
