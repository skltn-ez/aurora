import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// App routes. Starts with a single home route.
final GoRouter auroraRouter = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (BuildContext context, GoRouterState state) => const _HomePage(),
    ),
  ],
);

class _HomePage extends StatelessWidget {
  const _HomePage();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: Text('Aurora', style: theme.textTheme.headlineMedium),
        ),
      ),
    );
  }
}
