# ExamShield — Master Build Prompt for Claude Code

> **How to use:** Create an empty folder `examshield` on the Windows PC, save this file inside it as `CLAUDE.md`, open Claude Code in that folder and say:
> **"Read CLAUDE.md and run PHASE 1 completely."**
> Later, inside the Linux server VM, open Claude Code in the same project and say:
> **"Read CLAUDE.md and run PHASE 2."**

---

## 0. Who you are and what you must deliver

You are a senior Linux systems engineer and a careful teacher. Build **ExamShield**: a complete, **ready-to-install Linux software package** that lets a teacher lock a whole computer lab into exam mode with one command.

You work in **two phases**:

- **PHASE 1 (now, on a Windows PC):** build the **entire system**, every feature in Section 3, and test **everything that can be tested on Windows** (syntax, lint, unit tests with mocked system commands, config generation, report generation, packaging). When finished, report: *"The full system is built. All Windows-side tests pass. I expect it to work on Linux. Ready for PHASE 2."*
- **PHASE 2 (later, inside a Linux VM):** install it for real on VirtualBox VMs, run the real integration tests, fix every bug, and confirm every feature works.

The users are university students (CSE 324 Operating Systems Lab, Daffodil International University). They must **understand and explain every part to their teacher**, so simplicity and clarity matter as much as working code.

**Golden rule: build one feature → reverse-check it → test it → record it → only then move on.** Nothing in Section 3 may be forgotten.

---

## ⏱ 0.1 TIME-BOX MODE: read this first (PHASE 1)

**The user has only about 60–80 minutes of usage left this week** (deadline around 12:15–12:30 local time). Work at **maximum speed and maximum quality**, using your full capability:

1. **Do not ask questions.** Make sensible defaults, write them in `docs/DECISIONS.md`, and keep going.
2. **Parallelise.** Use sub-agents / parallel tasks wherever modules are independent (e.g. server side, lab PC agent, report, docs, unit tests in parallel), then integrate and reverse-check them yourself.
3. **Minimal chatter.** No long explanations while working. Short status lines only. Spend the budget on code and tests.
4. **Priority tiers: finish each tier completely (built + reverse-checked + unit-tested) before starting the next.** If time runs out, the earlier tiers must already be a working system.
   - **Tier 1, the working core (first ~35 min):** M0 skeleton + `lib.sh` + mocks; installer with both roles (F01, central mode of F02); pairing + PC list (F03, F04); central gateway + DNS whitelist + gateway firewall (F06–F08); lab PC agent with local firewall, USB block, app blocker, student policy, self-repair (F09, F11–F14); `examctl check / start / stop / status / allow` with the parallel engine (F10 basic `--allow`, F15–F19); demo portal (F22); `docs/INSTALL.md` + `docs/PHASE2_LINUX_TEST.md` + integration `run_matrix.sh` (F26 part).
   - **Tier 2, complete features (next ~25 min):** logging + report CSV/HTML (F20, F21); teacher whiptail menu (F23); uninstall + emergency unlock (F24); presets + `disallow` + `allowed` + `test-site` (F10 full); LAN mode (F02 full); scale test; release package (F27).
   - **Tier 3, polish (remaining time):** `HOW_IT_WORKS.md`, `VIVA_CHEATSHEET.md`, `DEMO_SCRIPT.md`, `SCREENSHOTS.md`, `TROUBLESHOOTING.md`; more unit tests; shellcheck clean-up.
5. **Save progress constantly, so nothing is lost if the session stops suddenly.** After every module: `git commit` (initialise git at the start), update `docs/FEATURE_CHECKLIST.md`, and update **`docs/HANDOFF.md`** with: what is done, what is half-done (exact file and next step), what is not started, and how to run the tests. A new Claude Code session must be able to continue from `HANDOFF.md` alone.
6. **At about 50 minutes, or if you sense the budget is low:** stop starting new features. Run `tools/check.sh`, fix failures, build the release, write the final summary (Section 5.4) and `HANDOFF.md`. A smaller system that is fully working and tested is better than a bigger one that is broken.

---

## 1. What ExamShield does (the story)

During a lab exam, students can open Google/ChatGPT, chat on Telegram/Discord, or copy notes from a pen drive. ExamShield fixes this at the **operating-system and network level**:

