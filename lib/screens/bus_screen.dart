import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../controllers/money_controller.dart';
import '../controllers/pickup_controller.dart';
import '../controllers/tour_controller.dart';
import '../design/ugam.dart';
import '../models/bus_details.dart';
import '../models/bus_handover.dart';
import '../models/collection.dart';
import '../models/expense.dart';
import '../models/income_entry.dart';
import '../models/money_summary.dart';
import '../models/passenger.dart';
import '../models/payment_claim.dart';
import '../models/tour.dart';
import '../models/trip_type.dart';
import '../utils/app_snackbar.dart';
import '../utils/collection_seat_resolver.dart';
import '../utils/formatters.dart';
import '../utils/passenger_display.dart';
import '../utils/seat_money_state.dart';
import '../widgets/board/passenger_sheet.dart' show BoardUndoToast;
import '../widgets/money_loading_skeleton.dart';

part 'bus_screen/ledger_tab.dart';
part 'bus_screen/riders_tab.dart';
part 'bus_money/bus_money_sheets.dart';
part 'bus_money/bus_money_cards.dart';
part 'bus_money/bus_money_rows.dart';
part 'collection/collection_actions.dart';
part 'collection/collection_line.dart';
part 'collection/collection_summary.dart';
part 'collection/collection_passenger_row.dart';

/// Which tab of [BusScreen] is showing.
enum BusTab { riders, ledger }

/// One screen per bus on a tour, with two tabs: **Riders** (per-passenger
/// cash collection) and **Ledger** (expenses, income, handover to admin).
/// Only the active tab is built.
class BusScreen extends StatefulWidget {
  final Tour tour;
  final Bus bus;
  final BusTab initialTab;

  /// When set, the Riders tab opens on the To collect / To return filter for
  /// this rider so a seat-move money notice can deep-link to who needs settling.
  final String? highlightPassengerId;

  const BusScreen({
    super.key,
    required this.tour,
    required this.bus,
    this.initialTab = BusTab.ledger,
    this.highlightPassengerId,
  });

  @override
  State<BusScreen> createState() => _BusScreenState();
}

class _BusScreenState extends State<BusScreen> {
  late BusTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    return UgamScaffold(
      body: SafeArea(
        child: Column(
          children: [
            UgamAppBar(
              eyebrow: tr('bus_money.eyebrow'),
              title: tr(
                'bus_money.app_bar_title',
                namedArgs: {'name': widget.bus.name},
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                UgamSpacing.gutter,
                UgamSpacing.sm,
                UgamSpacing.gutter,
                0,
              ),
              child: UgamTabPills(
                currentIndex: _tab.index,
                onChanged: (i) => setState(() => _tab = BusTab.values[i]),
                items: [
                  UgamTabItem(label: tr('bus_screen.tab_riders')),
                  UgamTabItem(label: tr('bus_screen.tab_ledger')),
                ],
              ),
            ),
            Expanded(
              child: switch (_tab) {
                BusTab.riders => _BusRidersTab(
                  key: const ValueKey('bus-tab-riders'),
                  tour: widget.tour,
                  bus: widget.bus,
                  highlightPassengerId: widget.highlightPassengerId,
                ),
                BusTab.ledger => _BusLedgerTab(
                  key: const ValueKey('bus-tab-ledger'),
                  tour: widget.tour,
                  bus: widget.bus,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}
