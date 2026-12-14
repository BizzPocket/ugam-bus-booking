part of '../tour_detail_screen.dart';

/// A row in the per-bus handler picker — a seated passenger with a check tick
/// when they already handle this bus.
class _HandlerPickTile extends StatelessWidget {
  final UgamColorSet c;
  final Passenger passenger;
  final bool isCurrent;
  final VoidCallback onTap;

  const _HandlerPickTile({
    required this.c,
    required this.passenger,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = UgamScale.px(context, 36);
    return UgamTappable(
      onTap: onTap,
      semanticLabel: passenger.displayName,
      child: Container(
        margin: const EdgeInsets.only(bottom: UgamSpacing.sm),
        constraints: BoxConstraints(minHeight: UgamScale.tap(context, 56)),
        padding: const EdgeInsets.all(UgamSpacing.md),
        decoration: BoxDecoration(
          color: c.cardElev,
          borderRadius: BorderRadius.circular(UgamRadius.row),
          border: isCurrent ? Border.all(color: c.accent, width: 1.5) : null,
        ),
        child: Row(
          children: [
            Container(
              width: avatar,
              height: avatar,
              decoration: BoxDecoration(
                color: isCurrent ? c.accent : c.card,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                passenger.displayName.isNotEmpty
                    ? passenger.displayName.characters.first.toUpperCase()
                    : '?',
                style: UgamText.bodyStrong.copyWith(
                  color: isCurrent ? c.onAccent : c.ink,
                ),
              ),
            ),
            const SizedBox(width: UgamSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 2 lines before ellipsis — app-wide name rule, see
                  // UgamRequestRow.
                  Text(
                    passenger.displayName,
                    style: UgamText.bodyStrong.copyWith(color: c.ink),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (passenger.phone.isNotEmpty)
                    Text(
                      passenger.phone,
                      style: UgamText.caption.copyWith(color: c.ink2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (isCurrent) ...[
              const SizedBox(width: UgamSpacing.sm),
              Icon(Icons.check_circle_rounded, size: 20, color: c.accent),
            ],
          ],
        ),
      ),
    );
  }
}

class _BusMenuTile extends StatelessWidget {
  final UgamColorSet c;
  final IconData icon;
  final String label;

  /// Optional muted second line under the label (e.g. the driver's phone
  /// number on the "Call driver" tile, or what deleting actually costs).
  final String? subtitle;
  final bool danger;
  final VoidCallback onTap;

  const _BusMenuTile({
    required this.c,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = danger ? c.danger : c.ink;
    // InkWell (ripple + 48dp tap target) replaces the raw GestureDetector;
    // selection haptic on tap for native feel.
    //
    // The destructive tile's fill rides an [Ink] ABOVE the InkWell rather than
    // a Container below it: a decorated child paints over the Material the
    // splash lands on, which would have left the one tile that most needs to
    // acknowledge the finger as the only tile with no visible press at all.
    return Material(
      color: Colors.transparent,
      child: Ink(
        // A destructive entry carries its own tonal danger surface, so it is
        // recognisable before the label is read. `warmFill` (rose) on the old
        // medallion said "a lady is seated here", not "this destroys data".
        decoration: danger
            ? BoxDecoration(
                color: c.dangerFill,
                borderRadius: BorderRadius.circular(UgamRadius.row),
                border: Border.all(color: c.danger.withValues(alpha: 0.28)),
              )
            : null,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(UgamRadius.row),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: UgamScale.tap(context, 56)),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: UgamSpacing.md,
                horizontal: UgamSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: UgamScale.px(context, 36),
                    height: UgamScale.px(context, 36),
                    decoration: BoxDecoration(
                      color: danger
                          ? c.danger.withValues(alpha: 0.14)
                          : c.cardElev,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 18, color: fg),
                  ),
                  const SizedBox(width: UgamSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: UgamText.bodyStrong.copyWith(color: fg),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle != null &&
                            subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          // Wraps rather than truncating: the delete tile's
                          // subtitle is a full Gujarati sentence and it is the
                          // line that says what the tap costs.
                          Text(
                            subtitle!,
                            style: UgamText.caption.copyWith(color: c.ink2),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: UgamSpacing.sm),
                  Icon(Icons.chevron_right_rounded, size: 18, color: c.ink3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// The per-bus admin actions the Buses tab hangs off each bus card: the ⋮ menu
/// (edit / duplicate / call driver / operate as handler / delete), the handler
/// picker, delete-confirm and Add bus. Moved VERBATIM from the old
/// ManageBusesScreen; the only change is that they are reached through this
/// helper (holding [tourId]) instead of the screen's own State.
class _BusAdmin {
  final String tourId;

  const _BusAdmin(this.tourId);

  TourController get _tourCtrl => Get.find<TourController>();

  /// Plain MaterialPageRoute push — the one transition every destination off
  /// this screen uses.
  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(ugamRoute(builder: (context) => screen));
  }

  /// Opens a sheet with the per-bus actions: edit, call the driver, delete.
  void _openBusMenu(BuildContext context, Tour tour, Bus bus) {
    final canEditLayout = tour.status.allowsLayoutEdit;
    UgamSheet.show<void>(
      context,
      title: bus.displayLabel,
      builder: (ctx) {
        final c = UgamColors.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Edit is NOT gated on the layout lock. The lock freezes the seat
            // chart, and this entry is the only route to the driver name and
            // phone, the boarding point, the departure time and the pricing —
            // the fields most likely to change on departure day, which is
            // exactly when the tour is locked. `TourController.updateBus` now
            // gates on `layoutChanged` rather than on status, so a detail edit
            // lands and a re-layout after lock still refuses; and the wizard
            // freezes its own capacity step (see `AddBusScreen`) so the refusal
            // is never something the agent can walk into. Duplicate and delete
            // below stay gated: both change how many buses the notified chart
            // has, which is what the lock exists to hold still.
            _BusMenuTile(
              c: c,
              icon: Icons.edit_rounded,
              label: tr('manage_buses.menu_edit'),
              onTap: () {
                Navigator.of(ctx).pop();
                _push(context, AddBusScreen(tourId: tourId, existing: bus));
              },
            ),
            // Duplicate: open the add wizard seeded from this bus as a template
            // (capacity, layout, pricing, boarding, departure, AC all carry
            // over) but STAY in add mode, so save creates a new bus in the next
            // slot. The plate and driver are left blank for the new vehicle.
            if (canEditLayout)
              _BusMenuTile(
                c: c,
                icon: Icons.copy_all_rounded,
                label: tr('manage_buses.menu_duplicate'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _push(
                    context,
                    AddBusScreen(tourId: tourId, templateBus: bus),
                  );
                },
              ),
            // Driver phone lives here now (moved off the dense card meta line):
            // a one-tap call, with the number shown as the tile subtitle.
            if (bus.driverPhone.trim().isNotEmpty)
              _BusMenuTile(
                c: c,
                icon: Icons.call_rounded,
                label: tr('manage_buses.menu_call_driver'),
                subtitle: bus.driverPhone,
                onTap: () {
                  Navigator.of(ctx).pop();
                  PhoneDialer.call(bus.driverPhone);
                },
              ),
            if (tourAllowsAdminHandlerOperate(tour.status))
              _BusMenuTile(
                c: c,
                icon: Icons.manage_accounts_rounded,
                label: tr('manage_buses.menu_operate_as_handler'),
                subtitle: tr('manage_buses.menu_operate_as_handler_subtitle'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  openAdminHandlerOperate(tour: tour, busId: bus.id);
                },
              ),
            if (canEditLayout) ...[
              // The gap is the separation: delete must not sit in the same
              // rhythm as the harmless entries above it.
              const SizedBox(height: UgamSpacing.md),
              _BusMenuTile(
                c: c,
                icon: Icons.delete_outline_rounded,
                label: tr('manage_buses.menu_delete'),
                subtitle: tr('manage_buses.menu_delete_subtitle'),
                danger: true,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDelete(context, tour, bus);
                },
              ),
            ],
            // A locked tour with no driver number used to open a sheet with a
            // title and NOTHING under it. Say why instead.
            if (!canEditLayout) ...[
              const SizedBox(height: UgamSpacing.sm),
              UgamCaveat(
                message: tr('manage_buses.layout_locked_body'),
                icon: Icons.lock_outline_rounded,
              ),
            ],
          ],
        );
      },
    );
  }

  /// Distinct passengers holding at least one seat on [bus], in roster order.
  /// These are the only people eligible to handle the bus — a handler must be
  /// physically on board.
  List<Passenger> _seatedPassengers(Tour tour, Bus bus) {
    return tour.passengers
        .where((p) => p.assignedSeats.any((a) => a.busId == bus.id))
        .toList();
  }

  /// Per-bus handler picker. Lists the bus's seated passengers; picking one
  /// calls [TourController.setBusHandler], the current handler (if any) can be
  /// cleared via [TourController.removeBusHandler]. Re-reads the live bus from
  /// the controller so the "current" tick stays correct after a change.
  void _openHandlerPicker(BuildContext context, Tour tour, Bus bus) {
    final seated = _seatedPassengers(tour, bus);
    if (seated.isEmpty) {
      AppSnackBar.warning(tr('bus_handler.none_seated'));
      return;
    }

    UgamSheet.show<void>(
      context,
      title: tr(
        'bus_handler.picker_title',
        namedArgs: {'bus': bus.displayLabel},
      ),
      builder: (ctx) {
        final c = UgamColors.of(ctx);
        // Live bus so the current-handler highlight reflects the latest pick.
        final liveBus =
            _tourCtrl
                .getTour(tour.id)
                ?.buses
                .firstWhereOrNull((b) => b.id == bus.id) ??
            bus;
        final currentId = liveBus.handlerPassengerId;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: UgamSpacing.sm),
              child: Text(
                tr('bus_handler.picker_subtitle'),
                style: UgamText.caption.copyWith(color: c.ink2),
              ),
            ),
            ...seated.map((p) {
              final isCurrent = p.id == currentId;
              return _HandlerPickTile(
                c: c,
                passenger: p,
                isCurrent: isCurrent,
                onTap: () async {
                  Navigator.of(ctx).pop();
                  if (isCurrent) return;
                  // One handler write per bus at a time: the sheet closes on
                  // tap, so a re-opened picker must not stack a second write
                  // behind a slow first one.
                  await InFlight.run('bus-handler:${bus.id}', () async {
                    await _tourCtrl.setBusHandler(tour.id, bus.id, p.id);
                    AppSnackBar.success(
                      tr(
                        'bus_handler.set_done',
                        namedArgs: {'name': p.displayName},
                      ),
                    );
                  });
                },
              );
            }),
            if (currentId != null) ...[
              const SizedBox(height: UgamSpacing.sm),
              UgamButton(
                label: tr('bus_handler.remove'),
                icon: Icons.person_remove_outlined,
                kind: UgamButtonKind.dangerTonal,
                expand: true,
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await InFlight.run('bus-handler:${bus.id}', () async {
                    await _tourCtrl.removeBusHandler(tour.id, bus.id);
                    AppSnackBar.success(tr('bus_handler.remove_done'));
                  });
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context, Tour tour, Bus bus) async {
    final confirmed = await UgamDialog.confirm(
      context,
      title: tr('manage_buses.delete_title'),
      message: tr(
        'manage_buses.delete_body',
        namedArgs: {'bus': bus.displayLabel},
      ),
      confirmLabel: tr('app.action.delete'),
      destructive: true,
      confirmIcon: Icons.delete_outline_rounded,
    );
    if (!confirmed) return;
    try {
      await _tourCtrl.removeBus(tour.id, bus.id);
      AppSnackBar.success(tr('manage_buses.snack_deleted'));
    } catch (e) {
      AppSnackBar.error('${tr('manage_buses.snack_delete_failed')} $e');
    }
  }

  void _openAddBus(BuildContext context) =>
      _push(context, AddBusScreen(tourId: tourId));
}
