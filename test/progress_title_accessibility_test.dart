// Progreso with large text: «Tu Evolución» is never broken inside a word (at 200 % on 320 px it was
// drawn as «Evolució» / «n»: the word, 246 px wide, did not fit the 228 px left beside the refresh
// button). The title keeps the size the person chose, nothing overlaps or overflows, and the rest of
// the screen (cards, adherence, week selector, bottom bar) keeps working. App fonts are loaded:
// word widths need them.
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'kapi_navigation_accessibility_test.dart' show expectNoSplitWord;
import 'kapi_real_data_test.dart';

const progressSizes = [
  (Size(320, 640), 1.0),
  (Size(320, 640), 2.0),
  (Size(375, 667), 2.0),
  (Size(390, 844), 2.0),
  (Size(844, 390), 2.0),
  (Size(640, 320), 1.6),
];

/// The dashboard on Progreso, after closing Kapi's replay (the same real data as the tour).
Future<Account> openProgress(WidgetTester tester, Size size, double scale) async {
  final account = Account(plan: planJson(), metrics: metricsJson());
  await pump(tester, account, size: size, textScale: scale);
  await tester.tap(find.byKey(const Key('tour-close')));
  await settle(tester);
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Progreso')).first);
  await settle(tester);
  return account;
}

void main() {
  setUpAll(loadFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (size, scale) in progressSizes) {
    testWidgets('$size, text ${(scale * 100).round()} %: «Tu Evolución» whole, nothing overlaps, Progreso still works', (tester) async {
      final account = await openProgress(tester, size, scale);
      expect(tester.takeException(), isNull, reason: 'no overflow');
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;

      // 1. The title reads «Tu Evolución»: no word split, the size the person chose, inside the screen.
      final title = find.text('Tu Evolución');
      expect(title, findsOneWidget);
      expectNoSplitWord(tester, title, '«Tu Evolución»');
      expect(tester.renderObject<RenderParagraph>(find.descendant(of: title, matching: find.byType(RichText))).textScaler.scale(10), closeTo(10 * scale, 0.01),
          reason: 'the title is not reduced');
      final titleRect = tester.getRect(title);
      expect(titleRect.left >= 0 && titleRect.right <= view.width, isTrue, reason: 'no horizontal overflow: $titleRect');

      // 6. The refresh button is reachable, never over the title, and works.
      final refresh = find.byTooltip('Actualizar datos');
      expect(refresh.hitTestable(), findsOneWidget);
      expect(tester.getRect(refresh).overlaps(titleRect), isFalse, reason: 'the button never overlaps the title');
      final loads = account.count('/users/me/metrics/weekly');
      await tester.tap(refresh);
      await settle(tester);
      expect(account.count('/users/me/metrics/weekly'), greaterThan(loads), reason: '«Actualizar datos» reloads the metrics');

      // 2. The bottom bar keeps «Progreso» whole.
      expectNoSplitWord(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text('Progreso')), '«Progreso» in the bar');

      // 3. The cards stay inside the content column, aligned with the title row, and never overlap
      //    (one column on phones in portrait, as wide as the title row).
      final cards = find.byWidgetPredicate(
          (w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).borderRadius == BorderRadius.circular(30),
          skipOffstage: false);
      expect(cards, findsWidgets);
      final heading = tester.getRect(find.byType(TabHeading));
      final rects = [for (final card in tester.widgetList(cards)) tester.getRect(find.byWidget(card, skipOffstage: false))];
      for (final rect in rects) {
        expect(rect.left >= heading.left - 0.5 && rect.right <= heading.right + 0.5, isTrue, reason: 'card $rect inside $heading');
        if (size.width < size.height) {
          expect(rect.left, closeTo(heading.left, 0.5), reason: 'cards aligned with the title');
          expect(rect.right, closeTo(heading.right, 0.5), reason: 'cards as wide as the title row');
        }
      }
      for (var a = 0; a < rects.length; a++) {
        for (var b = a + 1; b < rects.length; b++) {
          final overlap = rects[a].intersect(rects[b]);
          final nested = overlap == rects[a] || overlap == rects[b];
          if (!nested) expect(overlap.width <= 0 || overlap.height <= 0, isTrue, reason: 'cards never overlap: ${rects[a]} ${rects[b]}');
        }
      }

      // 4. The adherence percentage is shown whole.
      final pct = find.text('66.7%', skipOffstage: false);
      await tester.ensureVisible(pct.first);
      await settle(tester);
      expectNoSplitWord(tester, find.text('66.7%'), 'the adherence');
      expect(tester.getRect(find.text('66.7%').first).right, lessThanOrEqualTo(view.width), reason: 'the percentage is not cut');

      // 5. The week selector works.
      final week = find.text('Semana del 16/11/2026', skipOffstage: false);
      await tester.ensureVisible(week.first);
      await settle(tester);
      await tester.tap(find.text('Semana del 16/11/2026').first);
      await settle(tester);
      await tester.tap(find.text('Semana del 09/11/2026').last);
      await settle(tester);
      expect(find.text('37.5%', skipOffstage: false), findsWidgets, reason: 'the week chosen is shown');
      expect(tester.takeException(), isNull);
      expect(account.writes, isEmpty);
    });
  }

  testWidgets('every tab title with a button: no word split at 320 px with text at 200 %', (tester) async {
    await openProgress(tester, const Size(320, 640), 2);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Rutinas')).first);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expectNoSplitWord(tester, find.text('Rutinas').first, '«Rutinas»');
    expect(find.byTooltip('Buscar rutinas').hitTestable(), findsOneWidget);
  });
}
