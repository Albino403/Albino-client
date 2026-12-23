import 'dart:ui';

final _token = RegExp(r'[MLHVCZ]|-?[0-9]+(?:\.[0-9]+)?');

/// Reads the absolute M/L/H/V/C/Z commands used by Figma's SVG exports.
Path parseSvgPath(String data) {
  final tokens = _token.allMatches(data).map((m) => m[0]!).toList();
  final path = Path();
  var x = 0.0;
  var y = 0.0;
  var i = 0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    var command = tokens[i++];
    // Coordinates that follow a command without a letter repeat it.
    if (!RegExp('[A-Z]').hasMatch(command)) {
      throw FormatException('Unsupported path token', command);
    }
    do {
      switch (command) {
        case 'M':
          path.moveTo(x = next(), y = next());
          command = 'L';
        case 'L':
          path.lineTo(x = next(), y = next());
        case 'H':
          path.lineTo(x = next(), y);
        case 'V':
          path.lineTo(x, y = next());
        case 'C':
          path.cubicTo(next(), next(), next(), next(), x = next(), y = next());
        case 'Z':
          path.close();
      }
    } while (command != 'Z' &&
        i < tokens.length &&
        !RegExp('[A-Z]').hasMatch(tokens[i]));
  }
  return path;
}
