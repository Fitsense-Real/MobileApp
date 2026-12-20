// The three environments of Kora (KORA_ENV): generation (local backend), develop (only the Render staging API)
// and production (only https://api.koralabs.fit). No environment falls back to another one, an invalid URL is
// refused, and a session obtained from one backend is never reused with another.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitsense_mobile/app/app.dart' show StagingRibbon;
import 'package:fitsense_mobile/core/api/api_config.dart';
import 'package:fitsense_mobile/core/config/app_links.dart';
import 'package:fitsense_mobile/core/config/kora_environment.dart';
import 'package:fitsense_mobile/core/storage/storage_partition.dart';
import 'package:fitsense_mobile/core/storage/token_storage.dart';

const render = 'https://kora-backend-staging.onrender.com';

/// Set by tool/staging/verificar_parametros_staging.sh (KORA_ENV=develop and the Render URL).
const stagingCheck = bool.fromEnvironment('KORA_STAGING_CHECK');
const production = 'https://api.koralabs.fit/api/v1';

ApiConfig config(String env, [String url = '', bool release = true, bool web = false, TargetPlatform platform = TargetPlatform.android, bool insecure = false]) =>
    ApiConfig.forEnvironment(environment: env, defined: url, release: release, web: web, platform: platform, allowInsecure: insecure);

