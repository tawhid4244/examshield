# How ExamShield works

Two roles: one **teacher server** and many **lab PCs**. The server controls the PCs over **SSH**.
Each part below says what it does, the key commands, and the **OS / Networks course topic** it uses.

## 1. Installer – `examshield-install`
- One script, two roles (`--role server|client`), two network modes (`--mode central|lan`).
- Copies the program to `/usr/local/lib/examshield`, creates `/etc/examshield/examshield.conf` (permissions **600**), installs systemd units.
- Safe to run twice: every step overwrites its own file.
- **Topics:** file permissions (`chmod 600/755/440`), package management (`apt`), users (`useradd`).

## 2. Shared library – `common/lib.sh`
- `run_cmd` is the one door for system changes. With `EXAMSHIELD_DRYRUN=1` it only prints. Tests put fake commands first in `PATH`.
- Input validation for every value a user types (IP, domain, PC name, URL, code) – stops command injection.
- **Topics:** shell scripting, environment variables, `PATH`, exit codes.

## 3. Pairing – `server/pairing.sh`, `client/install-client.sh`
- Server: `ssh-keygen -t ed25519` makes a key pair; a random code like `4829-13` comes from `/dev/urandom`.
- Public key is published at `http://server/examshield/pair/<code>/server.pub`; a wrong code gives HTTP 404.
- Lab PC creates user `examadmin`, puts the key in `~/.ssh/authorized_keys` (only accepted **from the server IP**), and a sudoers rule:
  `examadmin ALL=(root) NOPASSWD: /usr/local/sbin/examshield-agent` – it may run **only** the agent as root.
- **Topics:** users and groups, sudo / least privilege, public-key cryptography, SSH.

## 4. Network – central mode (server = lab gateway)
- **netplan** gives the lab card a static IP `10.10.10.1/24`.
- `net.ipv4.ip_forward=1` makes the kernel route packets between the two cards.
- **NAT** (`masquerade`) lets the lab use the server's internet.
- **dnsmasq** gives the lab PCs IP addresses (**DHCP**) and answers their **DNS** questions.
- `systemd-resolved` already uses port 53 on 127.0.0.53; dnsmasq listens only on the lab card (`bind-interfaces`), so both work.
- **LAN mode:** no DHCP, no NAT, only DNS on the server; blocking is done by each PC's own firewall.
- **Topics:** IP addressing, routing, NAT, DHCP, DNS, ports.

## 5. DNS whitelist – `server/dnsmasq/render.sh`
- Exam mode: `server=/allowed.com/#` forwards allowed names; `address=/#/` answers **NXDOMAIN** (name does not exist) for everything else.
- `nftset=/allowed.com/4#inet#examshield#allow4` – every IP dnsmasq returns for an allowed name goes straight into the firewall's allow set.
- `log-queries` writes every question to `/var/log/examshield/dnsmasq.log` (used by the report).
- **Topics:** DNS resolution, NXDOMAIN, caching.

