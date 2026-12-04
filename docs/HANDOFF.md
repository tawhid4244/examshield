# HANDOFF – read this first in a new Claude Code session

**Status (end of PHASE 1, 2026-12-04):** the full system is built. All Windows-side checks pass
(`bash tools/check.sh` → CHECK PASSED: LF only, bash -n on all scripts, shellcheck clean, 56 unit tests, release build).

## Done
- Everything in `docs/FEATURE_CHECKLIST.md` (F01–F30) has code + unit tests (or is interactive / docs).
- Release: `dist/examshield-1.0.0.run` (one-file installer), `.tar.gz`, `.zip`, `SHA256SUMS` (rebuild: `bash tools/make-release.sh`).

## Half-done / must be proven on Linux (PHASE 2)
- Real behaviour of nftables, dnsmasq whitelist (`address=/#/` + `server=/x/#`, see DECISIONS D3), netplan, nginx, udev, systemd timers.
- `tests/integration/run_matrix.sh` and `scale_test.sh` were only syntax/shellcheck-checked.
- The whiptail menu (`server/examshield`) was only syntax-checked.

## Not started
- Nothing from the feature list. Possible extras after Phase 2: `conntrack -F` at lock (D16).

## How to run the tests
```bash
bash tools/check.sh          # whole gate
bash tests/run_unit.sh       # unit tests only
bash tests/run_unit.sh agent # only files whose name contains "agent"
```
On Windows use Git Bash. shellcheck was installed with winget (`koalaman.shellcheck`).

## Where things are
- Server CLI `server/examctl`, menu `server/examshield`, installer `examshield-install`.
- Lab PC agent `client/examshield-agent`; firewalls `client/firewall-pc.sh`, `server/firewall-gateway.sh`.
- Shared helpers `common/lib.sh`. Fake commands for tests `tests/mocks/`.

## Next step
Follow `docs/PHASE2_LINUX_TEST.md` (inside the Ubuntu server VM: "Read CLAUDE.md and run PHASE 2").