1. The teacher installs ExamShield on a **teacher server** PC and on every **lab PC** (role chosen during install).
2. Before the exam, the teacher enters the **exam website(s)** (domain or IP).
3. The teacher runs **`examctl start`** (or picks "START" in a text menu). On every lab PC:
   - only the allowed exam website(s) open; **everything else is blocked** (other sites, 8.8.8.8, direct IPs, VPN, DNS-over-HTTPS);
   - **USB pen drives stop working** (keyboard and mouse still work);
   - **chat apps are killed** if opened;
   - students have **no sudo**, so they cannot undo anything;
   - exam mode **survives a reboot** (self-repair);
   - every **login** and every **blocked attempt** is logged.
4. **`examctl stop`** restores everything. **`examctl report`** produces a CSV + HTML report.

The commands and output format must match the students' presentation: `examctl check`, `examctl start --lab 504`, `examctl stop`, `examctl report`, and the 5-step start output in M8.

---

## 2. Deployment model

### 2.1 Roles (chosen at install time)
- **Teacher Server**: controls the lab, runs DNS (and DHCP + gateway in central mode), web portal, reports, `examctl`, teacher menu.
- **Lab PC**: runs `examshield-agent` (USB block, app blocker, local firewall, self-repair, logging). Controlled by the server over SSH.

### 2.2 Network modes (chosen when installing the Teacher Server)
| | **Central mode (default, primary)** | **Existing-LAN mode (option)** |
|---|---|---|
| Setup | Server has 2 NICs: one to the internet, one to the lab switch / VirtualBox Internal Network `examnet`. Lab PCs connect only to the lab side. | Lab PCs and server are already on the university LAN with its own router/DHCP. We do not change the network. |
| Server provides | DHCP, DNS, NAT gateway, gateway firewall | DNS only (**DHCP must be OFF**, or it would break the university network) |
| Blocking happens at | Server gateway **and** each lab PC's local firewall | Each lab PC's local firewall |
| If server goes down | No internet at all (fail-closed) | Local firewall keeps blocking (fail-closed) |

**Unified design:** the lab PC agent **always** applies its own local firewall in exam mode (both modes). The server gateway firewall is an extra layer in central mode only.

### 2.3 Scale
Works for **N lab PCs, 1 to 25 per lab**, with no code changes. Tested with 1–3 VMs plus fake entries (scale test).

### 2.4 Default addressing (central mode, all values in config)
- Lab network `10.10.10.0/24`; server `10.10.10.1`; DHCP range `10.10.10.100–10.10.10.150`
- Domain `exam.lan`; demo portal `http://portal.exam.lan` (in LAN mode: `http://<server-ip>/portal/`)

---

## 3. Requirements: the complete feature list

Every requirement has an ID. **Each ID must appear in `docs/FEATURE_CHECKLIST.md` with: file(s), test(s), Phase-1 status, Phase-2 status.**

### Installation and setup
- **F01 Single installer with role selection.** One script `sudo ./examshield-install` with a menu: `[1] Teacher Server  [2] Lab PC`. Also non-interactive flags: `--role server|client --mode central|lan --server <ip> --code <pairing-code> --yes`. Idempotent (safe to run twice). Prints a clear success summary.
- **F02 Network mode selection** on the server: central (default) or LAN. In central mode: detect/ask the internet NIC and lab NIC, set a static IP on the lab NIC via netplan, enable IP forwarding persistently, NAT masquerade, DHCP on the lab NIC only. In LAN mode: no DHCP, no NAT, DNS only.
- **F03 Pairing (secure-enough for a prototype).** Server install generates a random pairing code (e.g. `4829-13`) and an SSH key pair for admin user `examadmin`. The server publishes its public key at `http://<server>/examshield/pair/<code>/server.pub`. The lab PC installer asks for the server address (auto-suggest the default gateway in central mode) and the code, downloads the key (wrong code → 404 → clear error), creates `examadmin` with that key only, and installs a **restricted sudoers rule**: `examadmin ALL=(root) NOPASSWD: /usr/local/sbin/examshield-agent`. Document the limitation (plain HTTP on a trusted lab network).
- **F04 Discovery and PC list.** `/etc/examshield/pcs.list` (name, IP, optional MAC) is the single source of truth. `examctl discover`: central mode reads the dnsmasq leases; LAN mode scans the configured subnet in parallel. A host counts as a lab PC only if it accepts the server's SSH key. Also `examctl add <name> <ip>` and `examctl remove <name>`. Lab PC installer prints its name and IP at the end.
- **F05 One config file** `/etc/examshield/examshield.conf` (sourced by all scripts; permissions 600; commented example in repo): mode, NICs, IPs, DHCP range, domain, allowed domains, app blacklist, student user name, lab name, `MAX_PARALLEL=10`, `SSH_TIMEOUT=5`, log paths. **Presets** in `config/presets/*.list` (e.g. `google-forms.list` with all domains Google Forms needs, `demo-portal.list`).