void main() {
  group('generation: the local backend, as always', () {
    test('without KORA_ENV a debug build is generation, on the local backend (10.0.2.2 on the emulator)', () {
      final c = config('', '', false);
      expect(c.environment, KoraEnvironment.generation);
      expect(c.baseUrl, 'http://10.0.2.2:8080/api/v1');
      expect(config('', '', false, true).baseUrl, 'http://localhost:8080/api/v1');
      expect(config('', '', false, false, TargetPlatform.iOS).baseUrl, 'http://localhost:8080/api/v1');
    });

    test('an explicit local address (adb reverse, LAN) is used as given, HTTP included', () {
      expect(config('generation', 'http://localhost:8080/api/v1', false).baseUrl, 'http://localhost:8080/api/v1');
      expect(config('generation', 'http://192.168.1.20:8080/api/v1', false).baseUrl, 'http://192.168.1.20:8080/api/v1');
    });

    test('a release build is never generation (except local web evaluation with ALLOW_INSECURE_API)', () {
      expect(config('generation', 'http://localhost:8080/api/v1').isValid, isFalse);
      expect(config('generation', 'http://localhost:8080/api/v1', true, true, TargetPlatform.android, true).isValid, isTrue);
    });
  });

  group('develop: only the HTTPS backend on Render', () {
    test('a public HTTPS URL is used; the /api/v1 prefix is added once, never doubled', () {
      expect(config('develop', render).baseUrl, '$render/api/v1');
      expect(config('develop', '$render/').baseUrl, '$render/api/v1');
      expect(config('develop', '$render/api/v1').baseUrl, '$render/api/v1');
      expect(config('develop', '$render/api/v1/').baseUrl, '$render/api/v1');
      expect(config('develop', render).environment, KoraEnvironment.develop);
    });

    test('without API_BASE_URL it uses its own Render API: never production nor a local backend', () {
      for (final release in [true, false]) {
        final c = config('develop', '', release);
        expect(c.isValid, isTrue);
        expect(c.baseUrl, KoraEnvironment.stagingApiBaseUrl);
        expect(c.baseUrl, isNot(KoraEnvironment.productionApiBaseUrl));
      }
    });

    test('any other HTTPS backend is refused: develop talks only to kora-backend-staging.onrender.com', () {
      for (final url in ['https://kora-backend-develop.onrender.com', 'https://otro.onrender.com/api/v1', 'https://staging.example.org']) {
        final c = config('develop', url);
        expect(c.isValid, isFalse, reason: url);
        expect(c.problem, contains(KoraEnvironment.stagingApiBaseUrl), reason: url);
      }
    });

    test('HTTP, local, emulator and private addresses are refused, also in a debug build', () {
      for (final url in ['http://kora-backend-staging.onrender.com', 'https://localhost:8080', 'https://10.0.2.2:8080/api/v1', 'https://192.168.1.20/api/v1', 'https://127.0.0.1']) {
        expect(config('develop', url).isValid, isFalse, reason: url);
        expect(config('develop', url, false).isValid, isFalse, reason: '$url (debug)');
      }
    });

    test('the production API is never accepted by the staging build', () {
      for (final url in ['https://api.koralabs.fit', production, 'https://koralabs.fit/api/v1', 'https://www.koralabs.fit']) {
        final c = config('develop', url);
        expect(c.isValid, isFalse, reason: url);
        expect(c.problem, contains('producción'));
      }
    });

    test('push stays off in staging (no Firebase app for pe.fit.kora.staging, no notifications to real users)', () {
      expect(KoraEnvironment.develop.pushEnabled, isFalse);
      expect(KoraEnvironment.production.pushEnabled, isTrue);
      expect(KoraEnvironment.generation.pushEnabled, isTrue);
    });
  });

  group('production: only https://api.koralabs.fit', () {
    test('without API_BASE_URL it uses the production API', () {
      final c = config('production');
      expect(c.environment, KoraEnvironment.production);
      expect(c.baseUrl, production);
    });

    test('the same address given explicitly is accepted, in any of its forms', () {
      for (final url in ['https://api.koralabs.fit', 'https://api.koralabs.fit/', production, '$production/']) {
        expect(config('production', url).baseUrl, production, reason: url);
      }
    });

    test('any other backend (staging, local, HTTP) is refused: no fallback to staging', () {
      for (final url in ['$render/api/v1', 'http://api.koralabs.fit/api/v1', 'http://localhost:8080/api/v1', 'https://api.koralabs.fit.evil.example']) {
        final c = config('production', url);
        expect(c.isValid, isFalse, reason: url);
        expect(c.baseUrl, isEmpty, reason: url);
      }
    });

    test('the compile-time production path (ApiConfig.forProduction) applies the same rules', () {
      expect(ApiConfig.forProduction('').baseUrl, production);
      expect(ApiConfig.forProduction('').environment, KoraEnvironment.production);
      expect(ApiConfig.forProduction('https://api.koralabs.fit').baseUrl, production);
      for (final url in ['$render/api/v1', 'http://localhost:8080/api/v1', 'http://10.0.2.2:8080/api/v1']) {
        expect(ApiConfig.forProduction(url).isValid, isFalse, reason: url);
      }
    });
  });

  group('explicit selection', () {
    test('a release build without KORA_ENV does not start: it never guesses an environment', () {
      final c = config('', production);
      expect(c.isValid, isFalse);
      expect(c.problem, contains('KORA_ENV'));
    });

    test('an unknown environment is refused (the Git branch is never a value)', () {
      for (final env in ['staging', 'main', 'prod', 'dev']) {
        expect(config(env, render).isValid, isFalse, reason: env);
      }
    });

    test('invalid URLs are refused', () {
      for (final url in ['kora-backend-staging.onrender.com', 'https://', '::nonsense::']) {
        expect(config('develop', url).isValid, isFalse, reason: url);
      }
    });

    // The environment of this test run is the KORA_ENV it was compiled with:
    // generation without it (plain `flutter test`), production with
    // `--dart-define=KORA_ENV=production` (CI, before the definitive build).
    test('this test build uses the KORA_ENV it was compiled with (generation without one)', () {
      const given = String.fromEnvironment('KORA_ENV');
      final expected = given.isEmpty ? KoraEnvironment.generation : KoraEnvironment.parse(given);
      expect(ApiConfig.current.environment, expected);
      if (expected == KoraEnvironment.production) expect(ApiConfig.current.baseUrl, KoraEnvironment.productionApiBaseUrl);
    }, skip: stagingCheck ? 'staging parameters given' : false);
  });

  group('deletion web page per environment', () {
    test('staging never links the production deletion page; a staging page is kept; production keeps its page', () {
      const prod = 'https://koralabs.fit/eliminar-cuenta.html';
      expect(AppLinks.deletionWebUrlFor(KoraEnvironment.develop, prod), isEmpty);
      expect(AppLinks.deletionWebUrlFor(KoraEnvironment.develop, 'https://www.koralabs.fit/eliminar-cuenta.html'), isEmpty);
      expect(AppLinks.deletionWebUrlFor(KoraEnvironment.develop, 'https://pruebas.example.org/eliminar-cuenta.html'), 'https://pruebas.example.org/eliminar-cuenta.html');
      expect(AppLinks.deletionWebUrlFor(KoraEnvironment.production, prod), prod);
      expect(AppLinks.deletionWebUrlFor(KoraEnvironment.generation, prod), prod);
    });
  });

  group('sessions never cross environments', () {
    final stagingScope = KoraEnvironment.develop.storageScope('$render/api/v1');
    final productionScope = KoraEnvironment.production.storageScope(production);

    test('each environment has its own scope; generation is one scope whatever the local address', () {
      expect(stagingScope, isNot(productionScope));
      expect(KoraEnvironment.generation.storageScope('http://10.0.2.2:8080/api/v1'), KoraEnvironment.generation.storageScope('http://localhost:8080/api/v1'));
      expect(KoraEnvironment.develop.storageScope('https://a.onrender.com/api/v1'), isNot(KoraEnvironment.develop.storageScope('https://b.onrender.com/api/v1')));
    });

    test('a JWT and local data from staging are deleted before production starts', () async {
      FlutterSecureStorage.setMockInitialValues({
        StoragePartition.scopeKey: stagingScope,
        'access_token': 'jwt-de-staging',
        'kora_pending_results_7': '[{"sessionId":1}]',
        'kora_welcome_7': '{}',
      });
      expect(await const StoragePartition().ensure(productionScope), isTrue);
      expect(await TokenStorage.getToken(), isNull, reason: 'the staging token is never sent to production');
      final left = await const FlutterSecureStorage().readAll();
      expect(left, {StoragePartition.scopeKey: productionScope}, reason: 'nothing of user 7 in staging reaches user 7 in production');
    });

    test('the other way round: a production session is not reused by staging', () async {
      FlutterSecureStorage.setMockInitialValues({StoragePartition.scopeKey: productionScope, 'access_token': 'jwt-de-produccion'});
      expect(await const StoragePartition().ensure(stagingScope), isTrue);
      expect(await TokenStorage.getToken(), isNull);
    });

    test('the same environment keeps its session (restoring it works as before)', () async {
      FlutterSecureStorage.setMockInitialValues({StoragePartition.scopeKey: productionScope, 'access_token': 'jwt', 'kora_favorites_7': '[3]'});
      expect(await const StoragePartition().ensure(productionScope), isFalse);
      expect(await TokenStorage.getToken(), 'jwt');
      expect((await const FlutterSecureStorage().readAll())['kora_favorites_7'], '[3]');
    });

    test('an installation from before the partition keeps its data and is tied to the current environment', () async {
      FlutterSecureStorage.setMockInitialValues({'access_token': 'jwt', 'kora_pending_results_7': '[{"sessionId":1}]'});
      expect(await const StoragePartition().ensure(productionScope), isFalse, reason: 'pending results are never lost on an update');
      final left = await const FlutterSecureStorage().readAll();
      expect(left['access_token'], 'jwt');
      expect(left[StoragePartition.scopeKey], productionScope);
      // From now on, another environment would start clean.
      expect(await const StoragePartition().ensure(stagingScope), isTrue);
      expect(await TokenStorage.getToken(), isNull);
    });
  });

  group('the staging build is recognisable', () {
    for (final env in KoraEnvironment.values) {
      testWidgets('${env.name}: ${env == KoraEnvironment.develop ? 'shows' : 'no'} «PRUEBAS» ribbon', (tester) async {
        await tester.pumpWidget(MaterialApp(home: StagingRibbon(environment: env, child: const Scaffold(body: Text('Kora')))));
        expect(find.text('Kora'), findsOneWidget);
        expect(find.byWidgetPredicate((w) => w is Banner && w.message == 'PRUEBAS'), env == KoraEnvironment.develop ? findsOneWidget : findsNothing);
      });
    }
  });

  group('staging build parameters (tool/staging/verificar_parametros_staging.sh)', () {
    test('Flutter hands KORA_ENV=develop to the app: the Render staging API, HTTPS, not production, push off', () {
      final c = ApiConfig.current;
      // ignore: avoid_print
      print('KORA_ENV=${c.environment?.name} · API=${c.baseUrl} · push=${c.environment?.pushEnabled} · enlace web de eliminación="${AppLinks.accountDeletionWebUrl}"');
      expect(c.isValid, isTrue, reason: c.problem);
      expect(c.environment, KoraEnvironment.develop);
      expect(c.baseUrl, KoraEnvironment.stagingApiBaseUrl);
      expect(Uri.parse(c.baseUrl).scheme, 'https');
      expect(KoraEnvironment.isProductionHost(Uri.parse(c.baseUrl).host), isFalse);
      expect(c.environment!.pushEnabled, isFalse);
      expect(KoraEnvironment.isProductionHost(Uri.tryParse(AppLinks.accountDeletionWebUrl)?.host ?? ''), isFalse,
          reason: 'never the production deletion page');
    });
  }, skip: stagingCheck ? false : 'run tool/staging/verificar_parametros_staging.sh');
}
