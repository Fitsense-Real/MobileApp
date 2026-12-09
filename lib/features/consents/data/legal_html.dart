/// Reads the legal document out of a web page (terms, privacy policy, informed
/// consent) by its HTML structure, not by its visible words: the main content
/// (`main`, `article`, `role="main"`) without the site's navigation, header,
/// footer, language links, skip links or hidden elements.
///
/// Nothing is rewritten: headings, paragraphs, lists (with their numbering) and
/// useful links are kept as they are. When the document cannot be told apart
/// from the rest of the page, [LegalHtml.read] throws a [FormatException], so a
/// document that could not be shown properly can never be accepted.
library;

/// A subtitle, a paragraph or a list item of a legal document.
class DocumentBlock {
  const DocumentBlock(this.text, {this.heading = false, this.marker, this.level = 0, this.meta = false});
  final String text;
  final bool heading;

  /// List item: «•» or its number («1.», «a.»); null for anything else.
  final String? marker;

  /// Nesting of a list item (0 for a first-level item).
  final int level;

  /// The document's own data line (for example «Última actualización: …»).
  final bool meta;

  bool get listItem => marker != null;

  @override
  bool operator ==(Object other) =>
      other is DocumentBlock && other.text == text && other.heading == heading && other.marker == marker && other.level == level && other.meta == meta;

  @override
  int get hashCode => Object.hash(text, heading, marker, level, meta);

  @override
  String toString() => heading ? '## $text' : marker != null ? '${'  ' * level}$marker $text' : text;
}

/// The legal document as it is shown: its own title (the page's `h1`) and its blocks.
class LegalContent {
  const LegalContent({this.title, required this.blocks});
  final String? title;
  final List<DocumentBlock> blocks;

  /// The whole text, one block per line (to check it can be shown, or to search it).
  String get text => [?title, for (final b in blocks) b.marker == null ? b.text : '${b.marker} ${b.text}'].join('\n');
}

class LegalHtml {
  LegalHtml._();

  static const notIdentified = 'No se pudo identificar el texto del documento en la página. Contacta al equipo del estudio.';

  /// The document in [html]. [baseUrl] (the page's address) turns the page's own
  /// relative links into full addresses. Throws [FormatException] if the
  /// document cannot be identified or is empty.
  static LegalContent read(String html, {String? baseUrl}) {
    final document = _Parser(html).parse();
    final root = _contentRoot(document);
    if (root == null) throw const FormatException(notIdentified);
    final out = _Extractor(baseUrl == null ? null : Uri.tryParse(baseUrl));
    out.block(root, 0);
    final blocks = out.blocks;
    // The document's own title (its first h1) is shown as the title, once.
    String? title;
    final h1 = blocks.indexWhere((b) => b.heading && out.h1.contains(b));
    if (h1 >= 0) title = blocks.removeAt(h1).text;
    final clean = <DocumentBlock>[];
    for (final b in blocks) {
      final repeated = b.heading &&
          ((title != null && _same(b.text, title)) || (clean.isNotEmpty && clean.last.heading && _same(clean.last.text, b.text)));
      if (!repeated) clean.add(b);
    }
    if (clean.isEmpty) throw const FormatException(notIdentified);
    return LegalContent(title: title, blocks: clean);
  }

  static bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

  /// `main` (or `role="main"`), and inside it its `article` when there is one;
  /// an `article` alone; or the whole page only when it has no site chrome at
  /// all (a plain document). Otherwise null: the document cannot be told apart.
  static _Element? _contentRoot(_Element document) {
    final mains = document.all((e) => e.name == 'main' || e.attr('role') == 'main').toList();
    if (mains.length == 1) {
      final articles = mains.single.all((e) => e.name == 'article').toList();
      return articles.length == 1 ? articles.single : mains.single;
    }
    if (mains.length > 1) return null;
    final articles = document.all((e) => e.name == 'article').toList();
    if (articles.length == 1) return articles.single;
    if (articles.length > 1) return null;
    final chrome = document.all((e) => const {'nav', 'header', 'footer', 'aside'}.contains(e.name) || _chromeRoles.contains(e.attr('role')));
    if (chrome.isNotEmpty) return null;
    return document.first((e) => e.name == 'body') ?? document;
  }

  static const _chromeRoles = {'navigation', 'banner', 'contentinfo', 'search', 'menu', 'menubar'};
}

// ---------------------------------------------------------------------------
// Extraction

class _Extractor {
  _Extractor(this.base);
  final Uri? base;
  final blocks = <DocumentBlock>[];
  final h1 = <DocumentBlock>{};