### Network lock
- **F06 Central gateway base.** dnsmasq DHCP + DNS, `portal.exam.lan → server IP`, NAT. Handle the `systemd-resolved` port-53 conflict while keeping the server's own DNS working.
- **F07 DNS whitelist.** Normal mode: forward all queries. Exam mode: answer only allowed domains (and their subdomains); everything else NXDOMAIN; log every query (`log-queries` to a file). Use dnsmasq `ipset=`/`nftset=` so the resolved IPs of allowed domains are added automatically to the allowlist set.
- **F08 Gateway firewall (central mode).** Exam mode FORWARD: allow established/related; allow lab → allowlist set on TCP 80/443; drop + log everything else (prefix `EXAMSHIELD-DROP`). Normal mode: forward + NAT. INPUT always allows DNS/DHCP/HTTP from the lab and SSH as needed.
- **F09 Lab PC local firewall (both modes).** Exam mode OUTPUT: allow loopback, established, everything to the server IP, DNS **only** to the server, HTTP/HTTPS only to allowlist IPs; drop + log the rest (prefix `EXAMSHIELD-PC-DROP`). Point the PC's DNS to the server during exam mode (e.g. `resolvectl`) and restore it afterwards. Allowlist IPs come from `http://<server>/examshield/state/allow-ips.txt`, pushed at start and pulled by the agent every 30 s (handles changing IPs). If the server is unreachable, keep blocking (fail-closed).
- **Firewall technology:** prefer **iptables + ipset** (taught in class) if they work reliably on Ubuntu 24.04 (iptables-nft); otherwise use **nftables sets + dnsmasq `nftset=`**. Decide using documentation, record the reason in `docs/DECISIONS.md`, and keep all firewall code in **one file per side** so it can be swapped. Phase 2 verifies it.
- **F10 Allowed websites.** `examctl start --allow <domain|ip>[,...]`, `--allow-preset <name>`; live `examctl allow <x>` / `examctl disallow <x>`; `examctl allowed` lists them; `examctl test-site <url>` checks from one lab PC whether the page and its main resources load in exam mode, and suggests missing domains. Validate input (reject garbage, accept IPv4 and domains).

### Device and application lock (on lab PCs)
- **F11 USB storage block.** `/etc/modprobe.d/examshield.conf` with `install usb_storage /bin/false` and `install uas /bin/false`, then unload both. Never touch HID (keyboard/mouse). A udev rule logs insertion of any USB mass-storage device (interface class 08) as a violation. Unlock removes the rule file and reloads modules on demand.
- **F12 App blocker.** systemd service `examshield-appblock` loops every 2 s, `pkill`s names/patterns from `APP_BLACKLIST` (telegram, discord, whatsapp, signal, etc.), logs each kill (time, user, process) as a violation. Runs only in exam mode.
- **F13 Student account policy.** The installer ensures the configured student user (default `student`) exists and is **not** in `sudo`/`admin` groups. The readiness check fails if any non-admin login user has sudo.
- **F14 Self-repair.** State file `/etc/examshield/state` (`exam`/`normal`). Timer `examshield-repair.timer` (every 30 s, plus at boot) re-applies the full lock if state=exam and anything is missing (firewall rules, USB rule, blocker service).

### Teacher control
- **F15 `examctl check`.** Per PC: SSH reachable, agent installed + version, student has no sudo, current state, time difference with server (warn if more than 60 s). Aligned table sorted by name: `READY` / `NOT READY (reason)` / `UNREACHABLE`, then summary `READY 23 / NOT READY 1 / UNREACHABLE 1`.
- **F16 `examctl start [--lab NAME] [--allow ...] [--allow-preset ...] [--only pc-03,pc-07]`.** Exactly this output, coloured:
  ```
  [1/5] SSH to N lab PCs ........ OK
  [2/5] USB + app lock .......... OK
  [3/5] DNS + gateway policy .... OK
  [4/5] Readiness: PC-01 OK  PC-02 OK  PC-03 FAIL
  [5/5] Logging ................. ON
  EXAM MODE: ACTIVE   (lab 504, 25 PCs, 18.4 s)
  ```
  Creates an exam session ID and records start time.
