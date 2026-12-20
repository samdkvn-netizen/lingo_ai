import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_ai/features/ai_call/presentation/avatar_2d_widget.dart';

void main() {
  group('Avatar2DWidget 8 real PNG character assets', () {
    test('all 8 Milo and Rex PNG files exist in assets/images/characters/', () {
      const expectedFiles = [
        'assets/images/characters/milo_idle.png',
        'assets/images/characters/milo_speaking.png',
        'assets/images/characters/milo_happy.png',
        'assets/images/characters/milo_confused.png',
        'assets/images/characters/rex_idle.png',
        'assets/images/characters/rex_speaking.png',
        'assets/images/characters/rex_tease.png',
        'assets/images/characters/rex_confused.png',
      ];
      for (final path in expectedFiles) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing $path');
        expect(file.lengthSync(), greaterThan(1000),
            reason: 'Asset $path appears empty');
      }
    });

    test('resolves Milo expressions and idle <-> speaking lip-sync', () {
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.milo,
          emotion: AvatarEmotion.idle,
          mouthOpen: false,
        ),
        'assets/images/characters/milo_idle.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.milo,
          emotion: AvatarEmotion.idle,
          mouthOpen: true,
        ),
        'assets/images/characters/milo_speaking.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.milo,
          emotion: AvatarEmotion.happy,
          mouthOpen: false,
        ),
        'assets/images/characters/milo_happy.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.milo,
          emotion: AvatarEmotion.confused,
          mouthOpen: true,
        ),
        'assets/images/characters/milo_confused.png',
      );
    });

    test('resolves Rex expressions and idle <-> speaking lip-sync', () {
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.rex,
          emotion: AvatarEmotion.idle,
          mouthOpen: false,
        ),
        'assets/images/characters/rex_idle.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.rex,
          emotion: AvatarEmotion.thinking,
          mouthOpen: true,
        ),
        'assets/images/characters/rex_speaking.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.rex,
          emotion: AvatarEmotion.playfulTease,
          mouthOpen: false,
        ),
        'assets/images/characters/rex_tease.png',
      );
      expect(
        Avatar2DWidget.assetPathFor(
          character: LingoCharacter.rex,
          emotion: AvatarEmotion.confused,
          mouthOpen: false,
        ),
        'assets/images/characters/rex_confused.png',
      );
    });

    testWidgets('renders Image.asset with gaplessPlayback for smooth lip-sync',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Avatar2DWidget(
            character: LingoCharacter.milo,
            emotion: AvatarEmotion.idle,
            mouthOpen: true,
            size: 180,
          ),
        ),
      ));

      final img = tester.widget<Image>(find.byType(Image));
      expect(img.gaplessPlayback, isTrue);
      expect(img.errorBuilder, isNotNull);
    });
  });
}
