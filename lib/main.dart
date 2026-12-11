import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';

Future<void> main() async {
  final core = await bootstrap();
  runApp(
    ProviderScope(
      overrides: [
        appPathsProvider.overrideWithValue(core.paths),
        loggerProvider.overrideWithValue(core.logger),
        settingsStoreProvider.overrideWithValue(core.settings),
        appDbProvider.overrideWithValue(core.db),
      ],
      child: const MangaFlowApp(),
    ),
  );
}