- **F17 `examctl stop [--only ...] [--force]`.** Unlock all PCs, server back to normal, record end time, print `EXAM MODE: OFF`. `--force` continues even if some PCs are unreachable (they unlock themselves when they next reach the server, or locally via `sudo examshield-agent unlock`).
- **F18 `examctl status`.** Mode, session ID, start time, allowed sites, per-PC agent state.
- **F19 Parallel engine.** All per-PC operations run in parallel with `MAX_PARALLEL` and `SSH_TIMEOUT`. One dead PC never blocks or fails the whole command. Print total time taken.
- **F20 Logging.** Server log `/var/log/examshield/server.log`; agent log `/var/log/examshield/agent.log`; violations in a simple CSV-like log; session records in `/var/lib/examshield/sessions/<id>/` (start, stop, lab, allowed list, PC list).
- **F21 `examctl report [session-id]`.** For the last (or given) session, collect over SSH and from server logs:
  - attendance (`last`/`wtmp` for the student user: PC, user, login, logout);
  - blocked DNS lookups per PC (dnsmasq log, IP → PC name);
  - firewall drops per PC (server and PC kernel logs);
  - USB attempts and killed apps (agent logs).
  Output `reports/<date>_<lab>_<id>/` with CSV files and one clean static `report.html` (plain HTML + CSS, no JavaScript framework), also published at `http://<server>/examshield/report/latest/`.
- **F22 Demo exam portal.** A simple local "exam" page on the server (title, timer text, fake MCQ form) for testing and demos.
- **F23 Teacher menu.** Command `examshield` opens a **whiptail** text menu: Check PCs · Set allowed websites · Start exam · Stop exam · Status · Report · Manage PCs (discover/add/remove) · Exit. It only calls `examctl` underneath. Falls back to a plain Bash `select` menu if whiptail is missing.
- **F24 Uninstall and emergency.** `sudo ./examshield-install --uninstall` restores the machine completely (firewall, DNS, modprobe, services, sudoers, users created by us are kept but disabled or optionally removed). On a lab PC, a local admin can run `sudo examshield-agent unlock` in an emergency.

### Quality, testing and packaging
- **F25 Dry-run / mock mode.** Every system-changing command goes through one wrapper (e.g. `run_cmd`). With `EXAMSHIELD_DRYRUN=1` it prints instead of executing. With `EXAMSHIELD_MOCK_BIN=<dir>` the tests put fake `iptables`, `ipset`/`nft`, `ssh`, `scp`, `systemctl`, `modprobe`, `dnsmasq`, `last`, `journalctl`, `resolvectl`, `curl` first in PATH. The fakes record their calls and return canned outputs. This is what makes Windows testing possible.
- **F26 Tests.**
  - `tests/unit/`: a tiny self-written Bash test runner (no extra framework) with tests for: config loading, input validation, preset expansion, dnsmasq config generation, firewall rule generation (compare against expected files), pcs.list parsing, parallel engine (mock ssh where some hosts time out → `UNREACHABLE`, others OK), `check`/`start`/`stop` output format, readiness logic, report generation from fixture logs (CSV + HTML), installer flag parsing, uninstall plan.
  - `tests/integration/run_matrix.sh` (Phase 2, real Linux): runs from the server against one lab PC and prints PASS/FAIL for the **12 cheating attempts**: (1) portal works; (2) `google.com` DNS → NXDOMAIN; (3) `chat.openai.com` → NXDOMAIN; (4) DNS via 8.8.8.8 → timeout; (5) HTTP to a direct public IP → blocked; (6) HTTPS to a direct public IP → blocked; (7) DoH `https://1.1.1.1/dns-query` → blocked; (8) `modprobe usb_storage` → fails; (9) fake blacklisted process → killed within 3 s; (10) `student` runs `sudo -n true` → denied; (11) delete a firewall rule by hand → self-repair restores it within 35 s; (12) after `examctl stop` → internet works again. Saves CSV. Also run in normal mode to prove the blocking comes from ExamShield.
  - `tests/integration/scale_test.sh`: add 22 fake PCs (unused IPs) to the list; `check` and `start` must finish in under ~30 s with the real PCs locked and the fakes `UNREACHABLE`; then clean up.
  - `tools/check.sh`: one command for the whole Phase-1 gate: CRLF check → `bash -n` → `shellcheck` (if available) → unit tests → release build.
