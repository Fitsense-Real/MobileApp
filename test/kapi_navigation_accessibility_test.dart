// Large text (up to 200 %) on small phones: Kapi's whole message can be read (the card grows and scrolls inside,
// with a visible scrollbar, never under the buttons and never with a smaller text than the person chose), and the
// bottom navigation never splits a label inside a word, keeps its icons aligned and stays usable by screen readers.
// The tour keeps showing the person's real data (PR #40). App fonts are loaded: word widths need them.
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:fitsense_mobile/shared/widgets/kora_ui.dart';
import 'package:fitsense_mobile/features/welcome/presentation/tour/tour_steps.dart';
import 'package:fitsense_mobile/features/welcome/presentation/welcome_tour_page.dart';
import 'kapi_real_data_test.dart';

const sizes = [(Size(320, 640), 1.0), (Size(320, 640), 2.0), (Size(375, 667), 2.0), (Size(640, 320), 1.6), (Size(667, 375), 2.0)];
const navLabels = ['Inicio', 'Rutinas', 'Progreso', 'Perfil'];

bool _letter(String c) => RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9]').hasMatch(c);

/// No word of the text widgets found by [finder] is broken across lines, except at a soft hyphen
/// («entrena-» / «mientos»): checked on the real layout, line by line.
void expectNoSplitWord(WidgetTester tester, Finder finder, String reason) {
  for (final element in finder.evaluate()) {
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: find.byWidget(element.widget), matching: find.byType(RichText)).first);
    final text = paragraph.text.toPlainText();
    // The same layout as on screen: same text, scale and width.
    final painter = TextPainter(text: paragraph.text, textDirection: paragraph.textDirection, textScaler: paragraph.textScaler,
        maxLines: paragraph.maxLines, textAlign: paragraph.textAlign, strutStyle: paragraph.strutStyle, textWidthBasis: paragraph.textWidthBasis,
        textHeightBehavior: paragraph.textHeightBehavior, locale: paragraph.locale)
      ..layout(maxWidth: paragraph.size.width);
    addTearDown(painter.dispose);
    for (var i = 1; i < text.length; i++) {
      if (!_letter(text[i - 1]) || !_letter(text[i])) continue;
      final line = painter.getLineBoundary(TextPosition(offset: i - 1));
      expect(line.end == i, isFalse, reason: '$reason: «${text.replaceAll('\u00AD', '')}» broken after «${text.substring(0, i)}»');
    }
  }
}