  static const _skipped = {
    'script', 'style', 'noscript', 'template', 'iframe', 'object', 'embed', 'svg', 'canvas', 'video', 'audio', 'picture', 'img',
    'form', 'button', 'input', 'select', 'textarea', 'label', 'dialog', 'nav', 'head', 'meta', 'link', 'title',
  };
  static const _hiddenClasses = {'skip', 'skip-link', 'skiplink', 'sr-only', 'visually-hidden', 'screen-reader-text'};
  static const _blocks = {'p', 'blockquote', 'pre', 'address', 'dt', 'dd', 'figcaption', 'caption', 'summary'};
  static const _containers = {
    'html', 'body', 'main', 'article', 'section', 'div', 'aside', 'header', 'footer', 'details', 'figure', 'dl', 'center', 'hgroup', 'fieldset',
  };

  bool _excluded(_Element e) {
    if (_skipped.contains(e.name)) return true;
    if (e.attrs.containsKey('hidden') || e.attr('aria-hidden') == 'true') return true;
    if (LegalHtml._chromeRoles.contains(e.attr('role'))) return true;
    if (e.classes.any(_hiddenClasses.contains)) return true;
    // The site's own header or footer (with its menu or language links), never the document's.
    if ((e.name == 'header' || e.name == 'footer') && e.first((x) => x.name == 'nav' || x.name == 'a' && x.classes.contains('logo')) != null) return true;
    return false;
  }

  void block(_Node node, int level) {
    if (node is _Text) {
      _paragraph(node.text);
      return;
    }
    final e = node as _Element;
    if (_excluded(e)) return;
    final name = e.name;
    if (RegExp(r'^h[1-6]$').hasMatch(name)) {
      final text = _inline(e);
      if (text.isNotEmpty) {
        final b = DocumentBlock(text, heading: true);
        blocks.add(b);
        if (name == 'h1') h1.add(b);
      }
    } else if (name == 'ul' || name == 'ol' || name == 'menu') {
      _list(e, level);
    } else if (name == 'table') {
      for (final row in e.all((x) => x.name == 'tr')) {
        final cells = [for (final c in row.children.whereType<_Element>().where((c) => c.name == 'td' || c.name == 'th')) _inline(c)].where((t) => t.isNotEmpty);
        _paragraph(cells.join(' · '));
      }
    } else if (_blocks.contains(name)) {
      final text = _inline(e, keepLines: name == 'pre');
      if (text.isNotEmpty) blocks.add(DocumentBlock(text, meta: name == 'p' && e.classes.any((c) => c.contains('meta'))));
    } else if (_containers.contains(name) || name == '#document' || name == 'li') {
      _flow(e.children, level);
    } else {
      // Loose inline content (a span, a link or text right inside a container).
      _paragraph(_inline(e));
    }
  }

  /// Children of a container: block elements become blocks; runs of loose
  /// inline content in between become paragraphs.
  void _flow(List<_Node> children, int level) {
    final run = <_Node>[];
    void flush() {
      if (run.isEmpty) return;
      _paragraph(_inlineOf(run));
      run.clear();
    }
    for (final c in children) {
      if (c is _Element && (_isBlock(c) || _excluded(c))) {
        flush();
        block(c, level);
      } else {
        run.add(c);
      }
    }
    flush();
  }

  static const _blockNames = {
    ..._blocks, ..._containers, 'ul', 'ol', 'menu', 'li', 'table', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr', 'nav',
  };
  bool _isBlock(_Element e) => _blockNames.contains(e.name);

  void _list(_Element list, int level) {
    final ordered = list.name == 'ol';
    var number = int.tryParse(list.attr('start') ?? '') ?? 1;
    final type = list.attr('type');
    for (final item in list.children.whereType<_Element>()) {
      if (item.name != 'li') {
        if (item.name == 'ul' || item.name == 'ol') _list(item, level + 1);
        continue;
      }
      if (_excluded(item)) continue;
      number = int.tryParse(item.attr('value') ?? '') ?? number;
      final own = item.children.where((c) => !(c is _Element && (_isBlock(c) && c.name != 'p'))).toList();
      final text = _inlineOf(own.expand((c) => c is _Element && c.name == 'p' ? c.children : [c]).toList());
      // An item without words (an empty bullet) is not shown.
      if (text.isNotEmpty) {
        blocks.add(DocumentBlock(text, marker: ordered ? '${_numeral(number, type)}.' : '•', level: level));
      }
      for (final c in item.children.whereType<_Element>().where((c) => _isBlock(c) && c.name != 'p')) {
        if (c.name == 'ul' || c.name == 'ol') {
          _list(c, level + 1);
        } else {
          block(c, level + 1);
        }
      }
      number++;
    }
  }

