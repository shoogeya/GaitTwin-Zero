import 'package:material_ui/material_ui.dart';

import '../shared/theme/app_theme.dart';
import 'routes.dart';

class GaitTwinApp extends StatelessWidget {
  const GaitTwinApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'GaitTwin-Zero',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        routerConfig: appRouter,
      );
}
