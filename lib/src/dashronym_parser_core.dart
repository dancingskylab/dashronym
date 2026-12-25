import 'dashronym_token.dart';
import 'dashronym_config.dart';
import 'dashronym_registry.dart';

/// Pure-Dart acronym parser that produces [DashronymToken]s.
///
/// This parser is responsible for locating acronyms based on [DashronymConfig]
/// and [DashronymRegistry]. It does not know about Flutter, widgets, or spans.
class DashronymParserCore({
  /// Dictionary of acronyms and their descriptions used for matching.
  required final DashronymRegistry registry,

  /// Parsing options such as markers, minimum/maximum lengths, and bare acronym
  /// support.
  required final DashronymConfig config,
}) {
  /// Creates a core parser backed by [registry] and [config].
  this;

  final List<String> _markerPairs = _validatedMarkers(config);

  // Bare terms use ASCII capitals, but the surrounding word may be Unicode.
  static bool _isUpper(int unit) => unit >= 0x41 && unit <= 0x5a;

  // Only Latin letters and digits extend a term. Other scripts often put no
  // space beside one, as in このSDKを or SDK를. Subscripts keep CO₂ intact.
  static final _wordCharacter = RegExp(
    r'[\p{Script=Latin}\p{Nd}\u2080-\u2089]',
    unicode: true,
  );

  // Accents and presentation selectors take the script of the character on
  // their left. Vowel signs and tone marks have a script of their own.
  static final _accent = RegExp(
    r'(?=\p{Mn})\p{Script=Inherited}',
    unicode: true,
  );

  static bool _isWordAt(String input, int index) {
    if (index < 0 || index >= input.length) return false;
    while (true) {
      final unit = input.codeUnitAt(index);
      if (unit < 0x80) {
        return _isUpper(unit) ||
            (unit >= 0x61 && unit <= 0x7a) || // a–z
            (unit >= 0x30 && unit <= 0x39) || // 0–9
            unit == 0x5f; // underscore
      }
      // The character immediately before a term may occupy two UTF-16 units.
      if (unit >= 0xdc00 && unit <= 0xdfff && index > 0) {
        final lead = input.codeUnitAt(index - 1);
        if (lead >= 0xd800 && lead <= 0xdbff) index--;
      }
      if (_accent.matchAsPrefix(input, index) == null) {
        return _wordCharacter.matchAsPrefix(input, index) != null;
      }
      // Treat an accent without a base as part of a word.
      if (index == 0) return true;
      index--;
    }
  }

  /// Converts [input] into a sequence of [DashronymToken]s.
  ///
  /// * Respects marker pairs from [DashronymConfig.acceptMarkers].
  /// * When [DashronymConfig.enableBareAcronyms] is `true`, matches bare
  ///   `[A-Z]+` tokens within [DashronymConfig.minLen]…[DashronymConfig.maxLen].
  /// * Only acronyms present in [registry] are turned into [DashronymMatchToken]s;
  ///   other segments are merged into [DashronymTextToken]s.
  ///
  /// For a rich text run starting at [offset] within [paragraph], consult
  /// the surrounding characters only to check bare word boundaries. Terms
  /// and marker pairs must still fit within [input].
  List<DashronymToken> parse(
    String input, {
    String? paragraph,
    int offset = 0,
  }) {
    final context = paragraph ?? input;
    final tokens = <DashronymToken>[];
    var i = 0;
    var plainStart = 0;

    // Copy an untouched run only when an actual match ends it.
    void emitMatch(String acronym, String description, int end) {
      if (plainStart < i) {
        tokens.add(DashronymTextToken(input.substring(plainStart, i)));
      }
      tokens.add(
        DashronymMatchToken(acronym: acronym, description: description),
      );
      plainStart = end;
      i = end;
    }

    while (i < input.length) {
      final unit = input.codeUnitAt(i);
      var matched = false;

      // Try marker-based matches first.
      for (final marker in _markerPairs) {
        if (unit != marker.codeUnitAt(0)) continue;
        final markerMatch = _matchMarker(marker, input, i);
        if (markerMatch != null) {
          final ac = markerMatch.acronym;
          final description = registry.descriptionOf(ac);
          if (description != null) {
            emitMatch(ac, description, markerMatch.end);
            matched = true;
            break;
          }
        }
      }
      if (matched) continue;

      if (config.enableBareAcronyms &&
          _isUpper(unit) &&
          !_isWordAt(context, offset + i - 1)) {
        var end = i + 1;
        while (end < input.length && _isUpper(input.codeUnitAt(end))) {
          end++;
        }
        final length = end - i;
        if (length >= config.minLen &&
            length <= config.maxLen &&
            !_isWordAt(context, offset + end)) {
          final ac = input.substring(i, end);
          final description = registry.descriptionOf(ac);
          if (description != null) {
            emitMatch(ac, description, end);
            continue;
          }
        }
      }

      // A rejected word can still contain the start of a custom marker.
      i += 1;
    }

    if (plainStart < input.length) {
      tokens.add(DashronymTextToken(input.substring(plainStart)));
    }

    return List<DashronymToken>.unmodifiableOf(tokens);
  }

  static List<String> _validatedMarkers(DashronymConfig config) {
    config.validate();
    return config.acceptMarkers;
  }

  _MarkerMatch? _matchMarker(String pair, String input, int start) {
    // Most markers are two UTF-16 code units. A supplementary opener
    // needs both halves checked, even when the first code unit matched.
    final rightScalar = pair.length == 2 ? pair.codeUnitAt(1) : pair.runes.last;
    final rightLength = rightScalar > 0xffff ? 2 : 1;
    final leftLength = pair.length - rightLength;
    if (leftLength == 2 && !input.startsWith(pair.substring(0, 2), start)) {
      return null;
    }
    final contentStart = start + leftLength;
    // Always use the first closing delimiter. An invalid or unknown candidate
    // must not consume a later closer to manufacture a different match.
    final iterator = RuneIterator.at(input, contentStart);
    var scalarLength = 0;
    while (iterator.moveNext()) {
      final scalar = iterator.current;
      if (scalar == rightScalar) {
        if (scalarLength < config.minLen) return null;
        return _MarkerMatch(
          acronym: input.substring(contentStart, iterator.rawIndex),
          end: iterator.rawIndex + rightLength,
        );
      }
      if (_isLineBreak(scalar)) return null;
      scalarLength++;
      if (scalarLength > config.maxLen) return null;
    }

    return null;
  }

  static bool _isLineBreak(int scalar) =>
      scalar == 0x0A || scalar == 0x0D || scalar == 0x2028 || scalar == 0x2029;
}

final class const _MarkerMatch({
  required final String acronym,
  required final int end,
});
