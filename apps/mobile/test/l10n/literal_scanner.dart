/// Finds the string literals of a Dart source that read like text for a
/// person (docs/plan/M3.md): the check that keeps user-facing words out of
/// `lib/` (they belong in `lib/l10n/app_*.arb`).
///
/// A small lexer, not the analyzer: it knows comments, raw and multi-line
/// strings and interpolation (`$name`, `${…}` with strings inside), the call
/// each literal is an argument of, and the named argument it is given as.
///
/// A literal [StringLiteral.looksLikeText] when its own text (interpolations
/// left out) has a letter outside ASCII (Uzbek ‘ ’, Cyrillic), two words with
/// a space between them, or a word starting with a capital letter followed
/// by a small one; or when it is given straight to a place that shows text
/// (`Text('…')`, `label: '…'`, `tooltip: '…'` and the like), whatever it
/// looks like. It does not when it is an argument of a call that never
/// shows text (a log line, an error's cause, a key, a pattern), a map key,
/// a value's debug form (`City($id)`), or a lone lower-case word or
/// identifier ('casual', 'image/jpeg'): wire values and keys look like that. A user-facing text that is one
/// lower-case ASCII word and not given to a text place is the one kind this
/// check cannot tell from a wire value.
library;

/// Calls whose string arguments are never shown to the user.
const quietCalls = {
  'AppLog.debug',
  'AppLog.info',
  'AppLog.warn',
  'AppLog.error',
  'StateError',
  'ArgumentError',
  'ArgumentError.value',
  'RangeError',
  'UnsupportedError',
  'UnimplementedError',
  'FormatException',
  'AssertionError',
  'assert',
  'Exception',
  'FlutterError',
  'debugPrint',
  'Key',
  'ValueKey',
  'PageStorageKey',
  'GlobalKey',
  'LabeledGlobalKey',
  'RegExp',
  'Uri.parse',
  'Uri.tryParse',
  'DateTime.parse',
  'Image.asset',
  'AssetImage',
  'Deprecated',
  'MethodChannel',
  'EventChannel',
  'visibleForTesting',
  // The app's own failures and outcomes for logs (never shown).
  'UnexpectedResponseFailure',
  'SignInRefused',
  'logDeviceFailure',
  // The licence page's package names and the asset it reads.
  'LicenseEntryWithLineBreaks',
  'rootBundle.loadString',
  // A value's debug form and a failure's log line.
  'toString',
  'describe',
};

/// Named arguments and calls that show their string to the user.
const textPlaces = {
  'Text',
  'Text.rich',
  'TextSpan',
  'SelectableText',
  'label',
  'title',
  'subtitle',
  'message',
  'tooltip',
  'hintText',
  'labelText',
  'helperText',
  'errorText',
  'semanticsLabel',
  'semanticLabel',
  'text',
  'body',
  'value',
  'hint',
  'subject',
  'spoken',
  'caption',
  'semanticsValue',
  'semanticsHint',
  'placeholder',
  'description',
  'heading',
  'note',
  'notice',
};

/// A named argument whose name ends in one of these shows its string too
/// (`actionLabel`, `confirmLabel`, `emptyText`, `sheetTitle`).
final _textPlaceName = RegExp(r'(Label|Text|Title|Message|Hint|Caption|Tooltip)$');

class StringLiteral {
  StringLiteral({
    required this.text,
    required this.line,
    required this.calls,
    this.namedArgument,
    this.mapKey = false,
    this.mapValue = false,
  });

  /// The literal's own characters; each interpolation is one `$`.
  final String text;
  final int line;

  /// The calls it is inside, innermost last (`AppLog.warn`, `Text`).
  final List<String> calls;

  /// The named argument it is given as (`label`), if it is one.
  final String? namedArgument;

  /// It is a key of a map literal (`'id': …`) or a subscript
  /// (`headers['Accept']`).
  final bool mapKey;

  /// It is the value of a map literal under a string key (`'work': '…'`): a
  /// table of labels, unless the call or the allow-list says otherwise.
  final bool mapValue;

  bool get _quiet => calls.any(quietCalls.contains);

  bool get _inTextPlace =>
      mapValue ||
      (namedArgument != null && (textPlaces.contains(namedArgument) || _textPlaceName.hasMatch(namedArgument!))) ||
      (namedArgument == null && calls.isNotEmpty && textPlaces.contains(calls.last));

  static final _nonAsciiLetter = RegExp('[\u00C0-\u024F\u02BB\u02BC\u0400-\u04FF\u2018\u2019]');
  static final _twoWords = RegExp(r'[A-Za-z]{2,}[ \u00A0]+[A-Za-z]{2,}');
  static final _capitalWord = RegExp(r'(^|[^A-Za-z])[A-Z][a-z]');
  static final _letter = RegExp('[A-Za-z\u00C0-\u024F\u0400-\u04FF]');