## 6. Firewalls – `server/firewall-gateway.sh`, `client/firewall-pc.sh`
- **nftables** (the kernel's packet filter; `iptables` on Ubuntu 24.04 is a front-end for it). Rules load atomically with `nft -f`.
- Server (central, exam): `forward` chain – lab → allow-set on TCP 80/443 accepted, everything else logged `EXAMSHIELD-DROP` and dropped.
- Lab PC (both modes, exam): `output` chain – allow loopback, replies, the server, DHCP, web to the allow set; everything else logged `EXAMSHIELD-PC-DROP` and dropped. So 8.8.8.8, direct IPs, VPNs, DoH (1.1.1.1:443) and IPv6 are blocked.
- Why **both DNS and firewall?** DNS blocking alone is bypassed by typing an IP or using another DNS server; the firewall alone cannot know which IPs belong to a website. Together: DNS says *which names*, the firewall enforces *which IPs*.
- **Topics:** packet filtering, chains/hooks, stateful vs. stateless rules (`ct state established` only for replies AFTER the allow-list check, so a disallowed site stops at once), logging via the kernel log.

## 7. Lab PC agent – `client/examshield-agent`
- `lock`: writes state `exam`, blocks USB, loads the firewall, points DNS to the server (`resolvectl`), starts the app blocker.
- `unlock`: reverses everything. `status`: `KEY=VALUE` lines for the server.
- **Topics:** processes, root privileges, system configuration files.

## 8. USB block
- `/etc/modprobe.d/examshield.conf`: `install usb_storage /bin/false` – loading the USB storage **kernel module** always fails. `modprobe -r` unloads it now.
- Keyboards/mice use a different driver (HID), so they keep working.
- A **udev** rule runs `examshield-agent usb-event` when a mass-storage device (class 08) is plugged in → violation logged.
- **Topics:** kernel modules, device management (udev), sysfs.

## 9. App blocker – `examshield-appblock.service`
- Every 2 s: `ps -eo pid,user,comm`, and `kill -9` (signal **SIGKILL**) any process whose name contains a blacklisted word (telegram, discord, …). Each kill is logged.
- **Topics:** processes, PIDs, signals, systemd services.

## 10. Self-repair – `examshield-repair.timer`
- systemd **timer**: 5 s after boot and every 30 s → `examshield-agent repair`.
- If state is `exam` and anything is missing (firewall table, USB files, app blocker, DNS) → full lock again. Also pulls the latest allowed IPs; if the server says `normal`, it unlocks (for `stop --force`).
- **Fail-closed:** if the server cannot be reached, the PC stays locked.
- **Topics:** systemd units and timers, boot process, fault tolerance.

## 11. Teacher control – `server/examctl`
- `check`, `start`, `stop`, `status`, `allow`, `report` … each per-PC action runs **in parallel**: up to `MAX_PARALLEL` background jobs (`&` + `wait -n`), each SSH call limited by `SSH_TIMEOUT`. One dead PC never blocks the rest.
- `start` writes a **session** folder (`/var/lib/examshield/sessions/<id>/`) with start time, lab, allowed list, PC list.
- **Topics:** process creation (fork), background jobs, concurrency, timeouts.
- **CPU scheduling:** the jobs wait in a queue for one of the `MAX_PARALLEL` slots (= CPUs). `sched_order` puts them in **SJF** order (shortest measured time first, default) or **FCFS** (`SCHED_POLICY`). Every run saves each PC's time in `burst-times.txt`. `examctl sched-report` (`server/scheduler.sh`) calculates average waiting and turnaround time for FCFS, SJF and Round Robin on those real times. Details and the EP1–EP3 answers: `docs/COURSE_MAPPING.md`.
- **Topics:** CPU scheduling (FCFS, SJF, Round Robin), waiting time, turnaround time, non-preemptive scheduling.

## 12. Logging and report – `report/make_report.sh`
- Logs: `server.log`, `agent.log`, `violations.csv`, `dnsmasq.log`, kernel log (`journalctl -k`).
- Report: attendance from `last` (the **wtmp** login database), blocked DNS from the dnsmasq log, firewall drops from kernel logs, USB/app violations from the agent → CSV files + one static HTML page.
- **Topics:** log files, user accounting (wtmp), text processing (awk, grep, sed).

## 13. Teacher menu – `server/examshield`
- `whiptail` text menu that only calls `examctl`. Without whiptail: a Bash `select` menu.

## 14. Live alerts – `server/watch.sh` (`examctl watch`)
- Follows the dnsmasq log live: `tail -n0 -F dnsmasq.log | while read line`. Each new line goes to `watch_line`, which reuses the report's `parse_dns_blocked`. A lookup of a site that is not allowed → `[ALERT] time pc (ip) tried: site`, a bell, and a line in `alerts.log`. Same PC + site: once per 30 s.
- **Topics:** pipes, a long-running process, signals (Ctrl+C = SIGINT).

## 15. Answer spooling – `server/submit.cgi` + `server/spoold.sh`
- Producer (fast): the portal form posts to `/examshield/submit` → nginx → fcgiwrap → `submit.cgi`. It takes the arrival time first (`date +%s.%N`), writes the answer to `incoming/<arrival>-<pid>.sub` (temp file + `mv` = atomic) and answers "received, official time ...".
- Consumer (steady): service `examshield-spoold` runs `spool_batch` every second: oldest `SPOOL_RATE` files (sorted by name = FCFS) → one line in `/var/lib/examshield/submissions.csv` (arrival time, PC, answers, saved time, waited ms) → file moved to `done/`.
- **Topics:** spooling, producer/consumer buffer, FCFS queue, daemons (systemd service), atomic rename.
