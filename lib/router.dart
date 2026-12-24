/// The app's routes. `/` is the root gate (Welcome, then the tabs). The
/// other routes open on top of the tabs, without the dock.
library;

import 'package:aurora/shell/root_gate.dart';
import 'package:aurora/shell/route_pages.dart';
import 'package:go_router/go_router.dart';

/// Builds the router. Tests build their own so each starts fresh.
GoRouter buildAuroraRouter() => GoRouter(
  routes: <RouteBase>[
    GoRoute(path: '/', builder: (context, state) => const RootGate()),
    // An old deep link with ?listen=1 still opens Talk; it no longer starts
    // the microphone.
    GoRoute(path: '/talk', builder: (context, state) => const TalkRoute()),
    GoRoute(path: '/photo', builder: (context, state) => const PhotoRoute()),
    GoRoute(
      path: '/barcode',
      builder: (context, state) => const BarcodeRoute(),
    ),
    GoRoute(path: '/agenda', builder: (context, state) => const AgendaRoute()),
    GoRoute(
      path: '/money/wishlist',
      builder: (context, state) => const WishlistRoute(),
    ),
    GoRoute(path: '/habits', builder: (context, state) => const HabitsRoute()),
    GoRoute(
      path: '/settings',
      builder: (context, state) =>
          SettingsRoute(pane: state.uri.queryParameters['pane']),
    ),
    GoRoute(
      path: '/analytics',
      builder: (context, state) => const AnalyticsRoute(),
    ),
  ],
);

/// The router the app runs.
final GoRouter auroraRouter = buildAuroraRouter();
