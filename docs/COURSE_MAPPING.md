# ExamShield and the CSE 324 course outline

This page shows **where each course topic is used** in ExamShield, and how the project answers the
three **Engineering Problems (EP1, EP2, EP3)** of the course outline.

## 1. Course topics → project files

| Course topic | Where in ExamShield | What to show |
|---|---|---|
| Linux commands, files, directories | everywhere (`cp`, `mkdir`, `awk`, `sed`, `grep`, `sort`) | `report/make_report.sh` |
| Permissions (`chmod`, `chown`, 600/640/755) | `examshield-install` (`fix_permissions`), config 600, logs 640 | `ls -l /etc/examshield` |
| Users and groups, `sudo` | `client/install-client.sh` (student without sudo, `examadmin`, restricted sudoers) | `examctl check` → "student has sudo" |
| Installing software (`apt`) | `examshield-install` (`apt_install`) | the installer summary |
| Processes, signals | app blocker (`ps` + `kill -9`), parallel engine (`&`, `wait -n`) | `client/examshield-agent appblock-loop` |
| Kernel modules | USB block (`modprobe.d`, `modprobe -r usb_storage`) | test 8 of `run_matrix.sh` |
| systemd services and timers, udev | `client/systemd/`, `client/udev/` | `systemctl list-timers` |
| Log files | `/var/log/examshield/*`, `journalctl -k`, `last` (wtmp) | `examctl report` |
| Shell scripting: variables, decisions (`if`, `case`), loops, functions | all scripts (Bash only) | any `cmd_*` function in `server/examctl` |
| **CPU scheduling: FCFS, SJF, Round Robin** | `common/lib.sh` (`sched_order`, `parallel_run`), `server/scheduler.sh` | `examctl sched-report` |
| Networking: DNS, DHCP, NAT, firewall | `server/dnsmasq/render.sh`, `server/firewall-gateway.sh`, `client/firewall-pc.sh` | the 12 cheating tests |
| **Spooling (buffer between fast producers and a slow consumer)** | `server/submit.cgi` (puts answers in `/var/spool/examshield/incoming`), `server/spoold.sh` (`spool_batch`) | `examctl submissions` |
| Pipes, long-running processes, signals | live alerts `server/watch.sh` (`tail -F` log \| `while read`, Ctrl+C = SIGINT) | `examctl watch` |

## 2. The Engineering Problems

### EP1 – data from different sources, in different formats, needs preprocessing
The report (`report/make_report.sh`) reads **four different log formats** and turns them into one clean format:

| Source | Raw format | Problem |
|---|---|---|
| dnsmasq log | `Dec  6 10:15:02 dnsmasq[812]: query[A] google.com from 10.10.10.101` | no year, IP instead of PC name |
| kernel log (`journalctl -k`) | ISO time + `EXAMSHIELD-DROP ... SRC=... DST=...` | key=value fields inside free text |
| `last -R --time-format iso` | fixed-width columns, "still logged in" | logout time may be missing |
| agent `violations.csv` | `time,pc,user,type,detail` | commas and HTML characters in the detail |

**Preprocessing / normalization:** times → epoch seconds (`to_epoch`), only lines inside the exam window
(`in_window`), IP → PC name (`ip_to_pc`), safe CSV (`csv_clean`), safe HTML (`html_escape`).
Output: one CSV per topic + `report.html`. Test: `tests/unit/test_report.sh` with fixture logs.

### EP2 – conflicting technical requirements need different OS algorithms
When the teacher runs `examctl start`, the server must run one SSH job per lab PC. The requirements conflict:

- **Every PC should be locked as early as possible** → low *average waiting time*.
- **The whole command should finish fast** → low *total time* (makespan).
- **A dead PC must not block the others** → timeouts, and slow PCs should not hold a slot others need.
- **The server must not be overloaded** → at most `MAX_PARALLEL` jobs at the same time.

No single order is best for all of these. ExamShield measures and compares three algorithms:

```
$ examctl sched-report
1) Textbook view: one CPU, all 5 jobs arrive at time 0
   Algorithm                Avg waiting   Avg turnaround
   FCFS                           3.65s            5.17s
   SJF (non-preemptive)           0.83s            2.35s
   Round Robin (q=100ms)          1.69s            3.21s

2) Real ExamShield engine: 2 slots (MAX_PARALLEL), no preemption (an SSH call cannot be paused)
   Order                    Avg waiting   Avg turnaround   Total time
   FCFS (by name)                 0.83s            2.35s        5.24s
   SJF (shortest first)           0.21s            1.73s        5.55s
```
(example with burst times 1800, 240, 5000, 310, 260 ms)

**Analysis:** SJF gives the lowest average waiting time (proved optimal for it), but in this example its total
time is a little higher, because the longest job starts last. That is the conflict: we chose **SJF as default**,
because for an exam "most PCs locked quickly" matters more than a 0.3 s shorter total. The teacher can switch to
`SCHED_POLICY="fcfs"` in the config. Round Robin needs preemption, which an SSH call does not allow, so it is
only used in the analysis.

### EP3 – no obvious solution; needs abstract thinking and an original mapping
There is no "scheduler" in the problem statement. Our own idea was to **model the lab as an OS scheduling problem**:

| OS concept | ExamShield |
|---|---|
| process / job | one SSH call to one lab PC |
| CPU | one of the `MAX_PARALLEL` slots of the parallel engine |
| burst time | how long that PC took last time (measured in ms, saved in `/var/lib/examshield/burst-times.txt`) |
| ready queue | the PC list, sorted by `sched_order` |
| dispatcher | `parallel_run` (`&` starts a job, `wait -n` waits for a free slot) |
| new PC | no measurement yet = burst 0, so it simply goes first (like FCFS); a dead PC times out after `SSH_TIMEOUT` and goes last next time |

SJF needs the burst time *before* the job runs, which a real OS does not know. We solve this like an OS
estimates it: **from the previous run** (every `check`, `start` and `status` updates the file).
A dead PC gets a big burst time (its timeout), so next time it goes **last** and cannot delay working PCs.
Test: `tests/unit/test_scheduler.sh` (textbook example 24/3/3: FCFS 17, SJF 3, RR q=4 → 5.67).

### EP2 (second conflict) – many answers at the same moment
In a time-sensitive exam 50 students may press "Submit" in the same second. Requirements conflict:
**every student must get the exact time they pressed Submit** (fairness), but **a small server cannot save
50 answers at once** (limited speed). Solution = **spooling**: `submit.cgi` only notes the arrival time
(nanoseconds) and drops the answer as a file into the spool folder (fast); `spoold.sh` saves at most
`SPOOL_RATE` answers per second, oldest first (FCFS), into `submissions.csv`. The official time is the
**arrival** time, so waiting in the buffer never changes it (`waited_ms` shows the delay).
Test: `tests/unit/test_live.sh`.

## 3. What we did NOT use, and why (honest answer)

- **Deadlock (Banker's algorithm):** ExamShield jobs never hold one resource while waiting for another, so a
  deadlock cannot happen. Adding the Banker's algorithm would be fake. Our protection against "waiting forever"
  is the `SSH_TIMEOUT` (like a timeout-based deadlock recovery) and fail-closed design.
- **Page replacement (FIFO / LRU / Optimal):** ExamShield does not manage memory or a cache. A fake cache only to
  show LRU would not solve a real problem of the project.
