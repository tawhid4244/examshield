# START HERE – ExamShield PHASE 2 (prompt for Claude Code on the Linux PC)

> **For the student:** put this file and `examshield-project.bundle` in one folder (for example `~/examshield-phase2`),
> open a Terminal in that folder, run `claude`, and type:
> **"Read START_HERE.md and do everything in it."**

---

## To Claude Code: who you are and what happened before

You are continuing a project that another Claude Code session built on a **Windows PC** (PHASE 1).
That session cannot be transferred, so everything you need is in the files.

- **ExamShield** = a Bash software package that locks a computer lab into exam mode (only exam sites work,
  USB storage and chat apps blocked, students without sudo, survives reboot, logs + report).
- PHASE 1 is **done**: all 31 features (F01–F31) are built, 65 unit tests pass with fake system commands,
  shellcheck is clean, and a one-file installer `dist/examshield-<version>.run` can be built.
- **Nothing has run on real Linux yet.** Your job is **PHASE 2**: install it for real, run the real tests,
  fix every bug, and prove every feature works.

The user is a university student (CSE 324 Operating Systems Lab). English is not their first language.
**Talk in short, simple sentences. Give one step at a time. Wait for the user when you need them.**

## Step 0 – unpack the project

The folder you started in contains `examshield-project.bundle` (a git bundle with the full project and history).
```bash
git --version || sudo apt install -y git
git clone examshield-project.bundle examshield
cd examshield
```
Work inside `examshield/` from now on. Then read, in this order:
1. `CLAUDE.md` – the master plan (sections 3, 6 and 7 matter most now).
2. `docs/HANDOFF.md` – status, and **the last section: the user's real setup (overrides CLAUDE.md §6)**.
3. `docs/PHASE2_LINUX_TEST.md`, `docs/FEATURE_CHECKLIST.md`, `docs/DECISIONS.md`.

## The user's real setup (important)

- **No VirtualBox.** This is a **physical PC with Linux Mint** (Mint 22.x is based on Ubuntu 24.04).
  Check with `cat /etc/os-release`, `ip -br addr`, `ip route`, `resolvectl status`. Record any Mint difference
  in `docs/DECISIONS.md` and `docs/TROUBLESHOOTING.md`.
- **This PC (where you run) = the TEACHER SERVER.** Never install the **client** role here:
  exam mode would cut your own internet connection.
- **Use LAN mode** (`--mode lan`). This PC has one network card; central mode would start a DHCP server on the
  user's home/office network. Do **not** test central mode unless the user confirms a second network card
  and an isolated lab switch.
- **The lab PC is a second computer** on the same router/Wi-Fi. If the user has none, help them create one
  VirtualBox VM on this PC (Ubuntu or Mint, network = **Bridged Adapter**) to act as the lab PC.

## Before you change anything

1. Run `bash tools/check.sh` (unit tests must also pass on Linux). Fix anything that fails.
2. Ask the user, in one short message:
   - Do you have a second computer for the lab PC? Which Linux? Is it on the same Wi-Fi/router?
   - Do you have a pen drive for the USB test?
3. Tell the user plainly what the server install will change on this PC (installs dnsmasq, nginx, nftables;
   dnsmasq gives DNS on this PC's LAN address – **no DHCP**; nginx default site is replaced; an nftables table is
   added; files in `/etc/examshield`), and that `sudo ./examshield-install --uninstall` restores it.
   Get a clear "yes" before installing.

## PHASE 2 work (follow CLAUDE.md §6, adapted to LAN mode)

1. **Server install:** `sudo ./examshield-install --role server --mode lan --lab 504`.
   Check: `systemctl status dnsmasq nginx`, `sudo nft list ruleset`, `curl http://<server-ip>/portal/`,
   this PC still resolves names (`resolvectl query example.com`), wrong pairing code → HTTP 404.
2. **Lab PC install:** the server publishes the package and a one-line installer. Tell the user to run
   **on the lab PC** (write it clearly as "ON THE LAB PC"; `sudo examctl pair-code` prints it):
   ```bash
   wget -nv -O- http://<server-ip>/examshield/join.sh | sudo bash -s <pairing-code>
   ```
   (Fallback: the `.run` file by pen drive, `sudo bash examshield-<version>.run --role client --server <server-ip> --code <code>`.)
   First let them try a **wrong code** once (e.g. `... | sudo bash -s 0000-00`) to prove the "Wrong pairing code" error.
3. `sudo examctl discover` → `sudo examctl check` → `sudo examctl start --lab 504 --allow-preset demo-portal`.
4. `sudo tests/integration/run_matrix.sh <lab-pc-name>` – all 12 must PASS (it ends with `examctl stop`).
   Then `sudo tests/integration/run_matrix.sh <lab-pc-name> --mode normal` – blocking tests must show the
   internet is open (proves the blocking comes from ExamShield).
5. Reboot test: start exam, ask the user to restart the lab PC, check `sudo examctl status` → still locked.
   `sudo examctl stop` → internet back on the lab PC.
6. `stop --force` test: ask the user to switch the lab PC off or unplug it, `examctl stop` must refuse,
   `stop --force` works; after the lab PC is back it must unlock itself within ~30 s.
7. `sudo tests/integration/scale_test.sh` (fake PCs must be UNREACHABLE, finish < 30 s).
8. `sudo examctl report` → open the HTML report in the browser. Then `sudo examctl sched-report` (real burst
   times after `check`/`start`; course topic CPU scheduling, see `docs/COURSE_MAPPING.md`).
9. Teacher menu: `sudo examshield` – try every item.
10. **USB (needs the user):** exam ON, user plugs the pen drive into the lab PC → it must not mount, and
    `/var/log/examshield/violations.csv` on the lab PC has a `USB_STORAGE` line. After `examctl stop` it works again.
11. Uninstall test at the very end (only with the user's OK): lab PC `--uninstall`, then server `--uninstall`;
    check both machines are back to normal.

## How to work

- **Fix bugs in the source** (not on the installed copy), run `bash tools/check.sh`, rebuild with
  `bash tools/make-release.sh`, reinstall where needed. Add a unit test for every real bug you fix.
- **Commit after every fix** (`git add -A && git commit -m "fix(F07): ..."`).
- Keep `docs/HANDOFF.md` up to date after each big step, so another session could continue.
- Update `docs/FEATURE_CHECKLIST.md` (Phase 2 column), `docs/TROUBLESHOOTING.md`, `docs/DECISIONS.md`.
- Never weaken a test to make it pass. If something cannot work on this setup, say so honestly.
- Things most likely to break (see `docs/PHASE2_LINUX_TEST.md`): the dnsmasq whitelist syntax
  (`address=/#/` + `server=/x/#`), `nftset=`, dnsmasq log file permissions, `resolvectl` on Mint,
  nginx default-site handling.

## When you finish

1. Print a table F01–F31 with the Phase 2 result, and say clearly which features are **verified on real Linux**
   and which are not (central mode will not be tested on this setup – say so).
2. Make a new bundle so the user can take the fixed project back to Windows:
   `git bundle create ~/examshield-phase2-done.bundle --all`
3. Tell the user, in simple words, what works, what to show the teacher (`docs/DEMO_SCRIPT.md`,
   `docs/SCREENSHOTS.md`), and where the report and the bundle are.