- **F27 Release package.** `tools/make-release.sh` builds `dist/examshield-<version>.tar.gz` and `.zip` plus `SHA256SUMS`. All files LF line endings (`.gitattributes`: `* text=auto eol=lf`). The installer runs `chmod +x` on its own files, because Windows loses executable bits. `VERSION` file.
- **F28 Documentation** (simple English, short sentences):
  - `README.md`: what it is, quick start, the commands.
  - `docs/INSTALL.md`: VirtualBox setup on Windows (VM list, RAM, **network adapter settings**: server Adapter 1 NAT + Adapter 2 Internal Network `examnet`; lab PCs Internal Network `examnet` only; cloning with new MAC addresses; USB passthrough note), then the install steps for server and lab PCs, for both modes.
  - `docs/HOW_IT_WORKS.md`: for each module, what it does, the key commands, and **which OS/Networks course topic it uses** (processes, signals, kernel modules, permissions, users, systemd, DNS, DHCP, NAT, firewall).
  - `docs/VIVA_CHEATSHEET.md`: 25 likely teacher questions with 1–2 sentence answers (why Linux, why both DNS and firewall, fail-closed, why no database, phones are a limitation, which part is our own work…).
  - `docs/DEMO_SCRIPT.md`: a 5-minute live demo.
  - `docs/SCREENSHOTS.md`: screenshots needed for the lab report.
  - `docs/TROUBLESHOOTING.md`, `docs/DECISIONS.md`, `docs/FEATURE_CHECKLIST.md`, `docs/PHASE2_LINUX_TEST.md`.
- **F29 Explainability rules.** Bash only (standard Ubuntu tools; Python not allowed unless truly unavoidable, standard library only, and justified in DECISIONS.md). No database (text/CSV files; mention in docs that CSV imports into MySQL if needed). Short functions, **no clever one-liners**, a header comment in every file, and a simple-English comment above every important command. Every script has `--help`. `set -euo pipefail`.
- **F30 Security basics.** No secrets in the repo. Random pairing code per install. Root-owned scripts 755, config 600, logs 640. Key-only SSH for `examadmin`. Restricted sudoers (F03). Validate every user input before it reaches a command.

---

## 4. Repository layout

```
examshield/
├── CLAUDE.md                     # this file
├── README.md
├── VERSION
├── .gitattributes                # force LF
├── examshield-install            # single installer (role + mode menu, flags, --uninstall)
├── common/
│   └── lib.sh                    # colours, logging, config loading, run_cmd (dry-run/mock), parallel engine, validation
├── config/
│   ├── examshield.conf.example
│   └── presets/                  # google-forms.list, demo-portal.list, ...
├── server/
│   ├── examctl                   # teacher CLI
│   ├── examshield                # whiptail teacher menu
│   ├── install-server.sh
│   ├── network-central.sh        # netplan, forwarding, NAT
│   ├── dnsmasq/                  # normal + exam templates
│   ├── firewall-gateway.sh       # normal | exam | status
│   ├── nginx/                    # site config
│   ├── portal/index.html         # demo exam page
│   └── pairing.sh
├── client/
│   ├── examshield-agent          # lock | unlock | status | refresh
│   ├── install-client.sh
│   ├── firewall-pc.sh
│   ├── systemd/                  # appblock service, repair timer + service, allowlist refresh
│   └── udev/                     # USB storage logging rule
├── report/
│   ├── make_report.sh
│   └── template.html
├── tests/
│   ├── run_unit.sh
│   ├── unit/
│   ├── mocks/                    # fake system commands
│   ├── fixtures/                 # sample logs, leases, expected configs
│   └── integration/              # run_matrix.sh, scale_test.sh
├── tools/
│   ├── check.sh
│   └── make-release.sh
└── docs/ ...
```

---

## 5. Working method (mandatory)

### 5.1 Build order (modules)
| Module | Features |
|---|---|
| M0 Skeleton, `lib.sh`, config, `.gitattributes`, test runner, mocks | F05, F25, F29, F30 |
| M1 Installer (roles, modes, flags, uninstall) | F01, F02, F24 |
| M2 Pairing + discovery + PC list | F03, F04 |
| M3 Central gateway base + portal | F06, F22 |
| M4 DNS whitelist + gateway firewall + allowed sites | F07, F08, F10 |
| M5 Lab PC agent: local firewall, USB, app blocker, student policy, self-repair | F09, F11, F12, F13, F14 |
| M6 Parallel engine + `examctl` (check/start/stop/status/allow/…) | F15–F19 |
| M7 Logging + report | F20, F21 |
| M8 Teacher menu | F23 |
| M9 Integration + scale test scripts | F26 |
| M10 Release package + all documentation | F27, F28 |

