// Release parameters for Google Play (docs/preparacion_google_play/ELIMINACION_CUENTA_FLUTTER.md):
//
//   ACCOUNT_DELETION_ENABLED=true
//   ACCOUNT_DELETION_WEB_URL=https://koralabs.fit/eliminar-cuenta.html
//   PRIVACY_POLICY_URL=https://koralabs.fit/privacidad.html
//   KORA_ENV=production   (backend: only https://api.koralabs.fit, never localhost nor staging)
//
// `tool/release/verificar_parametros_play.sh` runs this file with those `--dart-define` values and
// KORA_PLAY_PARAMETERS_CHECK=true: it proves that Flutter's compiler hands them to the app and that the
// deletion stays visible, without building or publishing anything. Without them (CI) only the defaults run.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/core/api/api_config.dart';
import 'package:fitsense_mobile/core/config/app_links.dart';
import 'package:fitsense_mobile/core/config/kora_environment.dart';
import 'account_deletion_test.dart' show pumpDeletion, userKeys;
import 'participation_privacy_test.dart' show openScreen, openDeletion;

const playCheck = bool.fromEnvironment('KORA_PLAY_PARAMETERS_CHECK');

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues(Map.of(userKeys)));

  group('default build (no release parameters)', () {
    test('the deletion is visible by default and no web address is invented', () {
      expect(AppLinks.accountDeletionEnabled, isTrue);
      expect(AppLinks.accountDeletionWebUrl, isEmpty);
    });

    testWidgets('without a web address, the deletion page shows no link', (tester) async {
      await pumpDeletion(tester);
      expect(find.textContaining('solicitar la eliminación sin la app'), findsNothing);
    });
  }, skip: playCheck ? 'release parameters given' : false);

  group('Google Play parameters (tool/release/verificar_parametros_play.sh)', () {
    test('Flutter hands the values to the app: deletion on, public https pages', () {
      // ignore: avoid_print
      print('ACCOUNT_DELETION_ENABLED=${AppLinks.accountDeletionEnabled} · ACCOUNT_DELETION_WEB_URL=${AppLinks.accountDeletionWebUrl} · '
          'PRIVACY_POLICY_URL=${AppLinks.privacyPolicyUrl} · KORA_ENV=${ApiConfig.current.environment?.name} · API=${ApiConfig.current.baseUrl}');
      expect(AppLinks.accountDeletionEnabled, isTrue, reason: 'Google Play requires deleting the account from the app');
      for (final link in [AppLinks.accountDeletionWebUrl, AppLinks.privacyPolicyUrl]) {
        final uri = Uri.parse(link);
        expect(uri.scheme, 'https', reason: link);
        expect(ApiConfig.isLocalHost(uri.host), isFalse, reason: link);
      }
      expect(Uri.parse(AppLinks.accountDeletionWebUrl).path, endsWith('.html'),
          reason: 'the landing has no clean URLs: /eliminar-cuenta (without .html) answers 404');
    });

    testWidgets('«Eliminar mi cuenta y mis datos personales» is visible in «Participación y privacidad»', (tester) async {
      await openScreen(tester);
      expect(openDeletion, findsOneWidget);
      expect(find.byKey(const Key('deletion-unavailable')), findsNothing);
    });

    testWidgets('the deletion page offers the web page and the privacy policy, signed in or not', (tester) async {
      await pumpDeletion(tester);
      expect(find.text(AppLinks.accountDeletionWebUrl), findsOneWidget);
      expect(find.text(AppLinks.privacyPolicyUrl), findsOneWidget);
      await pumpDeletion(tester, signedIn: false);
      expect(find.text(AppLinks.accountDeletionWebUrl), findsOneWidget, reason: 'without a session, the web page is the way');
    });

    test('the environment is production and the backend is only https://api.koralabs.fit', () {
      expect(ApiConfig.current.isValid, isTrue, reason: ApiConfig.current.problem);
      expect(ApiConfig.current.environment, KoraEnvironment.production);
      expect(ApiConfig.current.baseUrl, 'https://api.koralabs.fit/api/v1');
    });

    test('a staging backend is never accepted by the production build', () {
      for (final other in [KoraEnvironment.stagingApiBaseUrl, 'https://kora-backend-staging.onrender.com', 'https://staging.example.org']) {
        expect(ApiConfig.forEnvironment(environment: 'production', defined: other, release: true, web: false, platform: TargetPlatform.android).isValid,
            isFalse, reason: other);
      }
    });

    test('a release with localhost as the backend is always refused', () {
      for (final local in ['http://localhost:8080/api/v1', 'https://localhost/api/v1', 'https://10.0.2.2/api/v1', 'https://192.168.1.20/api/v1']) {
        expect(ApiConfig.resolve(defined: local, release: true, web: false, platform: TargetPlatform.android).isValid, isFalse, reason: local);
      }
    });
  }, skip: playCheck ? false : 'run tool/release/verificar_parametros_play.sh');
}
