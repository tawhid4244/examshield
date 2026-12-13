# ExamShield

Lock a whole Linux computer lab into **exam mode** with one command.
CSE 324 Operating Systems Lab project, Daffodil International University.

> **Team / বাংলা:** full project guide (what it is, every file, every feature, install, use, test) → [PROJECT_GUIDE.md](PROJECT_GUIDE.md)
>
> **Install:** the ready installer + step-by-step install and test guide → [install/](install/) (`wget https://github.com/tawhid4244/examshield/raw/master/install/examshield-1.0.0.run`)

During the exam, on every lab PC:
- only the allowed exam website(s) open; Google, ChatGPT, other DNS servers, direct IPs, VPN and DNS-over-HTTPS are blocked;
- USB pen drives stop working (keyboard and mouse still work);
- chat apps (Telegram, Discord, WhatsApp, …) are killed;
- the `student` account has no sudo, so nothing can be undone;
- the lock survives a reboot (self-repair) and stays on if the server is down (fail-closed);
- every login and every blocked attempt is logged → CSV + HTML report.

## Quick start
```bash
# Teacher server (2 network cards: internet + lab)
sudo ./examshield-install --role server --mode central --lab 504
# Each lab PC: ONE command, downloads ExamShield from the server (code is printed by the server install)
wget -nv -O- http://10.10.10.1/examshield/join.sh | sudo bash -s 4829-13
# (or, from a copy of the project on the lab PC:)
sudo ./examshield-install --role client --server 10.10.10.1 --code 4829-13
# Teacher
sudo examctl discover
sudo examctl check
sudo examctl start --lab 504 --allow-preset demo-portal
sudo examctl stop
sudo examctl report
```
Full guide: [docs/INSTALL.md](docs/INSTALL.md).


## One-file install (easiest)
`dist/examshield-1.0.0.run` contains the whole program. Copy **only this file** to every Linux machine
(server and lab PCs), then:
```bash
sudo bash examshield-1.0.0.run --role server --mode central --lab 504            # teacher server
sudo bash examshield-1.0.0.run --role client --server 10.10.10.1 --code 4829-13  # each lab PC
wget -nv -O- http://10.10.10.1/examshield/join.sh | sudo bash -s 4829-13      # each lab PC, no file needed
```
It checks its own SHA-256 checksum, unpacks to `/usr/local/src/examshield-1.0.0` (docs and tests stay
there, e.g. `tests/integration/run_matrix.sh`) and runs the normal installer. Without options it shows the
role menu. `bash examshield-1.0.0.run --extract <folder>` only unpacks.

## Commands (`examctl`, on the teacher server)
| Command | What it does |
|---|---|
| `check` | Is every PC reachable, agent installed, student without sudo, clock OK? |
| `start [--lab N] [--allow a.com,1.2.3.4] [--allow-preset NAME] [--only pc-03]` | Exam mode ON |
| `stop [--only …] [--force]` | Exam mode OFF |
| `status` | Mode, session, allowed sites, state of every PC |
| `allow` / `disallow` / `allowed` | Manage allowed websites (live during the exam) |
| `test-site <url>` | Does this exam page fully load in exam mode? Suggests missing domains |
| `discover` / `add` / `remove` / `list` | Manage the lab PC list |
| `report [session]` | CSV + HTML report of the last exam |
| `pair-code` | Show the pairing code |
| `sched-report [--quantum MS]` | Compare FCFS, SJF and Round Robin on the measured per-PC job times (course topic: CPU scheduling) |

`sudo examshield` opens the same actions as a text menu.
On a lab PC in an emergency: `sudo examshield-agent unlock`.

## Example output
```
[1/5] SSH to 25 lab PCs ....... OK
[2/5] USB + app lock .......... OK
[3/5] DNS + gateway policy .... OK
[4/5] Readiness: PC-01 OK  PC-02 OK  PC-03 OK ...
[5/5] Logging ................. ON
EXAM MODE: ACTIVE   (lab 504, 25 PCs, 18.4 s)
```

## Project layout
`examshield-install` installer · `common/lib.sh` shared helpers · `server/` examctl, menu, DNS, firewall, web ·
`client/` lab PC agent, firewall, systemd, udev · `report/` report builder · `tests/` unit + integration · `tools/` check + release · `docs/` everything to read.

## Tests
```bash
bash tools/check.sh      # LF check, bash -n, shellcheck, 65 unit tests, release build
```
Learn how it works: [docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md) · Viva: [docs/VIVA_CHEATSHEET.md](docs/VIVA_CHEATSHEET.md)