  static String _numeral(int n, String? type) {
    if (type == 'a' || type == 'A') {
      final letter = String.fromCharCode(96 + ((n - 1) % 26) + 1);
      return type == 'A' ? letter.toUpperCase() : letter;
    }
    return '$n';
  }

  void _paragraph(String text) {
    final t = text.trim();
    if (t.isNotEmpty) blocks.add(DocumentBlock(t));
  }

  String _inline(_Element e, {bool keepLines = false}) => _inlineOf(e.children, keepLines: keepLines);

  String _inlineOf(List<_Node> nodes, {bool keepLines = false}) {
    final b = StringBuffer();
    void walk(_Node n) {
      if (n is _Text) {
        b.write(n.text);
      } else if (n is _Element) {
        if (_excluded(n)) return;
        if (n.name == 'br') {
          b.write('\n');
        } else if (n.name == 'a') {
          b.write(_link(n));
        } else {
          n.children.forEach(walk);
        }
      }
    }
    nodes.forEach(walk);
    final raw = b.toString();
    if (keepLines) return raw.replaceAll(RegExp(r'^\n+|\s+$'), '');
    return raw.split('\n').map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim()).where((l) => l.isNotEmpty).join('\n');
  }

  /// A link keeps its destination when it is useful outside the web page: an
  /// e-mail address or a web address («el equipo (equipo@estudio.org)»). Links
  /// inside the page (#…) and scripts keep only their words.
  String _link(_Element a) {
    final label = _inlineOf(a.children).replaceAll('\n', ' ');
    final href = (a.attr('href') ?? '').trim();
    if (href.isEmpty || href.startsWith('#') || href.toLowerCase().startsWith('javascript:')) return label;
    String target;
    if (href.toLowerCase().startsWith('mailto:')) {
      target = Uri.decodeComponent(href.substring(7).split('?').first);
    } else if (href.toLowerCase().startsWith('tel:')) {
      target = href.substring(4);
    } else {
      final resolved = base?.resolve(href) ?? Uri.tryParse(href);
      if (resolved == null || !(resolved.isScheme('https') || resolved.isScheme('http'))) return label;
      target = resolved.toString();
    }
    if (label.isEmpty) return target;
    // «koralabs.fit» already is its address: no repetition.
    String bare(String t) => t.toLowerCase().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
    return label == target || label.contains(target) || bare(label) == bare(target) ? label : '$label ($target)';
  }
}

// ---------------------------------------------------------------------------
// A small, tolerant HTML tree builder: enough for documents written by people
// (unclosed <p> and <li>, entities, comments, scripts), without running anything.

abstract class _Node {}

class _Text extends _Node {
  _Text(this.text);
  final String text;
}

class _Element extends _Node {
  _Element(this.name, [this.attrs = const {}]);
  final String name;
  final Map<String, String> attrs;
  final children = <_Node>[];

  String? attr(String key) => attrs[key];
  Iterable<String> get classes => (attrs['class'] ?? '').split(RegExp(r'\s+')).where((c) => c.isNotEmpty);

  Iterable<_Element> all(bool Function(_Element) test) sync* {
    for (final c in children.whereType<_Element>()) {
      if (test(c)) yield c;
      yield* c.all(test);
    }
  }

  _Element? first(bool Function(_Element) test) {
    for (final e in all(test)) {
      return e;
    }
    return null;
  }
}

class _Parser {
  _Parser(this.source);
  final String source;

