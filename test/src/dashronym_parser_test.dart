import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_parser.dart';
import 'package:dashronym/src/dashronym_parser_core.dart';
import 'package:dashronym/src/dashronym_token.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

DashronymParser _parser() => DashronymParser(
  registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
  config: const DashronymConfig(enableBareAcronyms: true),
  theme: const DashronymTheme(),
  baseStyle: const TextStyle(),
);

void main() {
  test('DashronymParser keeps the visible acronym in the paragraph', () {
    final spans = _parser().parseToSpans('Using (SDK) daily.');

    final term = spans.whereType<DashronymAcronymSpan>().single;
    expect(term.text, 'SDK');
    expect(term.trigger.acronym, 'SDK');
    expect(term.trigger.description, 'Software Development Kit');
    expect(spans, everyElement(isA<TextSpan>()));
    final paragraph = TextSpan(children: spans);
    expect(paragraph.toPlainText(), 'Using SDK daily.');
    expect(
      paragraph.toPlainText(includeSemanticsLabels: false),
      'Using SDK daily.',
    );
  });

  test('parser snapshots marker configuration when it is created', () {
    final markers = ['[]'];
    final parser = DashronymParserCore(
      registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
      config: DashronymConfig.withMarkers(
        enableBareAcronyms: false,
        acceptMarkers: markers,
      ),
    );

    markers
      ..clear()
      ..add('()');

    expect(
      parser.parse('[SDK]'),
      const [
        DashronymMatchToken(
          acronym: 'SDK',
          description: 'Software Development Kit',
        ),
      ],
    );
    expect(parser.parse('(SDK)'), const [DashronymTextToken('(SDK)')]);
  });

  test('parser supports marker pairs made of non-BMP characters', () {
    final parser = DashronymParserCore(
      registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
      config: DashronymConfig.withMarkers(acceptMarkers: const ['🔹🔸']),
    );

    expect(
      parser.parse('🔹SDK🔸'),
      const [
        DashronymMatchToken(
          acronym: 'SDK',
          description: 'Software Development Kit',
        ),
      ],
    );
  });

  group('explicit marker matching', () {
    test('distinguishes openers sharing a leading surrogate', () {
      final parser = DashronymParserCore(
        registry: DashronymRegistry({'SDK': 'Kit'}),
        config: DashronymConfig.withMarkers(
          enableBareAcronyms: false,
          acceptMarkers: const ['🔹]', '[🔸'],
        ),
      );

      const match = DashronymMatchToken(acronym: 'SDK', description: 'Kit');
      expect(parser.parse('🔵SDK]🔹SDK][SDK🔸!'), const [
        DashronymTextToken('🔵SDK]'),
        match,
        match,
        DashronymTextToken('!'),
      ]);
    });

    test('a rejected uppercase run can contain a custom marker', () {
      final parser = DashronymParserCore(
        registry: DashronymRegistry({'SDK': 'Kit'}),
        config: DashronymConfig.withMarkers(acceptMarkers: const ['ZQ']),
      );

      expect(parser.parse('AZSDKQ'), const [
        DashronymTextToken('A'),
        DashronymMatchToken(acronym: 'SDK', description: 'Kit'),
      ]);
    });

    test('accepts registered punctuation and mixed-case terms', () {
      final parser = DashronymParserCore(
        registry: DashronymRegistry({
          'C++': 'C Plus Plus',
          '.NET': 'Microsoft .NET',
          'R&D': 'Research and Development',
          'OAuth': 'Open Authorization',
        }),
        config: const DashronymConfig(),
      );

      expect(
        parser.parse('Use (C++), (.NET), (R&D), and (OAuth).'),
        const [
          DashronymTextToken('Use '),
          DashronymMatchToken(acronym: 'C++', description: 'C Plus Plus'),
          DashronymTextToken(', '),
          DashronymMatchToken(acronym: '.NET', description: 'Microsoft .NET'),
          DashronymTextToken(', '),
          DashronymMatchToken(
            acronym: 'R&D',
            description: 'Research and Development',
          ),
          DashronymTextToken(', and '),
          DashronymMatchToken(
            acronym: 'OAuth',
            description: 'Open Authorization',
          ),
          DashronymTextToken('.'),
        ],
      );
    });

    test('honors registry case sensitivity', () {
      final insensitive = DashronymParserCore(
        registry: DashronymRegistry({'.NET': 'Microsoft .NET'}),
        config: const DashronymConfig(),
      );
      final sensitive = DashronymParserCore(
        registry: DashronymRegistry(
          {'.NET': 'Microsoft .NET'},
          caseInsensitive: false,
        ),
        config: const DashronymConfig(),
      );

      expect(
        insensitive.parse('(.net)'),
        const [
          DashronymMatchToken(acronym: '.net', description: 'Microsoft .NET'),
        ],
      );
      expect(sensitive.parse('(.net)'), const [DashronymTextToken('(.net)')]);
      expect(
        sensitive.parse('(.NET)'),
        const [
          DashronymMatchToken(acronym: '.NET', description: 'Microsoft .NET'),
        ],
      );
    });

    test('measures explicit terms in Unicode scalar values', () {
      final parser = DashronymParserCore(
        registry: DashronymRegistry({
          'X': 'One scalar',
          'A😀': 'Two scalars',
          'C++': 'Three scalars',
          'OAuth': 'Five scalars',
        }),
        config: const DashronymConfig(minLen: 2, maxLen: 3),
      );

      expect(
        parser.parse('(X) (A😀) (C++) (OAuth)'),
        const [
          DashronymTextToken('(X) '),
          DashronymMatchToken(acronym: 'A😀', description: 'Two scalars'),
          DashronymTextToken(' '),
          DashronymMatchToken(acronym: 'C++', description: 'Three scalars'),
          DashronymTextToken(' (OAuth)'),
        ],
      );
    });

    test(
      'uses the earliest closer and preserves unknown markers literally',
      () {
        const input = '(A)B) (unknown)';
        final parser = DashronymParserCore(
          registry: DashronymRegistry({
            'A)B': 'Must not skip the first closer',
          }),
          config: const DashronymConfig(),
        );

        expect(parser.parse(input), const [DashronymTextToken(input)]);
      },
    );

    test('rejects registered terms containing line breaks', () {
      for (final lineBreak in const ['\n', '\r', '\u2028', '\u2029']) {
        final acronym = 'OAuth${lineBreak}2';
        final input = '($acronym)';
        final parser = DashronymParserCore(
          registry: DashronymRegistry({acronym: 'Must not cross a line break'}),
          config: const DashronymConfig(),
        );

        expect(
          parser.parse(input),
          [DashronymTextToken(input)],
          reason: 'U+${lineBreak.runes.single.toRadixString(16)}',
        );
      }
    });
  });

  test('DashronymParser matches bare acronyms within length bounds', () {
    final parser = DashronymParser(
      registry: DashronymRegistry({
        'SDK': 'Software Development Kit',
        'CI': 'Continuous Integration',
      }),
      config: const DashronymConfig(
        enableBareAcronyms: true,
        minLen: 2,
        maxLen: 3,
      ),
      theme: const DashronymTheme(),
      baseStyle: const TextStyle(),
    );

    final spans = parser.parseToSpans('SDK tooling and CI runs');
    final matches = spans.whereType<DashronymAcronymSpan>();
    expect(matches.map((span) => span.text), ['SDK', 'CI']);
  });

  test('bare matching is enabled by default', () {
    final parser = DashronymParserCore(
      registry: DashronymRegistry({
        'API': 'Application Programming Interface',
      }),
      config: const DashronymConfig(),
    );

    expect(
      parser.parse('Use the API.'),
      const [
        DashronymTextToken('Use the '),
        DashronymMatchToken(
          acronym: 'API',
          description: 'Application Programming Interface',
        ),
        DashronymTextToken('.'),
      ],
    );
  });

  test('bare matching honors a minimum length of one', () {
    final parser = DashronymParserCore(
      registry: DashronymRegistry({'I': 'Input'}),
      config: const DashronymConfig(minLen: 1, maxLen: 1),
    );

    expect(
      parser.parse('I'),
      const [
        DashronymMatchToken(acronym: 'I', description: 'Input'),
      ],
    );
  });

  group('bare word boundaries', () {
    final registry = DashronymRegistry({'CAF': 'A definition'});
    final parser = DashronymParserCore(
      registry: registry,
      config: const DashronymConfig(),
    );
    const match = DashronymMatchToken(
      acronym: 'CAF',
      description: 'A definition',
    );

    test('all ASCII neighbors follow word boundary rules', () {
      final bareOnly = DashronymParserCore(
        registry: registry,
        config: DashronymConfig.withMarkers(acceptMarkers: const []),
      );
      final word = RegExp(r'\w');
      for (var i = 0; i < 128; i++) {
        final neighbor = String.fromCharCode(i);
        final input = '${neighbor}CAF$neighbor';
        final text = DashronymTextToken(neighbor);
        expect(
          bareOnly.parse(input),
          word.hasMatch(neighbor)
              ? [DashronymTextToken(input)]
              : [text, match, text],
          reason: 'ASCII $i',
        );
      }
    });

    test('a registered prefix does not split a longer word', () {
      expect(parser.parse('CAFÉ CAF'), const [
        DashronymTextToken('CAFÉ '),
        match,
      ]);
    });

    test('Latin letters, accents, digits and underscores keep a word '
        'intact', () {
      for (final neighbor in const [
        'a',
        'É',
        'ß',
        'ệ',
        'Ａ',
        'e\u0301',
        'e\u0302\u0323',
        '\u0301',
        '1',
        '٢',
        '𝟚',
        '₂',
        '_',
      ]) {
        final input = '${neighbor}CAF CAF$neighbor';
        expect(parser.parse(input), [DashronymTextToken(input)], reason: input);
      }
    });

    test('a term can touch words in other scripts', () {
      for (final (before, after) in const [
        ('请安装', '后再继续'),
        ('この', 'を使用します'),
        ('\u304B\u3099', ''), // Kana with a separate voicing mark.
        ('𠮷', '𠮷'),
        ('辻\u{E0100}', ''), // An ideograph with a variation selector.
        ('', '를 설치하세요'),
        ('ติดตั้ง', 'ก่อน'),
        ('ที่', 'นี้'),
        ('ຕິດຕັ້ງ', 'ກ່ອນ'),
        ('ដំឡើង', 'មុន'),
        ('ဒီ', 'ကို'),
        ('', 'ों'), // Hindi, starting with a vowel sign.
        ('', '\u0947'), // A nonspacing vowel sign of another script.
        ('ال', ''),
        ('', '\u200Cها'), // Persian, joined with a zero-width non-joiner.
        ('ה', ''),
        ('', 'ом'),
        ('и\u0306', ''), // Cyrillic й as two characters.
        ('Δ', 'α'),
        ('µ', ''),
        ('𐐀', '𐐀'),
      ]) {
        expect(
          parser.parse('${before}CAF$after'),
          [
            if (before.isNotEmpty) DashronymTextToken(before),
            match,
            if (after.isNotEmpty) DashronymTextToken(after),
          ],
          reason: '$before|$after',
        );
      }
    });

    test('footnote marks and symbols separate words', () {
      for (final mark in const ['¹', '①', '™', '†', 'ℹ', 'ℹ\uFE0F', '\u00AD']) {
        expect(
          parser.parse('${mark}CAF$mark'),
          [DashronymTextToken(mark), match, DashronymTextToken(mark)],
          reason: mark,
        );
      }
      // A keycap ends in a mark that turns its digit into a symbol.
      expect(parser.parse('1\uFE0F\u20E3CAF'), const [
        DashronymTextToken('1\uFE0F\u20E3'),
        match,
      ]);
    });

    test('punctuation and emoji separate words and remain in the text', () {
      expect(parser.parse('CAF—CAF、😀CAF😀'), const [
        match,
        DashronymTextToken('—'),
        match,
        DashronymTextToken('、😀'),
        match,
        DashronymTextToken('😀'),
      ]);
    });

    test('emoji presentation preserves word boundaries on either side', () {
      final parser = DashronymParserCore(
        registry: DashronymRegistry({'SDK': 'Kit'}),
        config: const DashronymConfig(),
      );
      for (final symbol in const ['❤', '❤\uFE0E', '❤\uFE0F', '🖥\uFE0F']) {
        expect(
          parser.parse('${symbol}SDK$symbol'),
          [
            DashronymTextToken(symbol),
            const DashronymMatchToken(acronym: 'SDK', description: 'Kit'),
            DashronymTextToken(symbol),
          ],
          reason: 'Separator ${symbol.runes.toList()}',
        );
      }
      const words = 'E\u0301SDK SDK\u0301 E\uFE0FSDK SDK\uFE0F';
      expect(parser.parse(words), const [DashronymTextToken(words)]);
    });

    test('unpaired surrogates never consume an adjacent word', () {
      expect(parser.parse('A\uDC00CAF\uD800'), const [
        DashronymTextToken('A\uDC00'),
        match,
        DashronymTextToken('\uD800'),
      ]);
    });

    test('non-Latin terms still require explicit markers', () {
      final marked = DashronymParserCore(
        registry: DashronymRegistry({'東京': 'Tokyo'}),
        config: const DashronymConfig(),
      );
      expect(marked.parse('東京 a(東京)b'), const [
        DashronymTextToken('東京 a'),
        DashronymMatchToken(acronym: '東京', description: 'Tokyo'),
        DashronymTextToken('b'),
      ]);
    });

    test('disabling markers keeps parentheses around a bare term', () {
      final bareOnly = DashronymParserCore(
        registry: registry,
        config: DashronymConfig.withMarkers(acceptMarkers: const []),
      );
      expect(parser.parse('(CAF)'), const [match]);
      expect(bareOnly.parse('(CAF)'), const [
        DashronymTextToken('('),
        match,
        DashronymTextToken(')'),
      ]);
    });
  });

  test('bare matching remains conservative ALL-CAPS ASCII', () {
    final parser = DashronymParserCore(
      registry: DashronymRegistry({
        'OAuth': 'Open Authorization',
        'C++': 'C Plus Plus',
        '.NET': 'Microsoft .NET',
        'R&D': 'Research and Development',
        'API': 'Application Programming Interface',
      }),
      config: const DashronymConfig(enableBareAcronyms: true),
    );

    expect(
      parser.parse('OAuth C++ .NET R&D API'),
      const [
        DashronymTextToken('OAuth C++ .NET R&D '),
        DashronymMatchToken(
          acronym: 'API',
          description: 'Application Programming Interface',
        ),
      ],
    );
  });
}
