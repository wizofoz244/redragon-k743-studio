import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pubspec.yaml version matches latest CHANGELOG.md release', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final changelog = File('CHANGELOG.md').readAsStringSync();

    final pubMatch = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true)
        .firstMatch(pubspec);
    final chgMatch = RegExp(r'^##\s+\[([0-9]+\.[0-9]+\.[0-9]+)\]', multiLine: true)
        .firstMatch(changelog);

    expect(pubMatch, isNotNull, reason: 'version not found in pubspec.yaml');
    expect(chgMatch, isNotNull, reason: 'version heading not found in CHANGELOG.md');
    expect(pubMatch!.group(1), chgMatch!.group(1));
  });
}
