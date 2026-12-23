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
    GoRoute(
      path: '/talk',
      builder: (context, state) =>
          TalkRoute(listen: state.uri.queryParameters['listen'] == '1'),
    ),
    GoRoute(path: '/photo', builder: (context, state) => const PhotoRoute()),
    GoRoute(
      path: '/barcode',
      builder: (context, state) => const BarcodeRoute(),
    ),
    GoRoute(path: '/agenda', builder: (context, state) => const AgendaRoute()),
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
