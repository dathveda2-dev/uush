## Summary

<!-- Briefly describe what this PR changes and why. -->

## Changes

-

## Verification Checklist

- [ ] `zig build test --summary all` passes
- [ ] `python3 tests/gauntlet.py` passes
- [ ] `mandoc -T lint man/uush.1` exits 0 with no warnings
- [ ] `python3 scripts/gen-docs.py --check` passes
- [ ] `bash -n install.sh` passes (if `install.sh` was modified)
- [ ] Updated `man/uush.1` / docs if user-facing behavior or cmdlets changed