  /// A value's debug form (`City($)`, `toString` of a class).
  static final _debugForm = RegExp(r'^[A-Z][A-Za-z]+\(.*\)$');

  bool get looksLikeText {
    if (_quiet || mapKey) return false;
    if (!_letter.hasMatch(text) || _debugForm.hasMatch(text)) return false;
    if (_inTextPlace) return true;
    return _nonAsciiLetter.hasMatch(text) || _twoWords.hasMatch(text) || _capitalWord.hasMatch(text);
  }

  @override
  String toString() => '$line: ${calls.isEmpty ? '' : '${calls.last} '}${namedArgument ?? ''} «$text»';
}

/// The string literals of [source], in order.
List<StringLiteral> scanStrings(String source) => _Scanner(source).run();

class _Frame {
  _Frame(this.name, this.closer);
  final String name;
  final String closer;
}

class _Scanner {
  _Scanner(this.s);
  final String s;
  int i = 0;
  int line = 1;
  final out = <StringLiteral>[];
  final stack = <_Frame>[];

  /// The last identifier (with its qualifier, `AppLog.warn`) and the last
  /// significant character before the current position.
  String ident = '';
  String lastSignificant = '';

  /// The significant character before [ident] began.
  String identBefore = '';

  /// The named argument being read (`label:`) and the depth of [stack] its
  /// value is at: a literal there, or in a ternary there, is its value.
  String? pendingNamed;
  int namedDepth = -1;

  /// The name of the call whose `)` came last (`toString`).
  String lastClosed = '';

  /// Inside the body of `toString() =>` or `describe() =>`, opened at this
  /// depth of [stack].
  int? quietBody;

  List<StringLiteral> run() {
    _code(untilBrace: false);
    return out;
  }

  bool _isIdent(String c) => RegExp(r'[A-Za-z0-9_$]').hasMatch(c);

  void _advance() {
    if (s[i] == '\n') line++;
    i++;
  }

