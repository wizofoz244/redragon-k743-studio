## Summary
Briefly describe what this PR changes and why.

Related issue(s): `#`

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Protocol / Native HID change
- [ ] Documentation / Community health
- [ ] CI / Build / Chore

## Platform Verification
Check all targets verified for this change:
- [ ] Simulator Mode (`flutter test`)
- [ ] WebHID (`flutter build web --release --pwa-strategy=none`)
- [ ] macOS Desktop (`flutter build macos --release`)
- [ ] Windows Desktop (`flutter build windows --release`)
- [ ] Real Hardware — Wired USB-C (`PID 0x019D`)
- [ ] Real Hardware — 2.4GHz Wireless (`PID 0x0150`)

## Safety, Quality & Compliance Checklist
- [ ] `dart format --output=none --set-exit-if-changed lib/ test/` passes
- [ ] `dart analyze --fatal-infos` passes
- [ ] `flutter test` passes (including `test/version_consistency_test.dart`)
- [ ] Protocol safety invariants preserved (RMW for LED/Matrix, `0x5A 0xA5` footers, `isIoBusy` concurrency guard, confirmation dialog for Factory Reset)
- [ ] Clean-room compliance verified (no proprietary binaries, vendor assets, or disassembly references)
- [ ] Zero PII in diffs, tests, docs, and commit messages
- [ ] Documentation and `CHANGELOG.md` updated where applicable
