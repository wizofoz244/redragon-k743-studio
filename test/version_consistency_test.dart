import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:redragon_k743_studio/protocol/k743_constants.dart';

void main() {
  test(
    'pubspec.yaml version, build number, CHANGELOG.md, and K743Constants match',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final changelog = File('CHANGELOG.md').readAsStringSync();

      final pubMatch = RegExp(
        r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)',
        multiLine: true,
      ).firstMatch(pubspec);
      final chgMatch = RegExp(
        r'^##\s+\[([0-9]+\.[0-9]+\.[0-9]+)\]',
        multiLine: true,
      ).firstMatch(changelog);

      expect(
        pubMatch,
        isNotNull,
        reason: 'version+build not found in pubspec.yaml',
      );
      expect(
        chgMatch,
        isNotNull,
        reason: 'version heading not found in CHANGELOG.md',
      );
      expect(pubMatch!.group(1), chgMatch!.group(1));
      expect(K743Constants.appVersion, pubMatch.group(1));
      expect(K743Constants.buildNumber, pubMatch.group(2));
    },
  );
}