  /// Scans code until the end, or (inside `${…}`) its closing brace.
  void _code({required bool untilBrace}) {
    var depth = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == '/' && i + 1 < s.length && s[i + 1] == '/') {
        while (i < s.length && s[i] != '\n') {
          i++;
        }
        continue;
      }
      if (c == '/' && i + 1 < s.length && s[i + 1] == '*') {
        _blockComment();
        continue;
      }
      if (c == "'" || c == '"') {
        _string(raw: false);
        continue;
      }
      if (c == 'r' && i + 1 < s.length && (s[i + 1] == "'" || s[i + 1] == '"') && (i == 0 || !_isIdent(s[i - 1]))) {
        i++;
        _string(raw: true);
        continue;
      }
      if (_isIdent(c)) {
        final start = i;
        while (i < s.length && _isIdent(s[i])) {
          i++;
        }
        final word = s.substring(start, i);
        if (lastSignificant != '.') identBefore = lastSignificant;
        ident = lastSignificant == '.' && ident.isNotEmpty ? '$ident.$word' : word;
        lastSignificant = 'a';
        continue;
      }
      if (c == '\n' || c == ' ' || c == '\t' || c == '\r') {
        _advance();
        continue;
      }
      // Punctuation. `name:` right after `(` or `,` of a call starts a named
      // argument; a `:` elsewhere is a ternary's or a map's.
      if (c == ':' &&
          lastSignificant == 'a' &&
          (identBefore == '(' || identBefore == ',') &&
          stack.isNotEmpty &&
          stack.last.closer == ')') {
        pendingNamed = ident;
        namedDepth = stack.length;
      }
      switch (c) {
        case '(':
          stack.add(_Frame(lastSignificant == 'a' ? ident : '', ')'));
        case '[':
          // A subscript (`headers['Accept']`) is named after its receiver.
          stack.add(_Frame(lastSignificant == 'a' || lastSignificant == ']' ? '[]' : '', ']'));
        case '{':
          depth++;
          stack.add(_Frame('', '}'));
        case ')' || ']':
          if (stack.isNotEmpty) lastClosed = stack.removeLast().name;
          if (stack.length < namedDepth) pendingNamed = null;
        case '}':
          if (untilBrace && depth == 0) {
            i++;
            return;
          }
          depth--;
          if (stack.isNotEmpty) stack.removeLast();
          if (stack.length < namedDepth) pendingNamed = null;
        case ',' || ';':
          if (c == ';' || stack.length == namedDepth) pendingNamed = null;
          if (c == ';' && quietBody != null && stack.length <= quietBody! + 1) {
            quietBody = null;
            stack.removeWhere((f) => f.closer == '');
          }
        case '>' when lastSignificant == '=' && (lastClosed == 'toString' || lastClosed == 'describe'):
          // `toString() => '…'` and `describe() => '…'`: a debug form and a
          // log line, never shown.
          quietBody = stack.length;
          stack.add(_Frame(lastClosed, ''));
      }
      if (c != '.') ident = c == '?' ? ident : '';
      lastSignificant = c;
      _advance();
    }
  }

  void _blockComment() {
    var depth = 0;
    while (i < s.length) {
      if (s.startsWith('/*', i)) {
        depth++;
        i += 2;
      } else if (s.startsWith('*/', i)) {
        depth--;
        i += 2;
        if (depth == 0) return;
      } else {
        _advance();
      }
    }
  }

  /// Where the last map key literal ended, for the value after its `:`.
  int _mapKeyEnd = -1;

  void _string({required bool raw}) {
    final startLine = line;
    final startIndex = i - (raw ? 1 : 0);
    final before = lastSignificant;
    final named = stack.length == namedDepth ? pendingNamed : null;
    final calls = [for (final f in stack) f.name];
    final mapValue =
        before == ':' &&
        _mapKeyEnd >= 0 &&
        s.substring(_mapKeyEnd, startIndex).trim() == ':' &&
        stack.isNotEmpty &&
        stack.last.closer == '}';
    final text = StringBuffer();
    // Adjacent literals ('a ' 'b') are one string.
    for (bool? partRaw = raw; partRaw != null; partRaw = _adjacentPart()) {
      _part(text, raw: partRaw);
    }
    // A map key: the next significant character is ':' inside braces.
    var j = i;
    while (j < s.length && ' \t\r\n'.contains(s[j])) {
      j++;
    }
    final mapKey =
        (j < s.length &&
            s[j] == ':' &&
            (before == '{' || before == ',') &&
            stack.isNotEmpty &&
            stack.last.closer == '}') ||
        (j < s.length && s[j] == ']' && before == '[' && stack.isNotEmpty && stack.last.name == '[]');
    if (mapKey) _mapKeyEnd = i;
    out.add(
      StringLiteral(
        text: text.toString(),
        line: startLine,
        calls: calls,
        namedArgument: named,
        mapKey: mapKey,
        mapValue: mapValue,
      ),
    );
    lastSignificant = "'";
  }

  /// After a literal: when another one follows (only spaces and comments
  /// between), moves to its quote and says whether it is raw; else null.
  bool? _adjacentPart() {
    var j = i;
    while (j < s.length) {
      if (' \t\r\n'.contains(s[j])) {
        j++;
      } else if (s.startsWith('//', j)) {
        while (j < s.length && s[j] != '\n') {
          j++;
        }
      } else if (s.startsWith('/*', j)) {
        final close = s.indexOf('*/', j + 2);
        j = close < 0 ? s.length : close + 2;
      } else {
        break;
      }
    }
    bool? raw;
    if (j < s.length && (s[j] == "'" || s[j] == '"')) {
      raw = false;
    } else if (j + 1 < s.length && s[j] == 'r' && (s[j + 1] == "'" || s[j + 1] == '"')) {
      raw = true;
    }
    if (raw == null) return null;
    while (i < j) {
      _advance();
    }
    if (raw) i++;
    return raw;
  }

  /// One literal's characters into [text], from its opening quote at `i`.
  void _part(StringBuffer text, {required bool raw}) {
    final quote = s[i];
    final triple = s.startsWith(quote * 3, i);
    final end = triple ? quote * 3 : quote;
    i += end.length;
    while (i < s.length && !s.startsWith(end, i)) {
      final c = s[i];
      if (!raw && c == r'\') {
        i++;
        if (i < s.length && (s[i] == 'u' || s[i] == 'x')) {
          // \u0041, \u{1F600}, \x41: the character itself.
          final short = s[i] == 'x' ? 2 : 4;
          i++;
          final String hex;
          if (i < s.length && s[i] == '{') {
            final close = s.indexOf('}', i);
            hex = s.substring(i + 1, close);
            i = close + 1;
          } else {
            hex = s.substring(i, i + short);
            i += short;
          }
          text.writeCharCode(int.parse(hex, radix: 16));
          continue;
        }
        if (i < s.length) {
          text.write(switch (s[i]) {
            'n' => '\n',
            't' => '\t',
            _ => s[i],
          });
          _advance();
        }
        continue;
      }
      if (!raw && c == r'$') {
        text.write(r'$');
        i++;
        if (i < s.length && s[i] == '{') {
          i++;
          final savedIdent = ident;
          final savedLast = lastSignificant;
          final savedNamed = pendingNamed;
          final savedDepth = namedDepth;
          _code(untilBrace: true);
          ident = savedIdent;
          lastSignificant = savedLast;
          pendingNamed = savedNamed;
          namedDepth = savedDepth;
        } else {
          while (i < s.length && RegExp(r'[A-Za-z0-9_]').hasMatch(s[i])) {
            i++;
          }
        }
        continue;
      }
      text.write(c);
      _advance();
    }
    i += end.length;
  }
}