### 5.2 For EVERY feature: build → reverse-check → test → record
1. **Build** the feature.
2. **Reverse-check:** re-read the requirement text in Section 3 word by word. Trace the code path that satisfies each sentence. Write down any sentence not yet satisfied and fix it.
3. **Test:** write or extend unit tests (mocked) and run them. Run `bash -n` and shellcheck on changed files.
4. **Record** in `docs/FEATURE_CHECKLIST.md`: `ID | files | tests | Phase 1: ✅ built + unit-tested / ⚠️ needs Linux | Phase 2: ⏳`.
5. Commit with a clear message (if git is available): `feat(F11): USB storage block`.

### 5.3 Windows environment (PHASE 1)
- You are on **Windows**. Use **Git Bash** (or WSL if present: check `wsl -l -v`) to run Bash, `bash -n` and the unit tests.
- Try to get `shellcheck` (`winget install koalaman.shellcheck`, or scoop, or WSL `apt`). If impossible, say so and continue.
- **Never try to change the Windows system**, its firewall or network. Never run the real installer on Windows. All real system changes happen only in Linux VMs during PHASE 2.
- Make sure every file is saved with **LF** line endings. `tools/check.sh` must fail if any CR character is found.

### 5.4 PHASE 1 finish line
Run `tools/check.sh` until it passes completely. Then do a **final audit**: go through F01–F30 one by one and confirm each has code + tests + checklist entry. Then print:

1. A table of F01–F30 with status.
2. What was verified on Windows, and what can only be verified on Linux (and how PHASE 2 will verify it).
3. Where the release package is.
4. The exact next steps for the user: create the VMs (minimum 2: 1 server + 1 lab PC; recommended 1 + 3), install Ubuntu 24.04, install Claude Code in the server VM, copy the project, say "Read CLAUDE.md and run PHASE 2".
5. The sentence: **"The full system is built. All Windows-side tests pass. I expect it to work on Linux. Ready for PHASE 2."**

Work autonomously through all modules. Ask the user only if something truly blocks you. Otherwise choose sensible defaults and write them in `docs/DECISIONS.md`.

---

## 6. PHASE 2 (run only when the user says "run PHASE 2" inside Linux)

You are now inside the **Ubuntu 24.04 teacher-server VM** with real root access and SSH reach to the lab PC VM(s).

1. Read `docs/HANDOFF.md`, `docs/FEATURE_CHECKLIST.md` and `docs/PHASE2_LINUX_TEST.md`. **If any Tier 2 or Tier 3 items from PHASE 1 are unfinished, finish them first**, then continue below.
2. Check the environment: interfaces, internet via NAT, lab NIC on `examnet`. Ask the user to confirm the VM layout if unclear.
3. Install the **server** with the real installer (central mode). Guide the user to run the lab PC install on each lab VM (print the exact one-line command with the pairing code), or do it over SSH if access exists.
4. Run, in order, fixing bugs as you go (fix in the source, re-run unit tests, rebuild the release):
   - `examctl discover` → `examctl check` → `examctl start --lab 504 --allow-preset demo-portal`
   - `tests/integration/run_matrix.sh` (all 12 must PASS in exam mode, and the blocking tests must FAIL in normal mode)
   - reboot a lab PC → still locked; `examctl stop` → everything restored
   - `tests/integration/scale_test.sh`
   - `examctl report` → open the HTML report
   - the teacher menu `examshield`
   - LAN mode quick test (if time): reinstall server in LAN mode, confirm the lab PC firewall alone blocks correctly and DHCP is off.
5. **USB manual test:** ask the user to attach a real pen drive to the lab PC VM through VirtualBox's USB menu, then confirm it does not mount and that the violation is logged.
6. Update `FEATURE_CHECKLIST.md` (Phase 2 column), `TROUBLESHOOTING.md` and `DECISIONS.md`. Rebuild the final release.
7. Finish with a table of F01–F30 (Phase 2 result) and say clearly which features are verified on real Linux.

---

## 7. Definition of done
- One installer, two roles, two network modes; 1–25 lab PCs.
- In exam mode only the allowed site(s) work; USB storage, chat apps, other DNS, direct IPs, VPN and DoH are blocked; it survives reboot; it is fail-closed.
- `check`, `start`, `stop`, `status`, `allow`, `report`, the teacher menu and uninstall all work.
- All unit tests pass (Phase 1); all 12 integration tests pass (Phase 2).
- Students can explain every module using `HOW_IT_WORKS.md` and `VIVA_CHEATSHEET.md`.
