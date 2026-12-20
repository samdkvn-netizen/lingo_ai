import 'package:flutter/material.dart';

/// Character identity for MVP v1.0 (matches DB seed in lingo_ai_schema.sql).
enum LingoCharacter { milo, rex }

extension LingoCharacterX on LingoCharacter {
  String get code => this == LingoCharacter.milo ? 'bunny_gentle' : 'fox_strict';
  String get displayName => this == LingoCharacter.milo ? 'Milo' : 'Rex';
}

/// 6 MVP expression states + mouth open/close for TTS lip-sync.
enum AvatarEmotion { idle, listening, thinking, happy, playfulTease, confused }

/// 2D character avatar backed by the 8 real PNG artworks in
/// `assets/images/characters/` with smooth `idle ↔ speaking` lip-sync and
/// expression switching (`happy` / `tease` / `confused`).
///
/// Automatically falls back to a clean vector character if any asset file is
/// missing or fails to decode.
class Avatar2DWidget extends StatelessWidget {
  final LingoCharacter character;
  final AvatarEmotion emotion;
  final bool mouthOpen; // driven from TTS speech / audio RMS amplitude
  final double size;

  const Avatar2DWidget({
    super.key,
    required this.character,
    this.emotion = AvatarEmotion.idle,
    this.mouthOpen = false,
    this.size = 180,
  });

  /// Resolves the exact 2D PNG asset path for [character], [emotion], and
  /// [mouthOpen] state.
  static String assetPathFor({
    required LingoCharacter character,
    required AvatarEmotion emotion,
    required bool mouthOpen,
  }) {
    const base = 'assets/images/characters';
    switch (character) {
      case LingoCharacter.milo:
        if (emotion == AvatarEmotion.confused) return '$base/milo_confused.png';
        if (mouthOpen) return '$base/milo_speaking.png';
        if (emotion == AvatarEmotion.happy ||
            emotion == AvatarEmotion.playfulTease) {
          return '$base/milo_happy.png';
        }
        return '$base/milo_idle.png';
      case LingoCharacter.rex:
        if (emotion == AvatarEmotion.confused) return '$base/rex_confused.png';
        if (mouthOpen) return '$base/rex_speaking.png';
        if (emotion == AvatarEmotion.playfulTease ||
            emotion == AvatarEmotion.happy) {
          return '$base/rex_tease.png';
        }
        return '$base/rex_idle.png';
    }
  }

  String get _semanticDescription {
    final name = character.displayName;
    if (mouthOpen && emotion != AvatarEmotion.confused) {
      return '$name đang nói';
    }
    return switch (emotion) {
      AvatarEmotion.idle => '$name đang chờ',
      AvatarEmotion.listening => '$name đang lắng nghe',
      AvatarEmotion.thinking => '$name đang suy nghĩ',
      AvatarEmotion.happy => '$name đang vui',
      AvatarEmotion.playfulTease => '$name đang trêu vui',
      AvatarEmotion.confused => '$name đang bối rối',
    };
  }

  @override
  Widget build(BuildContext context) {
    final assetPath = assetPathFor(
      character: character,
      emotion: emotion,
      mouthOpen: mouthOpen,
    );
    final borderColor = character == LingoCharacter.milo
        ? const Color(0xFF7FC8A9)
        : const Color(0xFFE8A33D);

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final decodedCacheWidth = (size * dpr).round().clamp(160, 720);

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: mouthOpen
                ? borderColor
                : borderColor.withValues(alpha: 0.45),
            width: mouthOpen ? 3.5 : 2.0,
          ),
          boxShadow: const [
            BoxShadow(
              blurRadius: 10,
              color: Colors.black26,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ClipOval(
          child: Image.asset(
            assetPath,
            width: size,
            height: size,
            cacheWidth: decodedCacheWidth,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            // Keeps previous frame painted during rapid idle <-> speaking swaps.
            gaplessPlayback: true,
            semanticLabel: _semanticDescription,
            errorBuilder: (context, error, stackTrace) => _VectorFallbackAvatar(
              character: character,
              emotion: emotion,
              mouthOpen: mouthOpen,
              size: size,
            ),
          ),
        ),
      ),
    );
  }
}

