# 5-minute live demo

Setup before class: server VM + 2 lab PC VMs running, ExamShield installed, PCs discovered, exam mode OFF.
Open: server terminal (large font), lab PC 1 screen with Firefox.

| Time | Say | Do |
|---|---|---|
| 0:00 | "Before an exam we check the lab." | `sudo examctl check` → table, `READY 2 / NOT READY 0 / UNREACHABLE 0` |
| 0:40 | "Normal mode: students can open anything." | Lab PC: open google.com – works |
| 1:00 | "One command locks the whole lab." | `sudo examctl start --lab 504 --allow-preset demo-portal` → 5 steps, `EXAM MODE: ACTIVE` |
| 1:30 | "Only the exam site works." | Lab PC: `http://portal.exam.lan` opens; google.com / chat.openai.com fail |
| 2:00 | "Tricks don't work." | Lab PC terminal: `nslookup google.com 8.8.8.8` (timeout), `curl https://1.1.1.1` (fails), `sudo ls` as student (denied) |
| 2:40 | "Chat apps are killed." | `cp /bin/sleep /tmp/telegram-x; /tmp/telegram-x 100 &` → gone in 2 s |
| 3:00 | "USB is blocked." | Attach pen drive via VirtualBox → not mounted |
| 3:20 | "Even a reboot doesn't help." | Reboot lab PC 2 → `sudo examctl status` shows exam / ok |
| 3:50 | "After the exam, one command restores everything." | `sudo examctl stop` → `EXAM MODE: OFF`; google.com works again |
| 4:20 | "And the teacher gets a report." | `sudo examctl report` → open `http://10.10.10.1/examshield/report/latest/report.html` |
| 4:50 | "Everything is also in a menu." | `sudo examshield` |

Backup if the network fails: show `tests/integration/results/*.csv` from the Phase-2 run and the screenshots.
