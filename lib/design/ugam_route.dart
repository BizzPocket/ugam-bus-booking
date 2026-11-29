import 'package:flutter/cupertino.dart';

/// The one way to build a pushed page route. Matches the app-wide
/// `Transition.cupertino` (slide + iOS back-swipe) so Navigator pushes and
/// GetX navigation feel identical.
Route<T> ugamRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
  bool fullscreenDialog = false,
  bool maintainState = true,
}) {
  return CupertinoPageRoute<T>(
    builder: builder,
    settings: settings,
    fullscreenDialog: fullscreenDialog,
    maintainState: maintainState,
  );
}
