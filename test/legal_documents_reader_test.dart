// Legal documents as Kora downloads them from koralabs.fit (terms, privacy policy, informed consent): the reader
// shows only the document, read by the page's HTML structure, never the site's navigation. Fixtures: copies of the
// public pages (test/fixtures/koralabs, Fitsense-Real/LandingPage 716a1de); versions come from the backend.
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:fitsense_mobile/app/router/app_routes.dart';
import 'package:fitsense_mobile/core/providers/dio_provider.dart';
import 'package:fitsense_mobile/features/authentication/presentation/pages/register_page.dart';
import 'package:fitsense_mobile/features/consents/data/consents_repository.dart';
import 'package:fitsense_mobile/features/consents/data/document_text_repository.dart';
import 'package:fitsense_mobile/features/consents/domain/legal_documents.dart';
import 'package:fitsense_mobile/features/consents/presentation/document_reader_page.dart';
import 'package:fitsense_mobile/shared/theme/app_theme.dart';
import 'support/fake_backend.dart';

String page(String name) => File('test/fixtures/koralabs/$name.html').readAsStringSync();
const pages = {'terminos': ConsentType.termsOfService, 'privacidad': ConsentType.privacyPolicy, 'consentimiento': ConsentType.studyParticipation};
String urlOf(String name) => 'https://www.koralabs.fit/$name.html';
LegalContent read(String name) => DocumentTextRepository.content(page(name), baseUrl: urlOf(name));

/// The part of the page the site's author marked as the document (main > article), as plain words.
String articleOf(String html) => html.substring(html.indexOf('<article'), html.indexOf('</article>'));
List<String> tagTexts(String html, String tag) => [
      for (final m in RegExp('<$tag[^>]*>([\\s\\S]*?)</$tag>').allMatches(html))
        DocumentTextRepository.plainText(m[1]!).replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r' \(([^)]*)\)'), '').trim(),
    ];

/// Serves each page with the given body, like the web host.
class Site implements HttpClientAdapter {
  Site(this.bodies);
  final Map<String, String> bodies;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    final name = bodies.keys.firstWhere((k) => options.uri.path.contains(k), orElse: () => '');
    if (name.isEmpty) return ResponseBody.fromString('Not Found', 404);
    return ResponseBody.fromBytes(utf8.encode(bodies[name]!), 200, headers: {Headers.contentTypeHeader: ['text/html; charset=utf-8']});
  }

  @override
  void close({bool force = false}) {}
}

