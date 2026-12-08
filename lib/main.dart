import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/config_error_app.dart';
import 'core/api/api_config.dart';
import 'core/storage/storage_partition.dart';

final class Logger extends ProviderObserver {
  @override
  void didAddProvider(
      ProviderObserverContext context,
      Object? value,
      ) {
    debugPrint("Provider agregado: ${context.provider}");
  }

  @override
  void providerDidFail(
      ProviderObserverContext context,
      Object error,
      StackTrace stackTrace,
      ) {
    debugPrint("ERROR EN PROVIDER");
    debugPrint(error.toString());
    debugPrint(stackTrace.toString());
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A build without a valid environment and backend URL never starts the real app.
  final api = ApiConfig.current;
  if (!api.isValid) {
    runApp(ConfigErrorApp(problem: api.problem!));
    return;
  }

  // Never a session (JWT, local data) obtained from another environment's backend.
  await const StoragePartition().ensure(api.environment!.storageScope(api.baseUrl));

  runApp(
    ProviderScope(
      // The provider log prints errors with their details: debug builds only,
      // never in the logcat of a published app.
      observers: [if (kDebugMode) Logger()],
      child: const FitSenseApp(),
    ),
  );
}