# Design decisions

Short reasons for every choice we made. Phase 2 may change some of them; if so, update this file.

| # | Decision | Why |
|---|---|---|
| D1 | **nftables** (not iptables + ipset) | Ubuntu 24.04 already uses nftables inside the kernel (`iptables` is only a wrapper, "iptables-nft"). nftables has **sets** built in, loads a whole ruleset **atomically** with `nft -f`, and dnsmasq ≥ 2.87 can fill an nftables set directly (`nftset=`). Ubuntu 24.04 ships dnsmasq 2.90. Unlocking is just `nft delete table …`. The ideas are the same as iptables (chains, hooks, accept/drop/log), so it is still the class topic. All firewall code is in **one file per side** (`client/firewall-pc.sh`, `server/firewall-gateway.sh`) so it can be swapped. |
| D2 | dnsmasq listens only on the lab card (central) / server LAN IP (lan) with `bind-interfaces` | Avoids the port-53 conflict with `systemd-resolved` (127.0.0.53) **without** turning resolved off. The server's own DNS keeps working. |
| D3 | Exam DNS whitelist = `server=/<allowed>/#` + `address=/#/` | `#` means "use the normal upstream servers". `address=/#/` without an IP answers NXDOMAIN for every other name. dnsmasq picks the longest matching domain, so allowed domains win. **Phase 2 must verify** (test 2 and 3 of the matrix). |
| D4 | The lab PC gets allowed IPs from `http://<server>/examshield/state/allow-ips.txt` | dnsmasq adds IPs to the **server's** set when a PC looks up an allowed name. A server timer (`examshield-allowsync`, every 10 s) writes that set to the file; the PC pulls it every 30 s (repair timer) and `examctl allow` pushes it at once. Limitation: a brand-new sub-domain may need up to ~40 s before the PC firewall allows it. `examctl test-site` warms it up. |
| D5 | One repair timer on the PC does **self-repair + allowlist refresh** | Fewer units to explain. `examshield-repair.timer` runs `examshield-agent repair` 5 s after boot and every 30 s. |
| D6 | `stop --force` → PCs unlock themselves | The server publishes `mode=normal`. When an offline PC comes back, its repair timer sees `normal` and unlocks. If the server is unreachable the PC stays locked (**fail-closed**). |
| D7 | Server keeps the SSH private key at `/etc/examshield/ssh/id_ed25519` (root) | `examctl` runs as root; no extra server user is needed. On lab PCs the key may log in only as `examadmin`, only **from the server IP** (`from="…"` in `authorized_keys`), and `examadmin` may only `sudo /usr/local/sbin/examshield-agent`. |
| D8 | Pairing over plain HTTP | Prototype on a trusted lab network. Only a **public** key travels; the code just stops wrong servers/typos. Documented as a limitation. |
| D9 | Agent `status` prints `KEY=VALUE` lines | Very easy to read in Bash (`kv KEY file`) and easy to explain. |
| D10 | Session log windows: dnsmasq log **line numbers** at start/stop | The dnsmasq log has no year in its time stamps. Recording the line count at start and stop is simpler and exact. |
| D11 | `run_cmd` / `write_file` / `ES_ROOT` / mocks | All system changes go through two functions. `EXAMSHIELD_DRYRUN=1` prints instead of acting. Tests set `ES_ROOT` to a temp folder and put fake commands (`tests/mocks`) first in `PATH`. This is how 63 unit tests run on Windows. |
| D12 | No Python, no database | Bash + standard Ubuntu tools only. Data = text/CSV files (CSV can be imported into MySQL/Excel if needed). |
| D13 | Report HTML = template + Bash string replace, no JavaScript | Simple, static, opens anywhere. Bash 5.2 note: replacement strings are quoted so `&` stays literal. |
| D14 | Student default password `student` (only when the installer creates the user) | The lab needs a login. The installer prints a warning to change it. |
| D15 | LAN-mode discovery scans only a /24 | Covers every normal lab subnet; marked `shortcut:` in code. |
| D16 | Existing connections at lock time | `ct state established` keeps already-open connections (e.g. a download started before the exam). Most browsers reconnect quickly and are then blocked. Phase 2 can add `conntrack -F` if needed. |
| D17 | IPv6 | The PC firewall drops all IPv6 except loopback in exam mode (no IPv6 rule = dropped), so IPv6 cannot be used to bypass. |
| D18 | Phones / mobile data | Out of scope: ExamShield controls the lab PCs and the lab network only (viva answer). |
| D19 | shellcheck SC2034 disabled in `tools/check.sh` | Config variables are set in `lib.sh` and used in other files; shellcheck cannot see this. |
| D20 | `--help` on every runnable script; files that are only *sourced* (`lib.sh`, `render.sh`, `pairing.sh`, `install-*.sh`) explain themselves in their header instead | They are libraries, not commands. |
| D21 | One-file installer = self-extracting `.run` (Bash header + base64 `.tar.gz` + SHA-256 check) | One file to copy, no extra tools (only bash, base64, tar, sha256sum - all in Ubuntu). Base64 is text, so the file survives USB/e-mail copies. A `.deb` package would need `dpkg-deb`, which we cannot run on Windows. |
| D22 | Per-PC jobs are scheduled **SJF** (default) or **FCFS** (`SCHED_POLICY`); `examctl sched-report` compares FCFS / SJF / Round Robin | Course topic CPU scheduling (EP2/EP3, see `docs/COURSE_MAPPING.md`). Burst time = the PC's measured time from the last run. SJF gives the lowest average waiting time, so most PCs are locked early; a dead PC gets its timeout as burst and goes last. Round Robin is analysis only: an SSH call cannot be preempted. Deadlock and page-replacement algorithms are not used because the project has no such problem (no fake features). |