/// Vector fallback avatar used automatically if any PNG asset is unavailable.
class _VectorFallbackAvatar extends StatelessWidget {
  final LingoCharacter character;
  final AvatarEmotion emotion;
  final bool mouthOpen;
  final double size;

  const _VectorFallbackAvatar({
    required this.character,
    required this.emotion,
    required this.mouthOpen,
    required this.size,
  });

  bool get _isMilo => character == LingoCharacter.milo;

  Color get _fur => _isMilo ? const Color(0xFFF5EFE6) : const Color(0xFF5A6472);
  Color get _innerEar =>
      _isMilo ? const Color(0xFFF2B8C6) : const Color(0xFF3E4652);
  Color get _accent =>
      _isMilo ? const Color(0xFF7FC8A9) : const Color(0xFFE8A33D);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            child: Row(
              children: [
                _ear(),
                SizedBox(width: size * 0.30),
                _ear(),
              ],
            ),
          ),
          Container(
            margin: EdgeInsets.only(top: size * 0.22),
            width: size * 0.72,
            height: size * 0.62,
            decoration: BoxDecoration(
              color: _fur,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(blurRadius: 8, color: Colors.black26),
              ],
            ),
            child: CustomPaint(
              painter: _FacePainter(
                emotion: emotion,
                accent: _accent,
                isMilo: _isMilo,
                mouthOpen: mouthOpen,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ear() {
    final tall = _isMilo;
    return Container(
      width: size * 0.13,
      height: tall ? size * 0.34 : size * 0.22,
      decoration: BoxDecoration(
        color: _fur,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tall ? size * 0.08 : size * 0.02),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(size * 0.03),
        child: Container(
          decoration: BoxDecoration(
            color: _innerEar,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(tall ? size * 0.05 : size * 0.01),
            ),
          ),
        ),
      ),
    );
  }
}

/// Eyes / brows / mouth drawn per emotion for the vector fallback.
class _FacePainter extends CustomPainter {
  final AvatarEmotion emotion;
  final Color accent;
  final bool isMilo;
  final bool mouthOpen;