Future<void> loadFonts() async {
  final font = FontLoader('Poppins');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    font.addFont(rootBundle.load('assets/fonts/Poppins-$w.ttf'));
  }
  await font.load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(loadFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('the three real pages: only the document', () {
    for (final name in pages.keys) {
      test('$name: no skip link, language links, site menu, logo, «Volver al inicio» or footer', () {
        final c = read(name);
        final all = c.text;
        for (final chrome in ['Saltar al contenido', 'Volver al inicio', 'kora (', '(./)', '(terminos.html)', 'en/terms', 'Tu semana', 'Cómo funciona',
            'Descubre', 'Preguntas', 'Pequeños pasos', '© 2026', 'Otros documentos', 'ES,', 'English']) {
          expect(all, isNot(contains(chrome)), reason: '$name shows «$chrome»');
        }
        expect(c.blocks.where((b) => b.text == 'ES' || b.text == 'EN'), isEmpty, reason: 'language links');
        expect(all.split('\n').first, isNot('kora'));
      });

      test('$name: starts with the document: its title, its date line, then the first section', () {
        final c = read(name);
        final h1 = tagTexts(page(name), 'h1').single;
        expect(c.title, h1);
        expect(c.blocks.first.meta, isTrue);
        expect(c.blocks.first.text, startsWith('Última actualización: '));
        final meta = RegExp(r'<p class="legal__meta">([^<]*)</p>').firstMatch(page(name))![1]!;
        expect(c.blocks.first.text, meta);
      });

      test('$name: no empty bullets and no repeated headings', () {
        final c = read(name);
        expect(c.blocks.where((b) => b.text.trim().isEmpty || RegExp(r'^[•·\-–—\s]*$').hasMatch(b.text)), isEmpty);
        expect(c.blocks.where((b) => b.heading && b.text == c.title), isEmpty, reason: 'the title is shown once');
        for (var i = 1; i < c.blocks.length; i++) {
          expect(c.blocks[i].heading && c.blocks[i - 1].heading && c.blocks[i].text == c.blocks[i - 1].text, isFalse);
        }
      });

      test('$name: the whole document, nothing lost: every section, paragraph and list item, in order', () {
        final c = read(name);
        final article = articleOf(page(name)).replaceAll(RegExp(r'<nav[\s\S]*?</nav>'), '');
        String norm(String t) => t.replaceAll(RegExp(r' \(([^)]*)\)'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
        expect([for (final b in c.blocks.where((b) => b.heading)) b.text], tagTexts(article, 'h2'), reason: 'every section, in order');
        final paragraphs = [for (final b in c.blocks.where((b) => !b.heading && !b.listItem)) norm(b.text)];
        expect(paragraphs, tagTexts(article, 'p'), reason: 'paragraphs complete and not merged');
        final items = [for (final b in c.blocks.where((b) => b.listItem)) norm(b.text)];
        expect(items, tagTexts(article, 'li'), reason: 'list items complete');
        expect(c.blocks.where((b) => b.listItem).every((b) => b.marker == '•'), isTrue, reason: 'their lists are bulleted');
      });

      test('$name: special characters are kept exactly', () {
        final all = read(name).text;
        for (final ch in ['á', 'é', 'í', 'ó', 'ú', 'ñ']) {
          expect(all, contains(ch));
        }
        expect(all, isNot(contains('&')), reason: 'no undecoded entity');
      });
    }

    test('the links needed to exercise rights or contact are kept, with their address', () {
      expect(read('terminos').text, contains('Avísanos a support@koralabs.fit si crees'));
      expect(read('terminos').text, contains('la Política de privacidad (https://www.koralabs.fit/privacidad.html)'));
      expect(read('terminos').text, contains('consentimiento informado (https://www.koralabs.fit/consentimiento.html)'));
      expect(read('privacidad').text, contains('escríbenos a support@koralabs.fit'));
      expect(read('consentimiento').text, contains('support@koralabs.fit'));
      expect(read('privacidad').text, contains('koralabs.fit'), reason: 'a link whose words are its address is shown once');
      expect(read('privacidad').text, isNot(contains('koralabs.fit (https://koralabs.fit)')));
    });
  });

  group('robust to page changes', () {
    test('a numbered list keeps its numbers, its start and its nesting', () {
      final c = DocumentTextRepository.content('<main><article><h1>Doc</h1><ol start="3"><li>Tres</li><li>Cuatro<ul><li>a</li><li></li></ul></li></ol>'
          '<ol type="a"><li>uno</li><li value="5">cinco</li></ol></article></main>');
      expect([for (final b in c.blocks) '${'  ' * b.level}${b.marker} ${b.text}'], ['3. Tres', '4. Cuatro', '  • a', 'a. uno', 'e. cinco']);
    });

    test('a new menu in the header, a second language switch and a hidden block never appear', () {
      final changed = page('terminos')
          .replaceFirst('<a class="btn btn--small" href="./">Volver al inicio</a>', '<a href="./blog">Blog</a><a href="./precios">Precios</a><a href="./">Volver al inicio</a>')
          .replaceFirst('<h1>', '<nav class="lang"><a href="en/terms.html">EN</a></nav><div hidden>Borrador interno</div><h1>');
      final c = DocumentTextRepository.content(changed, baseUrl: urlOf('terminos'));
      for (final word in ['Blog', 'Precios', 'Volver al inicio', 'Borrador interno']) {
        expect(c.text, isNot(contains(word)));
      }
      expect(c.blocks.where((b) => b.heading), hasLength(14), reason: 'no section lost');
    });

    test('a page whose document cannot be told apart is refused, not shown with its menus', () {
      const noMain = '<html><body><header class="nav"><a class="logo" href="./">kora</a><nav><a href="./">Inicio</a></nav></header>'
          '<h1>Términos</h1><p>Texto.</p><footer><a href="./">Inicio</a></footer></body></html>';
      expect(() => DocumentTextRepository.content(noMain), throwsA(isA<FormatException>().having((e) => e.message, 'message', LegalHtml.notIdentified)));
      expect(() => DocumentTextRepository.content('<main><article><nav><a href="./">Inicio</a></nav></article></main>'), throwsFormatException,
          reason: 'only navigation: no document');
      expect(DocumentTextRepository.content('<h1>Doc</h1><p>Un documento simple, sin sitio alrededor.</p>').blocks.single.text,
          'Un documento simple, sin sitio alrededor.', reason: 'a plain document without site chrome is still shown');
    });
  });

  Future<void> openReader(WidgetTester tester, String name, {Size size = const Size(390, 844), double textScale = 1, Map<String, String>? bodies}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [documentTextRepositoryProvider.overrideWithValue(DocumentTextRepository(Dio()..httpClientAdapter = Site(bodies ?? {name: page(name)})))],
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
        child: MaterialApp(theme: AppTheme.light, home: const Scaffold(body: SizedBox())),
      ),
    ));
    DocumentReaderPage.open(tester.element(find.byType(SizedBox).first),
        LegalDocument(type: pages[name]!, title: 'Documento', url: urlOf(name), version: '${pages[name]!.code.substring(0, 1)}-1.0')).ignore();
    await tester.pumpAndSettle();
  }

  group('the reader in Flutter', () {
    for (final name in pages.keys) {
      testWidgets('$name: title, the backend version, the date line, then the sections; no accept button', (tester) async {
        await openReader(tester, name);
        final texts = tester.widgetList<Text>(find.descendant(of: find.byType(ListView), matching: find.byType(Text))).map((t) => t.data).take(4).toList();
        final c = read(name);
        expect(texts[0], c.title);
        expect(texts[1], 'Versión ${pages[name]!.code.substring(0, 1)}-1.0', reason: 'the version comes from the backend, never from the page');
        expect(texts[2], startsWith('Última actualización:'));
        expect(find.textContaining('Saltar al contenido'), findsNothing);
        expect(find.text('ES'), findsNothing);
        for (final none in [FilledButton, ElevatedButton, OutlinedButton, Checkbox]) {
          expect(find.descendant(of: find.byType(DocumentReaderPage), matching: find.byType(none)), findsNothing);
        }
      });
    }

    for (final (size, scale) in [(const Size(320, 568), 1.0), (const Size(320, 568), 2.0), (const Size(568, 320), 2.0)]) {
      testWidgets('consent at $size, text ${(scale * 100).round()} %: no overflow, the long title not split, readable to the end', (tester) async {
        await openReader(tester, 'consentimiento', size: size, textScale: scale);
        expect(tester.takeException(), isNull);
        final title = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.descendant(of: find.byType(ListView), matching: find.text(read('consentimiento').title!)), matching: find.byType(RichText)));
        expect(title.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(title.size.width + 0.5), reason: 'a word of the title would be split');
        final last = read('consentimiento').blocks.last.text;
        final scrollable = find.descendant(of: find.byType(DocumentReaderPage), matching: find.byType(Scrollable)).first;
        for (var i = 0; i < 80 && find.text(last).evaluate().isEmpty; i++) {
          await tester.drag(scrollable, const Offset(0, -2500));
          await tester.pumpAndSettle();
        }
        expect(find.text(last), findsOneWidget, reason: 'the whole document can be read');
        expect(find.byTooltip('Volver').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sign-up with the real pages', () {
    Map<String, dynamic> published() => {
          'enforcedOnSignup': true, 'privacyRecord': 'ACEPTACION',
          'documents': [
            for (final (t, v, n) in [('TERMS_OF_SERVICE', 'T-1.0', 'terminos'), ('PRIVACY_POLICY', 'P-1.0', 'privacidad'), ('STUDY_PARTICIPATION', 'C-1.0', 'consentimiento')])
              {'type': t, 'version': v, 'title': 'x', 'url': urlOf(n), 'status': 'PUBLISHED', 'effectiveFrom': '2026-11-29', 'requiredForSignup': true},
          ],
        };

    Future<ScriptedBackend> openSignUp(WidgetTester tester, Map<String, String> bodies) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final backend = ScriptedBackend((o) => switch ('${o.method} ${o.path}') {
            'GET /legal-documents' => (status: 200, body: published()),
            'POST /auth/register' => (status: 201, body: userResource()),
            'POST /auth/login' => (status: 200, body: {'userId': 41, 'email': 'ana@audit.local', 'fullName': 'Ana', 'token': 'jwt'}),
            'GET /users/me' => (status: 200, body: userResource()),
            _ => (status: 404, body: apiErrorBody(404, 'No')),
          });
      final router = GoRouter(initialLocation: AppRoutes.register, routes: [
        GoRoute(path: AppRoutes.register, builder: (_, __) => const RegisterPage()),
        GoRoute(path: AppRoutes.accountSetup, builder: (_, __) => const Scaffold(body: Text('Preparando cuenta'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(overrides: [
        dioProvider.overrideWithValue(scriptedDio(backend)),
        documentTextRepositoryProvider.overrideWithValue(DocumentTextRepository(Dio()..httpClientAdapter = Site(bodies))),
      ], child: MaterialApp.router(routerConfig: router, theme: AppTheme.light)));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    Future<void> openDoc(WidgetTester tester, String type, String title) async {
      final sentence = find.byKey(Key('read-$type'));
      await tester.ensureVisible(sentence);
      await tester.pumpAndSettle();
      await tester.tapOnText(find.textRange.ofSubstring(title, descendentOf: sentence));
      await tester.pumpAndSettle();
    }

    testWidgets('opening each real page keeps the form and never ticks its box; the versions sent are the backend ones', (tester) async {
      final backend = await openSignUp(tester, {for (final n in pages.keys) n: page(n)});
      await tester.enterText(find.widgetWithText(TextFormField, 'Nombres'), 'Ana');
      await tester.enterText(find.widgetWithText(TextFormField, 'Apellidos'), 'Prueba');
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo electrónico'), 'ana@audit.local');
      await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'clave-segura-1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar contraseña'), 'clave-segura-1');
      for (final (type, title, key) in [('TERMS_OF_SERVICE', 'Términos y condiciones', 'accept-TERMS_OF_SERVICE'),
          ('PRIVACY_POLICY', 'Política de privacidad', 'accept-PRIVACY_POLICY'), ('STUDY_PARTICIPATION', 'Consentimiento informado', 'accept-study')]) {
        await openDoc(tester, type, title);
        expect(find.textContaining('Última actualización:'), findsOneWidget, reason: '$title is shown');
        await tester.tap(find.byTooltip('Volver').last);
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(find.byKey(Key(key))).value, isFalse, reason: 'opening $title is not accepting it');
        expect(find.widgetWithText(TextFormField, 'ana@audit.local'), findsOneWidget, reason: 'the form is kept');
        await tapKey(tester, key);
      }
      await tester.ensureVisible(find.text('CREAR CUENTA'));
      await tester.tap(find.text('CREAR CUENTA'));
      await tester.pumpAndSettle();
      final body = backend.bodyOf('POST', '/auth/register');
      expect([body['acceptedTermsVersion'], body['acceptedPrivacyVersion'], body['acceptedStudyConsentVersion']], ['T-1.0', 'P-1.0', 'C-1.0']);
    });

    testWidgets('a page whose document cannot be identified cannot be accepted, even ticked without opening it', (tester) async {
      final backend = await openSignUp(tester, {
        'terminos': page('terminos'),
        'privacidad': '<html><body><header class="nav"><nav><a href="./">Inicio</a></nav></header><h1>Privacidad</h1><p>Texto.</p></body></html>',
        'consentimiento': page('consentimiento'),
      });
      await openDoc(tester, 'PRIVACY_POLICY', 'Política de privacidad');
      expect(find.textContaining(LegalHtml.notIdentified), findsOneWidget);
      await tester.tap(find.byTooltip('Volver').last);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byKey(const Key('accept-PRIVACY_POLICY'))).onChanged, isNull, reason: 'not shown = cannot be accepted');
      expect(backend.routes, isNot(contains('POST /auth/register')));
    });
  });
}
