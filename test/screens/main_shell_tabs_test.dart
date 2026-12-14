import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/screens/main_shell.dart';
import 'package:occubusbooking/services/push_service.dart';

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  tearDown(Get.reset);

  test('tab constants are Home, Trips, Requests, Settings in dock order', () {
    expect(AdminTab.home, 0);
    expect(AdminTab.trips, 1);
    expect(AdminTab.requests, 2);
    expect(AdminTab.settings, 3);
    expect(AdminTab.count, 4);
  });

  testWidgets('the admin dock has exactly four items and none is Charts',
      (tester) async {
    Get.put<TourController>(_FakeTourController());
    late List<dynamic> items;
    await tester.pumpWidget(GetMaterialApp(
      home: Builder(builder: (context) {
        items = buildAdminDockItems();
        return const SizedBox.shrink();
      }),
    ));
    expect(items, hasLength(4));
    final labels = items.map((i) => i.label as String).toList();
    expect(labels, [
      'main_shell.tab_home',
      'main_shell.tab_tour',
      'main_shell.tab_requests',
      'main_shell.tab_settings',
    ]);
    expect(items.any((i) => i.icon == Icons.table_chart_rounded), isFalse);
    // The Requests dock item sits at the Requests constant.
    expect(labels[AdminTab.requests], 'main_shell.tab_requests');
    expect(labels[AdminTab.settings], 'main_shell.tab_settings');
  });

  test('a booking-request push tap selects the Requests tab constant', () {
    expect(PushService.requestsTabIndex, AdminTab.requests);
  });

  test('a stored or incoming tab index past the end falls back to Home', () {
    final shell = ShellController();
    expect(() => shell.switchTab(4), returnsNormally); // old Settings index
    expect(shell.currentIndex.value, AdminTab.home);
    shell.switchTab(AdminTab.requests);
    expect(shell.currentIndex.value, AdminTab.requests);
    expect(() => shell.onTabTapped(4), returnsNormally);
    expect(shell.currentIndex.value, AdminTab.home);
    shell.switchTab(-1);
    expect(shell.currentIndex.value, AdminTab.home);
    expect(shell.navigatorKeys, hasLength(AdminTab.count));
  });
}