  _FacePainter({
    required this.emotion,
    required this.accent,
    required this.isMilo,
    required this.mouthOpen,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final eyePaint = Paint()..color = const Color(0xFF2B2B2B);
    final mouthPaint = Paint()
      ..color = const Color(0xFF7A3B3B)
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    final eyeY = size.height * 0.42;
    final eyeR = size.width * 0.055;
    final leftEye = Offset(cx - size.width * 0.18, eyeY);
    final rightEye = Offset(cx + size.width * 0.18, eyeY);

    switch (emotion) {
      case AvatarEmotion.idle:
        canvas.drawCircle(leftEye, eyeR, eyePaint);
        canvas.drawCircle(rightEye, eyeR, eyePaint);
        _smile(canvas, size, slight: true, p: mouthPaint);
        break;
      case AvatarEmotion.listening:
        canvas.drawCircle(leftEye, eyeR * 1.2, eyePaint);
        canvas.drawCircle(rightEye, eyeR * 1.2, eyePaint);
        canvas.drawCircle(Offset(cx, size.height * 0.68), eyeR, mouthPaint);
        break;
      case AvatarEmotion.thinking:
        _halfClosedEyes(canvas, leftEye, rightEye, eyeR, eyePaint);
        _flatMouth(canvas, size, mouthPaint);
        break;
      case AvatarEmotion.happy:
        _happyArcEyes(canvas, leftEye, rightEye, eyeR, eyePaint, accent);
        _smile(canvas, size, slight: false, p: mouthPaint);
        break;
      case AvatarEmotion.playfulTease:
        _wink(canvas, leftEye, rightEye, eyeR, eyePaint, accent);
        _smirk(canvas, size, mouthPaint);
        break;
      case AvatarEmotion.confused:
        _halfClosedEyes(canvas, leftEye, rightEye, eyeR, eyePaint);
        _wavyMouth(canvas, size, mouthPaint);
        break;
    }

    if (mouthOpen && emotion != AvatarEmotion.confused) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, size.height * 0.69),
          width: size.width * 0.18,
          height: size.height * 0.13,
        ),
        mouthPaint,
      );
    }
  }

  void _smile(Canvas c, Size s, {required bool slight, required Paint p}) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.03
      ..strokeCap = StrokeCap.round
      ..color = p.color;
    final rect = Rect.fromCenter(
      center: Offset(s.width / 2, s.height * (slight ? 0.66 : 0.64)),
      width: s.width * (slight ? 0.22 : 0.30),
      height: s.height * (slight ? 0.10 : 0.18),
    );
    c.drawArc(rect, 0.15, 2.84, false, stroke);
  }

  void _smirk(Canvas c, Size s, Paint p) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.03
      ..strokeCap = StrokeCap.round
      ..color = p.color;
    final path = Path()
      ..moveTo(s.width * 0.38, s.height * 0.68)
      ..quadraticBezierTo(
          s.width * 0.54, s.height * 0.72, s.width * 0.64, s.height * 0.62);
    c.drawPath(path, stroke);
  }

  void _flatMouth(Canvas c, Size s, Paint p) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.03
      ..strokeCap = StrokeCap.round
      ..color = p.color;
    c.drawLine(Offset(s.width * 0.40, s.height * 0.68),
        Offset(s.width * 0.60, s.height * 0.68), stroke);
  }

  void _wavyMouth(Canvas c, Size s, Paint p) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.03
      ..color = p.color;
    final path = Path()
      ..moveTo(s.width * 0.38, s.height * 0.68)
      ..quadraticBezierTo(
          s.width * 0.44, s.height * 0.63, s.width * 0.50, s.height * 0.68)
      ..quadraticBezierTo(
          s.width * 0.56, s.height * 0.73, s.width * 0.62, s.height * 0.68);
    c.drawPath(path, stroke);
  }

  void _halfClosedEyes(Canvas c, Offset l, Offset r, double er, Paint p) {
    c.drawLine(Offset(l.dx - er, l.dy), Offset(l.dx + er, l.dy), p);
    c.drawLine(Offset(r.dx - er, r.dy), Offset(r.dx + er, r.dy), p);
  }

  void _happyArcEyes(
      Canvas c, Offset l, Offset r, double er, Paint p, Color a) {
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = er * 0.9
      ..color = p.color;
    for (final e in [l, r]) {
      c.drawArc(
          Rect.fromCircle(center: e, radius: er * 1.6), 3.6, 2.6, false, arc);
    }
    final blush = Paint()..color = a.withValues(alpha: 0.4);
    c.drawCircle(Offset(l.dx - er * 2.5, l.dy + er * 2), er * 1.4, blush);
    c.drawCircle(Offset(r.dx + er * 2.5, r.dy + er * 2), er * 1.4, blush);
  }

  void _wink(Canvas c, Offset l, Offset r, double er, Paint p, Color a) {
    c.drawCircle(l, er, p);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = er * 0.9
      ..color = p.color;
    c.drawArc(
        Rect.fromCircle(center: r, radius: er * 1.5), 3.6, 2.6, false, arc);
    final blush = Paint()..color = a.withValues(alpha: 0.35);
    c.drawCircle(Offset(r.dx + er * 2.2, r.dy + er * 2), er * 1.2, blush);
  }

  @override
  bool shouldRepaint(covariant _FacePainter old) =>
      old.emotion != emotion ||
      old.mouthOpen != mouthOpen ||
      old.isMilo != isMilo;
}