  static const _void = {'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'source', 'track', 'wbr'};
  static const _rawText = {'script', 'style', 'textarea', 'title', 'noscript', 'template', 'svg'};
  static const _closesP = {
    'p', 'div', 'ul', 'ol', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'table', 'section', 'article', 'nav', 'header', 'footer', 'main',
    'aside', 'blockquote', 'pre', 'dl', 'dt', 'dd', 'form', 'hr', 'figure', 'address', 'details',
  };

  _Element parse() {
    final document = _Element('#document');
    final stack = <_Element>[document];
    final token = RegExp(r'<!--[\s\S]*?(?:-->|$)|<![^>]*>|<\?[^>]*>|</\s*([a-zA-Z][\w:-]*)\s*>|<([a-zA-Z][\w:-]*)((?:[^>"\x27]|"[^"]*"|\x27[^\x27]*\x27)*)>');
    var i = 0;
    while (i < source.length) {
      final m = token.matchAsPrefix(source, i) ?? _nextTag(token, i);
      if (m == null) {
        _text(stack.last, source.substring(i));
        break;
      }
      if (m.start > i) _text(stack.last, source.substring(i, m.start));
      i = m.end;
      final closing = m[1]?.toLowerCase();
      final opening = m[2]?.toLowerCase();
      if (closing != null) {
        final at = stack.lastIndexWhere((e) => e.name == closing);
        if (at > 0) stack.removeRange(at, stack.length);
      } else if (opening != null) {
        final rawAttrs = m[3] ?? '';
        final element = _Element(opening, _attributes(rawAttrs));
        if (_closesP.contains(opening) && stack.last.name == 'p') stack.removeLast();
        if (opening == 'li') _closeUpTo(stack, 'li', const {'ul', 'ol', 'menu'});
        if (opening == 'dt' || opening == 'dd') _closeUpTo(stack, opening == 'dt' ? 'dd' : 'dt', const {'dl'});
        if (opening == 'tr') _closeUpTo(stack, 'tr', const {'table', 'tbody', 'thead', 'tfoot'});
        if (opening == 'td' || opening == 'th') _closeUpTo(stack, opening, const {'tr'}, also: opening == 'td' ? 'th' : 'td');
        stack.last.children.add(element);
        if (_rawText.contains(opening)) {
          final end = RegExp('</\\s*$opening\\s*>', caseSensitive: false).firstMatch(source.substring(i));
          final content = end == null ? source.substring(i) : source.substring(i, i + end.start);
          if (opening == 'textarea' || opening == 'title') element.children.add(_Text(_decode(content)));
          i = end == null ? source.length : i + end.end;
        } else if (!_void.contains(opening) && !rawAttrs.trimRight().endsWith('/')) {
          stack.add(element);
        }
      }
    }
    return document;
  }

  Match? _nextTag(RegExp token, int from) {
    for (var j = source.indexOf('<', from + 1); j >= 0; j = source.indexOf('<', j + 1)) {
      final m = token.matchAsPrefix(source, j);
      if (m != null) return m;
    }
    return null;
  }

  void _closeUpTo(List<_Element> stack, String name, Set<String> boundary, {String? also}) {
    for (var k = stack.length - 1; k > 0; k--) {
      final n = stack[k].name;
      if (boundary.contains(n)) return;
      if (n == name || n == also) {
        stack.removeRange(k, stack.length);
        return;
      }
    }
  }

  void _text(_Element parent, String raw) {
    if (raw.isEmpty) return;
    parent.children.add(_Text(_decode(raw)));
  }

  static Map<String, String> _attributes(String raw) {
    final attrs = <String, String>{};
    for (final m in RegExp(r'''([^\s=/"'>]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?''').allMatches(raw)) {
      attrs[m[1]!.toLowerCase()] = _decode(m[2] ?? m[3] ?? m[4] ?? '');
    }
    return attrs;
  }

  static const _entities = {
    'nbsp': ' ', 'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'",
    'aacute': 'á', 'eacute': 'é', 'iacute': 'í', 'oacute': 'ó', 'uacute': 'ú', 'ntilde': 'ñ', 'uuml': 'ü',
    'Aacute': 'Á', 'Eacute': 'É', 'Iacute': 'Í', 'Oacute': 'Ó', 'Uacute': 'Ú', 'Ntilde': 'Ñ', 'Uuml': 'Ü',
    'iquest': '¿', 'iexcl': '¡', 'laquo': '«', 'raquo': '»', 'ldquo': '“', 'rdquo': '”', 'lsquo': '‘', 'rsquo': '’',
    'mdash': '—', 'ndash': '–', 'hellip': '…', 'middot': '·', 'bull': '•', 'ordm': 'º', 'ordf': 'ª', 'deg': '°',
    'copy': '©', 'reg': '®', 'euro': '€', 'shy': '',
  };

  /// One pass: «&amp;lt;» stays «&lt;»; unknown entities are kept as written.
  static String _decode(String s) => s.replaceAllMapped(RegExp(r'&(#\d{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]{2,8});'), (m) {
        final e = m[1]!;
        if (e.startsWith('#')) {
          final code = e[1] == 'x' || e[1] == 'X' ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
          return code != null && code > 0 && code <= 0x10FFFF ? String.fromCharCode(code) : m[0]!;
        }
        return _entities[e] ?? m[0]!;
      });
}