void main() {
  setUpAll(loadFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('Kapi with large text: the whole message, the buttons always visible', () {
    for (final (size, scale) in sizes) {
      testWidgets('$size, text ${(scale * 100).round()} %: every step', (tester) async {
        final account = Account(plan: planJson(), metrics: metricsJson());
        final kapi = await pump(tester, account, size: size, textScale: scale);
        for (var i = 0; i < welcomeTourSteps.length; i++) {
          final step = welcomeTourSteps[i];
          expect(tester.takeException(), isNull, reason: 'step ${i + 1}: no overflow');
          final card = find.byType(TourCard);
          final cardRect = tester.getRect(card);
          final view = tester.view.physicalSize / tester.view.devicePixelRatio;
          final padding = MediaQueryData.fromView(tester.view).padding;
          expect(cardRect.top >= padding.top - 0.5 && cardRect.bottom <= view.height - padding.bottom + 0.5, isTrue,
              reason: 'step ${i + 1}: the card stays clear of the Android status and navigation bars');
          // The message is shown with the size the person chose: never reduced to hide a problem.
          final message = find.descendant(of: card, matching: find.textContaining(step.title));
          expect(MediaQuery.textScalerOf(tester.element(message.first)).scale(10), closeTo(10 * scale, 0.01), reason: 'step ${i + 1}: text not reduced');
          // The buttons are always there and nothing is drawn over them.
          final next = find.descendant(of: card, matching: find.byType(FilledButton));
          expect(next.hitTestable(), findsOneWidget, reason: 'step ${i + 1}: «Siguiente» reachable');
          final scroll = find.descendant(of: card, matching: find.byType(Scrollable)).first;
          final scrollRect = tester.getRect(scroll);
          expect(scrollRect.bottom, lessThanOrEqualTo(tester.getRect(next).top + 0.5), reason: 'step ${i + 1}: the message never goes under the buttons');
          // The whole message can be read: when it is longer than the card, it scrolls with a visible scrollbar.
          final position = tester.state<ScrollableState>(scroll).position;
          if (position.maxScrollExtent > 0) {
            expect(find.descendant(of: card, matching: find.byType(Scrollbar)), findsOneWidget, reason: 'step ${i + 1}: a long message shows it scrolls');
            expect(tester.widget<Scrollbar>(find.descendant(of: card, matching: find.byType(Scrollbar))).thumbVisibility, isTrue);
            position.jumpTo(position.maxScrollExtent);
            await tester.pump();
          }
          final texts = {step.message, ?step.replayMessage, ?step.messageWithData};
          final body = find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is Text && texts.contains(w.data)));
          expect(body, findsOneWidget, reason: 'step ${i + 1}: Kapi\'s message');
          expect(tester.getRect(body).bottom, lessThanOrEqualTo(scrollRect.bottom + 0.5), reason: 'step ${i + 1}: the end of the message can be reached');
          // No word of Kapi's texts is split.
          expectNoSplitWord(tester, find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is Text && (w.data ?? '').length > 12)), 'step ${i + 1}: a word is split');
          // «Atrás» is reachable and announced by screen readers (an icon with its label when the text is very large).
          if (i > 0) {
            final back = scale >= 1.6 ? find.descendant(of: card, matching: find.byTooltip('Atrás')) : find.descendant(of: card, matching: find.text('Atrás'));
            expect(back.hitTestable(), findsOneWidget, reason: 'step ${i + 1}: «Atrás» reachable');
          }
          if (i < welcomeTourSteps.length - 1) await kapi.next();
        }
        expect(account.writes, isEmpty);
      });
    }

    testWidgets('phone in dark mode: Kora stays in its light theme, the card is legible and nothing breaks', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final account = Account(plan: planJson(), metrics: metricsJson());
      final kapi = await pump(tester, account, size: const Size(320, 640), textScale: 2);
      for (var i = 0; i < welcomeTourSteps.length; i++) {
        expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
        final material = tester.widget<Material>(find.descendant(of: find.byType(TourCard), matching: find.byType(Material)).first);
        expect(material.color, Kora.ivory, reason: 'the card keeps its ivory background with dark text');
        if (i < welcomeTourSteps.length - 1) await kapi.next();
      }
    });
  });

  group('bottom navigation with large text', () {
    for (final (size, scale) in [...sizes, (const Size(320, 640), 1.3), (const Size(375, 667), 1.5)]) {
      testWidgets('$size, text ${(scale * 100).round()} %: no label split inside a word, icons aligned, labels for screen readers', (tester) async {
        final handle = tester.ensureSemantics();
        final account = Account(plan: planJson(), metrics: metricsJson());
        await pump(tester, account, size: size, textScale: scale);
        await tester.tap(find.byKey(const Key('tour-close')));
        await settle(tester);
        expect(find.byType(DashboardPage), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'no overflow in the bar');
        final bar = find.byType(NavigationBar);
        final iconCenters = <double>[];
        for (final label in navLabels) {
          final text = find.descendant(of: bar, matching: find.text(label));
          expect(text, findsWidgets, reason: '«$label» keeps its visible label');
          expectNoSplitWord(tester, text, '«$label» is split inside the word');
          final destination = find.ancestor(of: text.first, matching: find.byType(NavigationDestination));
          iconCenters.add(tester.getCenter(find.descendant(of: destination, matching: find.byType(Icon)).first).dy);
          expect(find.bySemanticsLabel(RegExp('^$label')), findsWidgets, reason: '«$label» is announced by screen readers');
        }
        expect(iconCenters.every((y) => (y - iconCenters.first).abs() < 0.5), isTrue, reason: 'icons aligned: $iconCenters');
        // Same order and destinations.
        await tester.tap(find.descendant(of: bar, matching: find.text('Progreso')).first);
        await settle(tester);
        expect(find.text('Tu Evolución'), findsOneWidget);
        handle.dispose();
      });
    }
  });
}
