import 'package:albino_client/features/translator/svg_path.dart';
import 'package:flutter/material.dart';

/// The 686×460 game illustration of the Figma personal translation screen,
/// stored as its original path data. It is an example, not a captured screen.
class VillageScene extends StatelessWidget {
  const VillageScene({super.key});

  static const size = Size(686, 460);

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: size, painter: _VillagePainter());
}

class _Shape {
  const _Shape(this.data, this.color, {this.gradient});

  final String data;
  final Color? color;
  final LinearGradient? gradient;
}

class _Layer {
  const _Layer({required this.opacity, required this.shapes});

  final double opacity;
  final List<_Shape> shapes;
}

const _sky = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xff172a43), Color(0xff678489)],
);
const _ground = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xff4b6161), Color(0xff202d39)],
);

class _VillagePainter extends CustomPainter {
  const _VillagePainter();

  static final _paths = [
    for (final layer in _layers)
      [for (final shape in layer.shapes) parseSvgPath(shape.data)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(
        size.width / VillageScene.size.width,
        size.height / VillageScene.size.height,
      )
      ..clipRect(Offset.zero & VillageScene.size);
    for (var i = 0; i < _layers.length; i++) {
      final layer = _layers[i];
      if (layer.opacity < 1) {
        canvas.saveLayer(
          Offset.zero & VillageScene.size,
          Paint()..color = Colors.black.withValues(alpha: layer.opacity),
        );
      }
      for (var j = 0; j < layer.shapes.length; j++) {
        final shape = layer.shapes[j];
        final path = _paths[i][j];
        final paint = Paint();
        if (shape.gradient case final gradient?) {
          paint.shader = gradient.createShader(path.getBounds());
        } else {
          paint.color = shape.color!;
        }
        canvas.drawPath(path, paint);
      }
      if (layer.opacity < 1) canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VillagePainter oldDelegate) => false;
}

const _layers = [
  _Layer(
    opacity: 1,
    shapes: [_Shape('M686 0H0V460H686V0Z', null, gradient: _sky)],
  ),
  _Layer(
    opacity: 0.09,
    shapes: [
      _Shape(
        'M371.001 168C408.004 168 438.001 138.003 438.001 101C438.001'
        ' 63.9968 408.004 33.9998 371.001 33.9998C333.998 33.9998'
        ' 304.001 63.9968 304.001 101C304.001 138.003 333.998 168'
        ' 371.001 168Z',
        Color(0xffb6c7ae),
      ),
    ],
  ),
  _Layer(
    opacity: 0.12,
    shapes: [
      _Shape(
        'M371 154C400.271 154 424 130.271 424 101C424 71.729 400.271'
        ' 48.0001 371 48.0001C341.729 48.0001 318 71.729 318 101C318'
        ' 130.271 341.729 154 371 154Z',
        Color(0xffcfd5aa),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M371 140C392.539 140 410 122.539 410 101C410 79.4608 392.539'
        ' 61.9999 371 61.9999C349.461 61.9999 332 79.4608 332 101C332'
        ' 122.539 349.461 140 371 140Z',
        Color(0xffd2d9b2),
      ),
    ],
  ),
  _Layer(
    opacity: 0.55,
    shapes: [
      _Shape(
        'M288 58.6C288.883 58.6 289.6 57.8836 289.6 57C289.6 56.1163'
        ' 288.883 55.4 288 55.4C287.116 55.4 286.4 56.1163 286.4 57'
        'C286.4 57.8836 287.116 58.6 288 58.6Z',
        Color(0xffd6e3dd),
      ),
      _Shape(
        'M103.999 76.2C104.662 76.2 105.199 75.6628 105.199 75'
        'C105.199 74.3373 104.662 73.8 103.999 73.8C103.337 73.8'
        ' 102.799 74.3373 102.799 75C102.799 75.6628 103.337 76.2'
        ' 103.999 76.2Z',
        Color(0xffd6e3dd),
      ),
      _Shape(
        'M465.999 35.4001C466.773 35.4001 467.399 34.7733 467.399'
        ' 34.0001C467.399 33.2269 466.773 32.6001 465.999 32.6001'
        'C465.226 32.6001 464.599 33.2269 464.599 34.0001C464.599'
        ' 34.7733 465.226 35.4001 465.999 35.4001Z',
        Color(0xffd6e3dd),
      ),
      _Shape(
        'M549.999 113.3C550.717 113.3 551.299 112.718 551.299 112'
        'C551.299 111.282 550.717 110.7 549.999 110.7C549.281 110.7'
        ' 548.699 111.282 548.699 112C548.699 112.718 549.281 113.3'
        ' 549.999 113.3Z',
        Color(0xffd6e3dd),
      ),
      _Shape(
        'M242.999 117.1C243.607 117.1 244.099 116.607 244.099 116'
        'C244.099 115.392 243.607 114.9 242.999 114.9C242.392 114.9'
        ' 241.899 115.392 241.899 116C241.899 116.607 242.392 117.1'
        ' 242.999 117.1Z',
        Color(0xffd6e3dd),
      ),
      _Shape(
        'M73.0002 118C73.5525 118 74.0002 117.552 74.0002 117C74.0002'
        ' 116.448 73.5525 116 73.0002 116C72.4479 116 72.0002 116.448'
        ' 72.0002 117C72.0002 117.552 72.4479 118 73.0002 118Z',
        Color(0xffd6e3dd),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M0 192L130 83.0001L209 176L256 135L333 238L436 122L525 206'
        'L583 162L686 204V460H0V192Z',
        Color(0xff415a66),
      ),
    ],
  ),
  _Layer(
    opacity: 0.65,
    shapes: [
      _Shape(
        'M80.9994 124L129.999 83.0001L168.999 129L124.999 112L80.9994'
        ' 124ZM403.999 160L435.999 122L478.999 162L437.999 148'
        'L403.999 160Z',
        Color(0xff91a8a3),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M0 244L104 171L195 257L301 218L365 260L465 196L537 236L586'
        ' 189L686 236V460H0V244Z',
        Color(0xff334b55),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M0 298C63.3333 275.334 134 272.334 212 289C290 305.667'
        ' 355.667 304.667 409 286C462.333 267.334 554.667 269 686 291'
        'V460H0V298Z',
        null,
        gradient: _ground,
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M35.0008 323H4.00081L16.0008 305H9.00081L22.0008 282H15.0008'
        'L32.0008 246L51.0008 282H43.0008L56.0008 305H45.0008L62.0008'
        ' 323H35.0008Z',
        Color(0xff273e43),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M583 300H553L568 277H559L576 251H568L586 214L604 251H595L613'
        ' 277H602L618 300H583Z',
        Color(0xff273e43),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M640 324H605L621 299H611L631 269H621L643 225L665 269H654L674'
        ' 299H662L680 324H640Z',
        Color(0xff273e43),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M546 294H521L533 276H525L539 253H531L548 219L565 253H558L572'
        ' 276H563L576 294H546Z',
        Color(0xff273e43),
      ),
    ],
  ),
  _Layer(
    opacity: 0.64,
    shapes: [
      _Shape(
        'M270 460H635C582 413 523 377 439 344C409 331 381 323 384 310'
        'C387 301 399 293 411 283L399 282C373 300 352 307 363 323C377'
        ' 342 430 352 421 367C408 391 339 415 270 460Z',
        Color(0xff7d7770),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M0 411C66.6667 385 137.333 378.667 212 392C286.667 405.333'
        ' 319.333 418.333 310 431L250 460H0V411ZM686 344C649.333'
        ' 343.333 610.667 354.333 570 377C622.667 385.667 661.333'
        ' 403.667 686 431V344Z',
        Color(0xff24373e),
      ),
    ],
  ),
  _Layer(
    opacity: 0.9,
    shapes: [
      _Shape('M523 260V309H462V259L490 240L523 260Z', Color(0xff273742)),
      _Shape(
        'M453 263L489 227L532 262L524 267L489 242L459 268L453 263Z',
        Color(0xff1c2d3c),
      ),
      _Shape(
        'M478 271H489V284H478V271ZM496 271H507V284H496V271Z',
        Color(0xffc8a271),
      ),
      _Shape(
        'M363.001 274V305H319.001V274L340.001 259L363.001 274Z',
        Color(0xff31404a),
      ),
      _Shape(
        'M313 278L341 250L370 277L364 281L341 263L318 281L313 278Z',
        Color(0xff243440),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [_Shape('M85 241H305V364H85V241Z', Color(0xff776e60))],
  ),
  _Layer(
    opacity: 1,
    shapes: [_Shape('M255 241H305V364H255V241Z', Color(0xff51534d))],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M72.0003 244L161 137L256 152L323 244L256 252L118 253L72.0003'
        ' 244Z',
        Color(0xff292f42),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M70 244L161 137L256 152L323 244L303 251L246 167L165 156L86'
        ' 250L70 244Z',
        Color(0xff414051),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape('M110 219L172 154L233 164L271 218L110 219Z', Color(0xff393747)),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M85 261H305V269H85V261ZM93 325H254V332H93V325Z',
        Color(0xff4a4645),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M95 250H104V362H95V250ZM139 254H147V361H139V254ZM241 250H250'
        'V362H241V250Z',
        Color(0xff403f3d),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M163 359V311C163 304.635 165.528 298.53 170.029 294.029'
        'C174.53 289.529 180.634 287 187 287C193.365 287 199.469'
        ' 289.529 203.97 294.029C208.471 298.53 211 304.635 211 311'
        'V359H163Z',
        Color(0xff34353a),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M180.999 356V316C180.999 312.817 182.264 309.765 184.514'
        ' 307.515C186.765 305.264 189.817 304 192.999 304C196.182 304'
        ' 199.234 305.264 201.485 307.515C203.735 309.765 204.999'
        ' 312.817 204.999 316V356H180.999Z',
        Color(0xff262f35),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M114.001 272H134.001V308H114.001V272ZM225.001 272H240.001'
        'V306H225.001V272ZM271.001 276H291.001V310H271.001V276Z',
        Color(0xffd8a65f),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M120.001 272H124.001V308H120.001V272ZM114.001 287H134.001'
        'V291H114.001V287ZM231.001 272H235.001V306H231.001V272Z'
        'M225.001 287H240.001V291H225.001V287ZM279.001 276H283.001'
        'V310H279.001V276ZM271.001 291H291.001V295H271.001V291Z',
        Color(0xff634b40),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [_Shape('M85 361H303V369H85V361Z', Color(0xff3b423f))],
  ),
  _Layer(
    opacity: 0.6,
    shapes: [
      _Shape(
        'M445 373C464.33 373 480 369.866 480 366C480 362.134 464.33'
        ' 359 445 359C425.67 359 410 362.134 410 366C410 369.866'
        ' 425.67 373 445 373Z',
        Color(0xff282d31),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M438 336L432 361H440L447 343L454 361H463L457 333L438 336Z',
        Color(0xff252b36),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M437 309L455 308L470 337L463 341L458 330L461 347H431L434 329'
        'L425 338L420 333L437 309Z',
        Color(0xff514051),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M429.001 335L439.001 311L452.001 312L461.001 339L448.001 341'
        'L429.001 335Z',
        Color(0xff705468),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M446 312C450.971 312 455 307.97 455 303C455 298.029 450.971'
        ' 294 446 294C441.03 294 437 298.029 437 303C437 307.97'
        ' 441.03 312 446 312Z',
        Color(0xffbb927c),
      ),
    ],
  ),
  _Layer(
    opacity: 1,
    shapes: [
      _Shape(
        'M434.001 304L437.001 293L446.001 288L455.001 295L458.001 305'
        'L449.001 302L442.001 304H434.001Z',
        Color(0xff393448),
      ),
    ],
  ),
  _Layer(
    opacity: 0.65,
    shapes: [
      _Shape(
        'M333 394L359 391L365 394L343 397L333 394ZM381 379L395 376'
        'L406 379L387 382L381 379ZM466 401L493 399L501 403L478 405'
        'L466 401ZM491 424L524 422L539 427L504 429L491 424ZM342 431'
        'L378 428L386 432L354 436L342 431Z',
        Color(0xffa29c81),
      ),
    ],
  ),
];
