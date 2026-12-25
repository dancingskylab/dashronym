// Run "dart docs/brand/generate.dart" from the repository root.
// All paths are drawn in SVG units. The mark and lettering need no fonts.
import 'dart:io';
import 'dart:math' as math;

const ink = '#111539';
const mint = '#71F4D0';
const paper = '#F7F8FF';

// The counter of the D is a definition bubble. Its baseline continues as
// the dotted underline that identifies a term in a Dashronym paragraph.
const mark =
    '''
<defs>
  <linearGradient id="d" x2=".85" y2="1">
    <stop stop-color="#B5A1FF"/><stop offset=".53" stop-color="#8378FC"/>
    <stop offset="1" stop-color="#5D57E2"/>
  </linearGradient>
</defs>
<path d="M12 20Q12 9 23 9H66A51 51 0 0 1 66 111H23Q12 111 12 100Z" fill="url(#d)"/>
<path d="M39 41Q39 34 46 34H66A25 25 0 0 1 66 84H56L42 94Q39 96 39 92Z" fill="$ink"/>
<path d="M52 59H72" stroke="$mint" stroke-width="10" stroke-linecap="round"/>
<path d="M17 124H29M45 124H57M73 124H85" stroke="$mint" stroke-width="10" stroke-linecap="round"/>
''';

// The rounded terminals echo the dash inside the mark.
const lettering =
    '''
<g fill="none" stroke="$paper" stroke-width="10.8" stroke-linejoin="round" stroke-linecap="round">
  <path d="M5 6H23C61 6 61 61 23 61H5Z"/>
  <path transform="translate(7)" d="M98 24V61M98 42.5A19 19 0 1 1 60 42.5A19 19 0 1 1 98 42.5"/>
  <path transform="translate(8)" d="M141 28C133 21 113 21 113 33S143 38 143 51C143 64 122 65 112 57"/>
  <path transform="translate(9)" d="M157 3V61M157 42C157 19 191 15 191 41V61"/>
  <path transform="translate(9)" d="M207 24V61M207 43Q208 24 226 24"/>
  <circle cx="269" cy="42.5" r="19"/>
  <path transform="translate(17)" d="M286 24V61M286 42C286 19 320 15 320 41V61"/>
  <path transform="translate(19)" d="M332 24L349 60M367 24L347 68Q343 79 332 78"/>
  <path transform="translate(22)" d="M379 24V61M379 41C379 19 409 16 409 40V61M409 41C409 19 439 16 439 40V61"/>
</g>
''';

String contours() {
  final paths = StringBuffer();
  for (var i = 0; i < 22; i++) {
    final delta = (math.sin(i / 7) * 48).round();
    paths.writeln(
      '<path d="M${545 + 9 * i} 335 Q${816 + delta} ${234 + i * 12} ${894 + 16 * i} 299 T1320 ${120 + 13 * i}"/>',
    );
  }
  return '<g fill="none" stroke="#8E81FF" opacity=".18" stroke-width="1.3">$paths</g>';
}

String svg(String title, int width, int height, String body) =>
    '''
<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height" role="img">
<title>$title</title>
$body</svg>
''';

void main() {
  File('example/web/mark.svg')
      .writeAsStringSync(svg('Dashronym', 128, 140, mark));
  final banner =
      '''
<defs>
  <linearGradient id="night" x2="1" y2=".6">
    <stop stop-color="#101430"/><stop offset=".56" stop-color="#181B43"/><stop offset="1" stop-color="#302767"/>
  </linearGradient>
  <radialGradient id="glow">
    <stop stop-color="#6052D7" stop-opacity=".58"/><stop offset="1" stop-color="#6052D7" stop-opacity="0"/>
  </radialGradient>
  <pattern id="dots" width="22" height="22" patternUnits="userSpaceOnUse">
    <circle cx="11" cy="11" r="1.7" fill="#D3CCFF" opacity=".18"/>
  </pattern>
  <clipPath id="crop"><rect width="1280" height="312" rx="32"/></clipPath>
</defs>
<g clip-path="url(#crop)">
  <rect width="1280" height="312" fill="url(#night)"/>
  <ellipse cx="1020" cy="155" rx="380" ry="280" fill="url(#glow)"/>
  <rect x="790" width="490" height="312" fill="url(#dots)"/>
  ${contours()}
  <g transform="translate(50 69) scale(1.21)">$mark</g>
  <g transform="translate(230 80) scale(1.1)">$lettering</g>
  <g font-family="Avenir Next,Segoe UI,Arial,sans-serif">
    <text x="231" y="216" fill="#D7D7FD" font-size="35" font-weight="500">Inline definitions for Flutter</text>
    <g transform="translate(822 59) rotate(-4 181 40)">
      <path fill="$mint" d="M20 0H355Q375 0 375 20V55Q375 75 355 75H254L238 92L222 75H20Q0 75 0 55V20Q0 0 20 0Z"/>
      <text x="187.5" text-anchor="middle" y="47" fill="$ink" font-size="26" font-weight="600">Software Development Kit</text>
    </g>
    <g font-size="42" fill="$paper">
      <text x="995" y="211" text-anchor="end">Install the</text>
      <text x="1008" y="211" font-weight="700" fill="$mint">SDK</text>
      <text x="1104" y="211">.</text>
    </g>
  </g>
  <path d="M1012 224H1096" stroke="$mint" stroke-width="5" stroke-linecap="round" stroke-dasharray="2 10"/>
  <path transform="translate(4 13)" d="M1081 202L1091 255L1102 241L1114 264L1126 258L1114 235L1133 234Z" stroke="$ink" stroke-linejoin="round" stroke-width="4" fill="white"/>
  <path d="M797 108Q798 125 815 126Q798 127 797 144Q796 127 779 126Q796 125 797 108Z" fill="#FFE0A3"/>
  <path d="M1196 165Q1197 177 1209 178Q1197 179 1196 191Q1195 179 1183 178Q1195 177 1196 165Z" fill="$paper"/>
</g>
''';
  File('docs/brand/banner.svg').writeAsStringSync(
    svg(
      'Dashronym — Inline definitions for Flutter. SDK means Software Development Kit.',
      1280,
      312,
      banner,
    ),
  );
}
