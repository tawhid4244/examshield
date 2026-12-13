# HANDOFF – read this first in a new Claude Code session

**Status (end of PHASE 1, 2026-12-04):** the full system is built. All Windows-side checks pass
(`bash tools/check.sh` → CHECK PASSED: LF only, bash -n on all scripts, shellcheck clean, 65 unit tests, release build).

## Done
- Everything in `docs/FEATURE_CHECKLIST.md` (F01–F31) has code + unit tests (or is interactive / docs).
- Installer for teammates lives in `install/` (D24): after any change run `bash tools/make-release.sh && cp dist/examshield-*.run install/`.
- 2026-12-13: one-line lab PC install (`join.sh`, D23); client installs curl before the key download; burst_save never stops a command.
- F31 (2026-12-06): CPU scheduling of per-PC jobs (SJF default, FCFS) + `examctl sched-report`; course mapping with EP1–EP3 in `docs/COURSE_MAPPING.md`.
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
Follow `docs/PHASE2_LINUX_TEST.md`. The user's real setup is below; it overrides the VM assumptions in CLAUDE.md §6.

## PHASE 2 setup chosen by the user (2026-12-05) – READ THIS
- **No VirtualBox.** Phase 2 runs on a **physical PC with Linux Mint** (Mint 22.x is based on Ubuntu 24.04; check
  `cat /etc/os-release` and note any difference in DECISIONS.md / TROUBLESHOOTING.md).
- **Claude Code runs on that Mint PC, so the Mint PC is the TEACHER SERVER.** Never install the *client* role on it:
  exam mode would block Claude Code's own internet connection.
- **Use LAN mode** (`--mode lan`): a home/office PC has one network card, and central mode would start a DHCP
  server on the user's real network (it must not). Central mode can only be tested on a machine with 2 network cards.
- **A second machine is needed as the lab PC** (any Ubuntu/Mint laptop or PC on the same router/Wi-Fi). Without it,
  only the server side can be tested. Fallback if there is no second machine: one VirtualBox VM *inside* the Mint PC
  as the lab PC, network "Bridged Adapter" (so it is on the same LAN as the server).
- Ask the user at the start: (1) is there a second machine for the lab PC, (2) its IP / OS.
- The server install changes the Mint PC: nginx default site, dnsmasq on the LAN IP (DNS only, no DHCP), an
  nftables table, `/etc/examshield`. `sudo ./examshield-install --uninstall` restores it. Tell the user this first.
- Integration tests in LAN mode: `run_matrix.sh` works the same (blocking comes from the lab PC's own firewall).
  Tests 1 (portal) uses `http://<server-ip>/portal/`.
