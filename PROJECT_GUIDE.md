# ExamShield – সম্পূর্ণ প্রজেক্ট গাইড

> **CSE 324 – Operating Systems Lab, Daffodil International University**
> একটা কমান্ড দিয়ে পুরো কম্পিউটার ল্যাবকে "পরীক্ষা মোডে" লক করার Linux সফটওয়্যার।
> ভাষা: Bash (শুধু স্ট্যান্ডার্ড Ubuntu টুল) · ডাটাবেস নেই (টেক্সট/CSV ফাইল) · Version 1.0.0

এই ফাইলটা টিমের সবার জন্য। পড়লে বুঝবে: প্রজেক্টটা কী, কোন ফাইল কী করে, কোন ফিচার দিয়ে কী হয়,
কিভাবে ইনস্টল করতে হয়, কিভাবে ব্যবহার আর টেস্ট করতে হয়।

---

## সূচিপত্র
1. [প্রজেক্টটা আসলে কী](#1-প্রজেক্টটা-আসলে-কী)
2. [কিভাবে কাজ করে (বড় ছবি)](#2-কিভাবে-কাজ-করে-বড়-ছবি)
3. [আমরা কী কী টেকনোলজি ব্যবহার করছি](#3-আমরা-কী-কী-টেকনোলজি-ব্যবহার-করছি)
4. [ফোল্ডার আর ফাইল – কোন ফাইল কী করে](#4-ফোল্ডার-আর-ফাইল--কোন-ফাইল-কী-করে)
5. [সব ফিচার (F01–F31) – কী করে, কিভাবে ব্যবহার](#5-সব-ফিচার-f01f31--কী-করে-কিভাবে-ব্যবহার)
6. [`examctl start` দিলে ভেতরে কী হয় (ধাপে ধাপে)](#6-examctl-start-দিলে-ভেতরে-কী-হয়-ধাপে-ধাপে)
7. [কোর্সের টপিক আর Engineering Problems (EP1–EP3)](#7-কোর্সের-টপিক-আর-engineering-problems-ep1ep3)
8. [ইনস্টল করার নিয়ম](#8-ইনস্টল-করার-নিয়ম)
9. [ব্যবহার করার নিয়ম (সব কমান্ড)](#9-ব্যবহার-করার-নিয়ম-সব-কমান্ড)
10. [টেস্টিং – টিমমেটরা কিভাবে টেস্ট করবে](#10-টেস্টিং--টিমমেটরা-কিভাবে-টেস্ট-করবে)
11. [সমস্যা হলে](#11-সমস্যা-হলে)
12. [সীমাবদ্ধতা (সৎ উত্তর)](#12-সীমাবদ্ধতা-সৎ-উত্তর)
13. [প্রজেক্টের বর্তমান অবস্থা](#13-প্রজেক্টের-বর্তমান-অবস্থা)
14. [আরো পড়ার জন্য](#14-আরো-পড়ার-জন্য)

---

## 1. প্রজেক্টটা আসলে কী

**সমস্যা:** ল্যাবে পরীক্ষার সময় ছাত্ররা Google / ChatGPT খুলতে পারে, Telegram / Discord এ চ্যাট করতে পারে,
বা পেনড্রাইভ থেকে নোট কপি করতে পারে। টিচারের পক্ষে ২৫টা পিসি একা পাহারা দেওয়া সম্ভব না।

**সমাধান – ExamShield:** অপারেটিং সিস্টেম আর নেটওয়ার্ক লেভেলে লক করে। টিচার একটা কমান্ড দেয়:

```bash
sudo examctl start --lab 504 --allow-preset demo-portal
```

তারপর প্রতিটা ল্যাব পিসিতে:

| কী হয় | কিভাবে |
|---|---|
| শুধু পরীক্ষার ওয়েবসাইট খোলে, বাকি সব ব্লক (অন্য সাইট, 8.8.8.8, সরাসরি IP, VPN, DNS-over-HTTPS) | DNS whitelist + firewall |
| USB পেনড্রাইভ কাজ করে না (কীবোর্ড-মাউস চলে) | kernel module ব্লক |
| চ্যাট অ্যাপ খুললেই বন্ধ হয়ে যায় | app blocker service |
| ছাত্রের sudo নেই, তাই কিছু বন্ধ করতে পারে না | Linux users/permissions |
| রিস্টার্ট দিলেও লক থাকে | self-repair timer |
| প্রতিটা লগইন আর প্রতিটা ব্লক হওয়া চেষ্টা লগ হয় | log files → রিপোর্ট |

পরীক্ষা শেষে `sudo examctl stop` দিলে সব আগের মতো হয়ে যায়। `sudo examctl report` দিলে CSV + HTML রিপোর্ট পাওয়া যায়।

---

## 2. কিভাবে কাজ করে (বড় ছবি)

### দুইটা রোল (ইনস্টলের সময় বাছতে হয়)

```
                 ┌────────────────────────────────────┐
                 │        TEACHER SERVER               │
                 │  examctl (কমান্ড) · examshield (মেনু) │
                 │  dnsmasq (DNS) · nginx (ওয়েব)        │
                 │  nftables (firewall) · রিপোর্ট       │
                 └───────────────┬────────────────────┘
                                 │  SSH (key দিয়ে, প্যারালাল)
          ┌──────────────────────┼──────────────────────┐
          ▼                      ▼                      ▼
   ┌─────────────┐        ┌─────────────┐        ┌─────────────┐
   │  LAB PC 01  │        │  LAB PC 02  │  ...   │  LAB PC 25  │
   │ examshield- │        │ examshield- │        │ examshield- │
   │   agent     │        │   agent     │        │   agent     │
   │ firewall,   │        │ firewall,   │        │ firewall,   │
   │ USB, app    │        │ USB, app    │        │ USB, app    │
   │ blocker     │        │ blocker     │        │ blocker     │
   └─────────────┘        └─────────────┘        └─────────────┘
```

- **Teacher Server:** টিচার এখান থেকে পুরো ল্যাব কন্ট্রোল করে। DNS দেয়, ওয়েব পেজ দেয়, রিপোর্ট বানায়।
- **Lab PC:** প্রতিটা ছাত্রের পিসিতে `examshield-agent` চলে। এটাই আসল ব্লকিং করে।
  সার্ভার SSH দিয়ে `examadmin` ইউজার হিসেবে লগইন করে এজেন্টকে বলে "lock" বা "unlock"।

### দুইটা নেটওয়ার্ক মোড (সার্ভার ইনস্টলের সময় বাছতে হয়)

| | **Central mode** | **LAN mode** |
|---|---|---|
| সেটআপ | সার্ভারে ২টা নেটওয়ার্ক কার্ড: একটা ইন্টারনেটে, একটা ল্যাব সুইচে | সব পিসি আগে থেকেই ইউনিভার্সিটির LAN এ |
| সার্ভার দেয় | DHCP + DNS + NAT gateway + gateway firewall | শুধু DNS (DHCP বন্ধ, নেটওয়ার্কে কিছু বদলায় না) |
| ব্লকিং হয় | সার্ভার gateway **আর** প্রতিটা পিসির firewall | প্রতিটা পিসির নিজের firewall |
| সার্ভার বন্ধ হলে | কোনো ইন্টারনেট নেই (fail-closed) | পিসির firewall ব্লক চালিয়ে যায় (fail-closed) |

> **Fail-closed** মানে: কিছু ভুল হলে বা সার্ভার না পেলে পিসি **লক থাকে**, খুলে যায় না।

### ক্ষমতা
১ থেকে ২৫টা (বা বেশি) ল্যাব পিসি, কোড বদলানো ছাড়াই। সব কাজ **প্যারালাল** চলে
(`MAX_PARALLEL=10` একসাথে, `SSH_TIMEOUT=5` সেকেন্ড), তাই একটা নষ্ট পিসি পুরো ল্যাব আটকায় না।

---

## 3. আমরা কী কী টেকনোলজি ব্যবহার করছি

| টেকনোলজি | কোথায় | কী কাজে |
|---|---|---|
| **Bash** | সব স্ক্রিপ্ট | আমাদের নিজেদের সব কোড (Python নেই, ডাটাবেস নেই) |
| **nftables** | সার্ভার + ল্যাব পিসি | Firewall – অ্যালাউড IP ছাড়া সব ড্রপ, লগ প্রিফিক্স `EXAMSHIELD-DROP` / `EXAMSHIELD-PC-DROP` |
| **dnsmasq** | সার্ভার | DNS (আর central mode এ DHCP)। পরীক্ষায় শুধু অ্যালাউড ডোমেইনের উত্তর দেয়, বাকি সব NXDOMAIN; `nftset=` দিয়ে অ্যালাউড সাইটের IP অটো firewall সেটে যোগ করে |
| **nginx** | সার্ভার | ডেমো পরীক্ষার পেজ, pairing key, অ্যালাউড IP লিস্ট, HTML রিপোর্ট |
| **OpenSSH** (ed25519 key) | দুই দিকেই | সার্ভার থেকে ল্যাব পিসি কন্ট্রোল, শুধু key দিয়ে লগইন |
| **sudoers** | ল্যাব পিসি | `examadmin` শুধু `examshield-agent` চালাতে পারে, আর কিছু না |
| **systemd** services + timers | দুই দিকেই | app blocker, self-repair (প্রতি ৩০ সেকেন্ড), allowlist sync (প্রতি ১০ সেকেন্ড) |
| **modprobe.d** (kernel modules) | ল্যাব পিসি | `usb_storage` আর `uas` লোড হতে দেয় না |
| **udev** | ল্যাব পিসি | পেনড্রাইভ লাগালে violation লগ করে |
| **resolvectl** | ল্যাব পিসি | পরীক্ষার সময় পিসির DNS সার্ভারের দিকে ঘোরায় |
| **netplan, sysctl, NAT** | সার্ভার (central) | ল্যাব কার্ডে static IP, IP forwarding, masquerade |
| **last / wtmp, journalctl** | রিপোর্ট | কে কখন লগইন করেছে, kernel firewall লগ |
| **whiptail** | সার্ভার | টিচারের টেক্সট মেনু |
| **CPU scheduling (SJF / FCFS)** | সার্ভার | কোন পিসির কাজ আগে শুরু হবে (কোর্সের টপিক) |
| **CSV + HTML** | রিপোর্ট | ফলাফল (CSV চাইলে Excel/MySQL এ ইমপোর্ট করা যায়) |

---

## 4. ফোল্ডার আর ফাইল – কোন ফাইল কী করে

```
OS_project/
├── examshield-install        ← ইনস্টলার (রোল বাছাই, --uninstall)
├── common/lib.sh             ← সবার শেয়ার করা কোড
├── config/                   ← কনফিগ উদাহরণ + প্রিসেট
├── server/                   ← টিচার সার্ভারের সব কোড
├── client/                   ← ল্যাব পিসির সব কোড
├── report/                   ← রিপোর্ট বানানো
├── tests/                    ← ইউনিট + ইন্টিগ্রেশন টেস্ট
├── tools/                    ← চেক + রিলিজ বানানো
└── docs/                     ← সব ডকুমেন্টেশন
```

### প্রধান ফাইলগুলো (এগুলো বুঝলেই পুরো প্রজেক্ট বোঝা যাবে)

| ফাইল | কে চালায় | কী করে |
|---|---|---|
| **`server/examctl`** | টিচার | **প্রধান প্রোগ্রাম।** check, start, stop, status, allow, disallow, allowed, test-site, discover, add, remove, list, report, pair-code, sched-report |
| **`client/examshield-agent`** | সার্ভার (SSH দিয়ে) | **ল্যাব পিসির প্রধান প্রোগ্রাম।** lock, unlock, status, refresh, repair, collect, test-site, selftest |
| **`common/lib.sh`** | সব স্ক্রিপ্ট | কালার, লগ, কনফিগ লোড, `run_cmd` (dry-run/mock), ইনপুট যাচাই, PC লিস্ট, **প্যারালাল ইঞ্জিন + SJF scheduling** |
| **`examshield-install`** | অ্যাডমিন (একবার) | মেনু: `[1] Teacher Server [2] Lab PC`; ফ্ল্যাগ; `--uninstall` |

### সার্ভারের ফাইল (`server/`)

| ফাইল | কী করে |
|---|---|
| `examctl` | টিচারের কমান্ড (উপরে দেখো) |
| `examshield` | whiptail মেনু – ভেতরে শুধু `examctl` চালায় |
| `install-server.sh` | সার্ভার ইনস্টল/আনইনস্টল: প্যাকেজ, nginx, dnsmasq, key, pairing code |
| `network-central.sh` | Central mode: netplan static IP, IP forwarding |
| `firewall-gateway.sh` | সার্ভার firewall (nftables): normal = NAT, exam = শুধু অ্যালাউড IP তে 80/443 |
| `dnsmasq/render.sh` | dnsmasq কনফিগ বানায়: normal = সব ফরোয়ার্ড, exam = whitelist |
| `pairing.sh` | র‍্যান্ডম pairing code + SSH key বানায়, `http://<server>/examshield/pair/<code>/server.pub` এ রাখে |
| `join.sh` | Lab PC র এক লাইনের ইনস্টলার। সার্ভার নিজের IP বসিয়ে `http://<server>/examshield/join.sh` এ রাখে (ছোট ঠিকানা: `<server>/join`), সাথে প্রোগ্রামের প্যাকেজ |
| `scheduler.sh` | FCFS / SJF / Round Robin হিসাব (`examctl sched-report`) |
| `nginx/examshield.conf` | ওয়েব সাইট কনফিগ |
| `portal/index.html` | ডেমো পরীক্ষার পেজ (টাইমার + MCQ) |
| `systemd/` | `examshield-server.service` (বুটে মোড ফেরত আনে), `examshield-allowsync.timer` (প্রতি ১০ সেকেন্ড অ্যালাউড IP পাবলিশ) |

### ল্যাব পিসির ফাইল (`client/`)

| ফাইল | কী করে |
|---|---|
| `examshield-agent` | লক/আনলক করে (উপরে দেখো) |
| `install-client.sh` | ল্যাব পিসি ইনস্টল: pairing code দিয়ে key নামায়, `examadmin` + sudoers, `student` ইউজার (sudo ছাড়া) |
| `firewall-pc.sh` | পিসির firewall (nftables): loopback, সার্ভার, শুধু সার্ভারে DNS, অ্যালাউড IP তে 80/443; বাকি ড্রপ + লগ |
| `systemd/examshield-appblock.service` | প্রতি ২ সেকেন্ডে চ্যাট অ্যাপ খুঁজে বন্ধ করে |
| `systemd/examshield-repair.timer` + `.service` | প্রতি ৩০ সেকেন্ড + বুটে: লক ভাঙা থাকলে আবার লাগায়, অ্যালাউড IP আপডেট করে |
| `udev/99-examshield-usb.rules` | USB mass-storage (class 08) লাগালে violation লগ |

### বাকি ফাইল

| ফাইল/ফোল্ডার | কী করে |
|---|---|
| `report/make_report.sh` + `template.html` | ৪ রকম লগ পড়ে CSV + HTML রিপোর্ট বানায় |
| `config/examshield.conf.example` | একমাত্র কনফিগ ফাইলের উদাহরণ (`/etc/examshield/examshield.conf`, permission 600) |
| `config/presets/*.list` | রেডিমেড অ্যালাউড সাইট লিস্ট: `demo-portal`, `google-forms`, `moodle-example` |
| `tests/run_unit.sh`, `tests/unit/` | নিজেদের লেখা টেস্ট রানার + ৬৫টা ইউনিট টেস্ট |
| `tests/mocks/` | নকল `ssh`, `nft`, `systemctl`, `modprobe`… (Windows এ টেস্ট করার জন্য) |
| `tests/fixtures/` | নমুনা লগ আর প্রত্যাশিত কনফিগ |
| `tests/integration/run_matrix.sh` | আসল Linux এ ১২টা চিটিং চেষ্টা টেস্ট |
| `tests/integration/scale_test.sh` | ২২টা নকল পিসি যোগ করে স্পিড টেস্ট |
| `tools/check.sh` | পুরো চেক: CRLF → `bash -n` → shellcheck → ইউনিট টেস্ট → রিলিজ |
| `tools/make-release.sh` | `dist/examshield-1.0.0.run` (এক ফাইলের ইনস্টলার), `.tar.gz`, `.zip`, `SHA256SUMS` |

### সার্ভারে ইনস্টলের পর জিনিসগুলো কোথায় থাকে

| পাথ | কী |
|---|---|
| `/usr/local/lib/examshield/` | প্রোগ্রাম ফাইল |
| `/usr/local/sbin/examctl`, `examshield`, `examshield-agent` | কমান্ড |
| `/etc/examshield/examshield.conf` | কনফিগ (600) |
| `/etc/examshield/pcs.list` | ল্যাব পিসির লিস্ট (নাম, IP, MAC) – একমাত্র সোর্স |
| `/etc/examshield/allowed.list` | অ্যালাউড সাইট |
| `/etc/examshield/state` | `exam` বা `normal` |
| `/var/lib/examshield/sessions/<id>/` | প্রতিটা পরীক্ষার রেকর্ড (শুরু, শেষ, ল্যাব, সাইট, পিসি) |
| `/var/lib/examshield/reports/` | রিপোর্ট |
| `/var/lib/examshield/burst-times.txt` | প্রতিটা পিসির মাপা সময় (scheduling) |
| `/var/log/examshield/` | `server.log`, `agent.log`, `violations.csv`, `dnsmasq.log` |

---

## 5. সব ফিচার (F01–F31) – কী করে, কিভাবে ব্যবহার

### ইনস্টল আর সেটআপ

| ID | ফিচার | কী করে | কিভাবে ব্যবহার |
|---|---|---|---|
| F01 | এক ইনস্টলার, রোল বাছাই | একটা স্ক্রিপ্টে সার্ভার বা ল্যাব পিসি; দুইবার চালালেও সমস্যা নেই | `sudo ./examshield-install` বা `sudo bash examshield-1.0.0.run --role server ...` |
| F02 | নেটওয়ার্ক মোড | central (DHCP+DNS+NAT) বা lan (শুধু DNS) | `--mode central` / `--mode lan` |
| F03 | Pairing | র‍্যান্ডম কোড (যেমন `4829-13`); ভুল কোড দিলে 404 এরর; `examadmin` শুধু key দিয়ে; সীমিত sudo | `--server <ip> --code <code>` |
| F04 | পিসি খোঁজা + লিস্ট | central: DHCP leases, lan: সাবনেট স্ক্যান; সার্ভারের key মানলেই ল্যাব পিসি | `examctl discover`, `add`, `remove`, `list` |
| F05 | এক কনফিগ ফাইল + প্রিসেট | সব সেটিং এক জায়গায় | `/etc/examshield/examshield.conf`, `config/presets/` |

### নেটওয়ার্ক লক

| ID | ফিচার | কী করে | কিভাবে ব্যবহার |
|---|---|---|---|
| F06 | Central gateway | dnsmasq DHCP+DNS, `portal.exam.lan`, NAT; systemd-resolved এর সাথে port 53 এর ঝামেলা মেটায় | central mode এ অটো |
| F07 | DNS whitelist | পরীক্ষায় শুধু অ্যালাউড ডোমেইন (আর সাবডোমেইন) উত্তর পায়; বাকি NXDOMAIN; সব কোয়েরি লগ | `examctl start` এ অটো |
| F08 | Gateway firewall | পরীক্ষায় ল্যাব → শুধু অ্যালাউড IP তে TCP 80/443; বাকি ড্রপ + লগ | central mode এ অটো |
| F09 | ল্যাব পিসির নিজের firewall | দুই মোডেই; DNS শুধু সার্ভারে; প্রতি ৩০ সেকেন্ডে অ্যালাউড IP আপডেট; সার্ভার না পেলেও ব্লক | অটো |
| F10 | অ্যালাউড ওয়েবসাইট | ডোমেইন বা IP; ভুল ইনপুট বাতিল; চলাকালীন যোগ/বাদ; কোনো সাইটের সব রিসোর্স লোড হয় কিনা পরীক্ষা | `--allow`, `--allow-preset`, `examctl allow`, `disallow`, `allowed`, `test-site <url>` |

### ডিভাইস আর অ্যাপ লক (ল্যাব পিসিতে)

| ID | ফিচার | কী করে | কিভাবে ব্যবহার |
|---|---|---|---|
| F11 | USB স্টোরেজ ব্লক | `usb_storage` আর `uas` মডিউল বন্ধ; কীবোর্ড/মাউস চলে; পেনড্রাইভ লাগালে লগ | অটো |
| F12 | অ্যাপ ব্লকার | প্রতি ২ সেকেন্ডে telegram, discord, whatsapp, signal… বন্ধ করে লগ করে | কনফিগে `APP_BLACKLIST` |
| F13 | ছাত্রের অ্যাকাউন্ট | `student` ইউজার আছে আর sudo নেই; কারো অবৈধ sudo থাকলে check ফেল | অটো + `examctl check` |
| F14 | Self-repair | state=exam আর কিছু মিসিং হলে (firewall, USB rule, ব্লকার) প্রতি ৩০ সেকেন্ডে আবার লাগায়; রিবুটের পরেও | অটো |

### টিচারের কন্ট্রোল

| ID | ফিচার | কী করে | কিভাবে ব্যবহার |
|---|---|---|---|
| F15 | Check | প্রতিটা পিসি: SSH, এজেন্ট ভার্সন, student এর sudo নেই, অবস্থা, ঘড়ির পার্থক্য → `READY` / `NOT READY (কারণ)` / `UNREACHABLE` | `sudo examctl check` |
| F16 | Start | ৫ ধাপের আউটপুট, session ID | `sudo examctl start --lab 504 --allow-preset demo-portal [--only pc-03,pc-07]` |
| F17 | Stop | সব আনলক, `EXAM MODE: OFF`; `--force` = বন্ধ পিসি থাকলেও চালিয়ে যাও | `sudo examctl stop [--force]` |
| F18 | Status | মোড, session, শুরুর সময়, অ্যালাউড সাইট, প্রতি পিসির অবস্থা | `sudo examctl status` |
| F19 | প্যারালাল ইঞ্জিন | একসাথে `MAX_PARALLEL` টা, প্রতিটায় `SSH_TIMEOUT`; একটা মরা পিসি বাকিদের আটকায় না; মোট সময় দেখায় | সব কমান্ডে অটো |
| F20 | লগিং | server.log, agent.log, violations.csv, session ফোল্ডার | `/var/log/examshield/` |
| F21 | রিপোর্ট | হাজিরা, ব্লক হওয়া DNS, firewall drop, USB চেষ্টা, বন্ধ করা অ্যাপ → CSV + HTML; ওয়েবেও | `sudo examctl report [session-id]` |
| F22 | ডেমো পোর্টাল | সার্ভারে একটা নকল পরীক্ষার পেজ | `http://<server-ip>/portal/` |
| F23 | টিচার মেনু | whiptail মেনু (না থাকলে সাধারণ Bash মেনু) | `sudo examshield` |
| F24 | আনইনস্টল + ইমার্জেন্সি | সব আগের মতো ফেরত; লোকাল অ্যাডমিন পিসি নিজে আনলক করতে পারে | `--uninstall`, `sudo examshield-agent unlock` |

### কোয়ালিটি, টেস্ট, প্যাকেজ

| ID | ফিচার | কী করে |
|---|---|---|
| F25 | Dry-run / mock | `EXAMSHIELD_DRYRUN=1` = কিছু না করে শুধু প্রিন্ট; `EXAMSHIELD_MOCK_BIN` = নকল সিস্টেম কমান্ড (Windows এ টেস্ট সম্ভব হয় এজন্য) |
| F26 | টেস্ট | ৬৫টা ইউনিট টেস্ট, ১২টা চিটিং টেস্ট (`run_matrix.sh`), স্কেল টেস্ট, `tools/check.sh` |
| F27 | রিলিজ | এক ফাইলের ইনস্টলার `.run` (SHA-256 চেক সহ), `.tar.gz`, `.zip` |
| F28 | ডকুমেন্টেশন | README + `docs/` |
| F29 | বোঝার মতো কোড | শুধু Bash, প্রতিটা ফাইলে হেডার কমেন্ট, প্রতিটা স্ক্রিপ্টে `--help`, `set -euo pipefail` |
| F30 | নিরাপত্তা | রেপোতে কোনো সিক্রেট নেই, র‍্যান্ডম কোড, ঠিক permission (755/600/640), key-only SSH, সীমিত sudo, সব ইনপুট যাচাই |
| F31 | CPU scheduling | পিসির কাজগুলো SJF (ডিফল্ট) বা FCFS অর্ডারে শুরু; FCFS / SJF / Round Robin তুলনা — `sudo examctl sched-report` |

---

## 6. `examctl start` দিলে ভেতরে কী হয় (ধাপে ধাপে)

```
[1/5] SSH to 3 lab PCs ........ OK
[2/5] USB + app lock .......... OK
[3/5] DNS + gateway policy .... OK
[4/5] Readiness: PC-01 OK  PC-02 OK  PC-03 OK
[5/5] Logging ................. ON
EXAM MODE: ACTIVE   (lab 504, 3 PCs, 4.1 s)
```

0. **যাচাই:** `--allow` এর সাইটগুলো ঠিক আছে কিনা দেখে `allowed.list` এ সেভ করে। নতুন session ID বানায়, state = `exam` লেখে।
   অ্যালাউড ডোমেইনের IP বের করে `http://<server>/examshield/state/allow-ips.txt` এ পাবলিশ করে।
1. **[1/5]** প্রতিটা পিসিতে প্যারালালে SSH করে `examshield-agent status` চালায় (SJF অর্ডারে)। কে পৌঁছানো যায় দেখে।
2. **[2/5]** পৌঁছানো যায় এমন প্রতিটা পিসিতে `examshield-agent lock <ips>`:
   firewall চালু → DNS সার্ভারের দিকে → USB মডিউল বন্ধ + udev rule → app blocker চালু → state = exam।
3. **[3/5]** সার্ভারে: dnsmasq whitelist কনফিগ, (central mode এ) gateway firewall exam মোডে।
4. **[4/5]** আবার status নিয়ে দেখে প্রতিটা পিসি আসলেই লক কিনা।
5. **[5/5]** লগিং চালু, session রেকর্ড শেষ। মোট সময় দেখায়।

চলার সময়: প্রতিটা পিসির self-repair timer প্রতি ৩০ সেকেন্ডে লক চেক করে আর অ্যালাউড IP আপডেট করে।
`examctl stop` ঠিক উল্টোটা করে (`examshield-agent unlock`, সার্ভার normal মোডে)।

---

## 7. কোর্সের টপিক আর Engineering Problems (EP1–EP3)

### কোর্সের কোন টপিক কোথায় (শুধু যেগুলো আসলেই কাজে লাগে)

| কোর্সের টপিক | প্রজেক্টে কোথায় |
|---|---|
| Shell scripting (variable, if/case, loop, function) | সব স্ক্রিপ্ট |
| Linux কমান্ড, ফাইল, টেক্সট টুল (awk, sed, grep) | `report/make_report.sh` |
| Permissions (chmod, chown) | ইনস্টলার, কনফিগ 600, লগ 640 |
| Users, groups, sudo | `client/install-client.sh` (student, examadmin, sudoers) |
| সফটওয়্যার ইনস্টল (apt) | `examshield-install` |
| Processes, signals | app blocker (`ps` + `kill -9`), প্যারালাল ইঞ্জিন (`&`, `wait -n`) |
| Kernel modules | USB ব্লক (`modprobe`) |
| systemd, udev | `client/systemd/`, `client/udev/` |
| Log files | `/var/log/examshield/`, `last`, `journalctl` |
| **CPU scheduling (FCFS, SJF, Round Robin)** | `common/lib.sh`, `server/scheduler.sh` |
| Networking: DNS, DHCP, NAT, firewall | dnsmasq, nftables |

**যা ব্যবহার করিনি (ইচ্ছা করে):** Deadlock (Banker's algorithm) আর Page replacement।
আমাদের প্রজেক্টে এমন কোনো সমস্যা নেই (কাজগুলো একটা রিসোর্স ধরে আরেকটার জন্য অপেক্ষা করে না, মেমরিও ম্যানেজ করি না)।
জোর করে বসালে সেটা নকল হতো।

### EP1 – বিভিন্ন জায়গা থেকে বিভিন্ন ফরম্যাটের ডাটা, পরিষ্কার করতে হয়
রিপোর্ট ৪ রকম লগ পড়ে: dnsmasq লগ (সালের উল্লেখ নেই, নামের বদলে IP), kernel firewall লগ (key=value লেখার ভেতরে),
`last` (লগআউট সময় না-ও থাকতে পারে), এজেন্টের CSV (কমা আর HTML অক্ষর)।
`make_report.sh` সব সময়কে epoch এ আনে, শুধু পরীক্ষার সময়ের লাইন রাখে, IP কে পিসির নাম বানায়,
CSV/HTML নিরাপদ করে → এক ফরম্যাটের CSV + HTML।

### EP2 – পরস্পরবিরোধী চাহিদা, বিভিন্ন OS অ্যালগরিদম দিয়ে সমাধান
পরীক্ষা শুরুর সময় চাহিদাগুলো একে অপরের বিরুদ্ধে: (ক) প্রতিটা পিসি যত তাড়াতাড়ি সম্ভব লক হোক, (খ) পুরো কমান্ড দ্রুত শেষ হোক,
(গ) মরা পিসি যেন বাকিদের আটকে না রাখে, (ঘ) সার্ভারে একসাথে বেশি চাপ না পড়ে।
আমরা আসল মাপা সময় দিয়ে FCFS, SJF আর Round Robin তুলনা করি:

```
$ sudo examctl sched-report
1) Textbook view: one CPU, all 5 jobs arrive at time 0
   Algorithm                Avg waiting   Avg turnaround
   FCFS                           3.65s            5.17s
   SJF (non-preemptive)           0.83s            2.35s
   Round Robin (q=100ms)          1.69s            3.21s

2) Real ExamShield engine: 2 slots (MAX_PARALLEL), no preemption
   Order                    Avg waiting   Avg turnaround   Total time
   FCFS (by name)                 0.83s            2.35s        5.24s
   SJF (shortest first)           0.21s            1.73s        5.55s
```
SJF এ গড় অপেক্ষা সবচেয়ে কম, কিন্তু মোট সময় একটু বেশি হতে পারে — এটাই বিরোধ।
পরীক্ষায় "বেশিরভাগ পিসি তাড়াতাড়ি লক" বেশি জরুরি, তাই ডিফল্ট **SJF**।
Round Robin শুধু তুলনার জন্য, কারণ একটা SSH কাজ মাঝপথে থামানো যায় না (non-preemptive)।

### EP3 – সহজ সমাধান নেই, নিজের চিন্তা লাগে
আমাদের নিজের আইডিয়া: ল্যাবকে একটা CPU scheduling সমস্যা হিসেবে দেখা —
প্রতিটা পিসির SSH কাজ = **process**, `MAX_PARALLEL` এর প্রতিটা স্লট = **CPU**,
পিসিটা আগের বার কত সময় নিয়েছিল = **burst time** (`burst-times.txt` এ সেভ)।
SJF এর জন্য burst time আগে জানতে হয় — আমরা আগের রানের মাপ থেকে অনুমান করি, যেমন আসল OS করে।
মরা পিসির সময় লম্বা (timeout) হয়, তাই পরের বার সে সবার শেষে যায়।

বিস্তারিত: [`docs/COURSE_MAPPING.md`](docs/COURSE_MAPPING.md)।

---

## 8. ইনস্টল করার নিয়ম

### কী লাগবে
- **Teacher PC:** Ubuntu 24.04 বা Linux Mint 22 (এখানে শুধু `server` রোল — কখনো `client` না, দিলে নিজের ইন্টারনেট বন্ধ)।
- **Lab PC:** আরেকটা Ubuntu/Mint পিসি, বা VirtualBox VM (Network = **Bridged Adapter**)।
- দুইটাই একই Wi-Fi/রাউটারে, ইনস্টলের সময় ইন্টারনেট।

### ধাপ ১ – ইনস্টলার ফাইল নামাও (শুধু Teacher PC তে)
তৈরি করা ইনস্টলার রেপোর [`install/`](install/) ফোল্ডারে আছে। Teacher PC তে সরাসরি নামাও (পেনড্রাইভ লাগবে না):
```bash
wget https://github.com/tawhid4244/examshield/raw/master/install/examshield-1.0.0.run
```
নিজে বানাতে চাইলে: `bash tools/make-release.sh` → `dist/examshield-1.0.0.run`।

> ক্লোন করা ফোল্ডার থেকে সরাসরিও ইনস্টল করা যায়: `.run` এর বদলে `sudo ./examshield-install ...` (একই অপশন)।

### ধাপ ২ – Teacher PC তে ইনস্টল
ফাইলটা যে ফোল্ডারে রেখেছো সেখানে টার্মিনাল খোলো (ফোল্ডারে Right-click → "Open in Terminal"):
```bash
hostname -I
sudo apt update
sudo bash examshield-1.0.0.run --role server --mode lan --lab 504
```
শেষে একটা বক্সে **Server IP** আর **Pairing code** দেখাবে — লিখে রাখো (পরে: `sudo examctl pair-code`)।

চেক:
```bash
systemctl status dnsmasq nginx --no-pager
curl -I http://<server-ip>/portal/
```
Mint এ `sudo ufw status` "active" দেখালে: `sudo ufw allow 80/tcp` আর `sudo ufw allow 53`।

### ধাপ ৩ – প্রতিটা Lab PC তে ইনস্টল (কোনো ফাইল কপি লাগবে না)
সার্ভার ইনস্টলের শেষে যে এক লাইনের কমান্ড দেখায়, সেটা Lab PC র টার্মিনালে দাও
(Lab PC নিজেই সার্ভার থেকে ExamShield নামিয়ে ইনস্টল করবে):
```bash
wget -nv -O- <server-ip>/join | sudo bash -s <pairing-code>
```
বিকল্প (পেনড্রাইভে `.run` ফাইল নিয়ে): `sudo bash examshield-1.0.0.run --role client --server <server-ip> --code <pairing-code>`
এটা `examadmin` (সার্ভার কন্ট্রোলের জন্য) আর `student` (পাসওয়ার্ড `student`, sudo নেই) ইউজার বানায়। শেষে পিসির নাম আর IP দেখায়।

### Central mode (ঐচ্ছিক, ২টা নেটওয়ার্ক কার্ড আর আলাদা ল্যাব সুইচ থাকলে)
```bash
sudo bash examshield-1.0.0.run --role server --mode central --wan-nic enp0s3 --lab-nic enp0s8 --lab 504
```
ল্যাব নেটওয়ার্ক `10.10.10.0/24`, সার্ভার `10.10.10.1`, ল্যাব পিসি DHCP থেকে IP পায়। VirtualBox সেটআপ: [`docs/INSTALL.md`](docs/INSTALL.md)।

### আনইনস্টল
আগে প্রতিটা ল্যাব পিসিতে, তারপর সার্ভারে:
```bash
sudo /usr/local/lib/examshield/examshield-install --uninstall
```

ধাপে ধাপে ইনস্টল + ১৪টা টেস্ট (ফলাফলের টেবিল সহ): [`install/README.md`](install/README.md)।

---

## 9. ব্যবহার করার নিয়ম (সব কমান্ড)

সব কমান্ড **Teacher PC** তে, `sudo` দিয়ে:

| কমান্ড | কী করে |
|---|---|
| `examctl discover` | ল্যাব পিসি খুঁজে লিস্টে যোগ করে |
| `examctl add pc-01 192.168.0.110` / `remove pc-01` / `list` | লিস্ট হাতে ম্যানেজ |
| `examctl check` | সব পিসি রেডি? `READY / NOT READY / UNREACHABLE` |
| `examctl start --lab 504 --allow-preset demo-portal` | পরীক্ষা শুরু |
| `examctl start --lab 504 --allow exam.diu.edu.bd,10.0.0.5` | নিজের সাইট/IP দিয়ে শুরু |
| `examctl start --only pc-03,pc-07` | শুধু কয়েকটা পিসি লক (চলমান পরীক্ষায় পিসি যোগ করতেও) |
| `examctl status` | এখন কী অবস্থা |
| `examctl allow docs.google.com` / `disallow ...` / `allowed` | চলাকালীন সাইট যোগ/বাদ/দেখা |
| `examctl test-site https://forms.gle/xyz` | পেজটা পরীক্ষা মোডে পুরো লোড হয় কিনা, কোন ডোমেইন লাগবে |
| `examctl stop` / `stop --force` | পরীক্ষা শেষ (বন্ধ পিসি থাকলে `--force`) |
| `examctl report [session-id]` | CSV + HTML রিপোর্ট; ওয়েবে `http://<server-ip>/examshield/report/latest/report.html` |
| `examctl sched-report [--quantum 100]` | FCFS / SJF / Round Robin তুলনা |
| `examctl pair-code` | pairing code + ল্যাব পিসি ইনস্টলের কমান্ড |
| `examctl --help`, `examctl start --help` | সাহায্য |
| `examshield` | মেনু: Check PCs · Set allowed websites · Start · Stop · Status · Report · Manage PCs · Exit |

**Lab PC তে (ইমার্জেন্সি, লোকাল অ্যাডমিন):**
```bash
sudo examshield-agent status
sudo examshield-agent unlock
```

### একটা পূর্ণ পরীক্ষা – উদাহরণ
```bash
sudo examctl discover
sudo examctl check
sudo examctl start --lab 504 --allow-preset google-forms
sudo examctl status
sudo examctl stop
sudo examctl report
```

---

## 10. টেস্টিং – টিমমেটরা কিভাবে টেস্ট করবে

### A) কোড টেস্ট – কোনো Linux সেটআপ ছাড়াই (Windows বা Linux)
Windows এ **Git Bash** লাগবে (Linux এ সাধারণ টার্মিনাল)। রেপো ক্লোন করে:
```bash
bash tools/check.sh
```
এটা চালায়: CRLF চেক → সব স্ক্রিপ্টে `bash -n` → shellcheck (থাকলে) → **৬৫টা ইউনিট টেস্ট** → রিলিজ বিল্ড।
শেষে `CHECK PASSED` দেখাতে হবে। শুধু ইউনিট টেস্ট: `bash tests/run_unit.sh` (বা `bash tests/run_unit.sh scheduler`)।

এখানে আসল `ssh`, `nft`, `systemctl` ইত্যাদির বদলে `tests/mocks/` এর নকল কমান্ড চলে, তাই কম্পিউটারে কিছু বদলায় না।

Scheduling ডেমো (Git Bash এ):
```bash
source server/scheduler.sh
sched_report 2 100 'pc-01 1800' 'pc-02 240' 'pc-03 5000' 'pc-04 310' 'pc-05 260'
```

### B) আসল টেস্ট – ২টা Linux পিসি দিয়ে
ইনস্টল (অংশ ৮) করার পর, পরীক্ষা চালু রেখে Teacher PC তে:
```bash
sudo tests/integration/run_matrix.sh <lab-pc-name>
sudo tests/integration/run_matrix.sh <lab-pc-name> --mode normal
sudo tests/integration/scale_test.sh
```
প্রথমটা পরীক্ষা মোডে ১২টা চেষ্টা করে, সবগুলো PASS হতে হবে (শেষে নিজেই `examctl stop` দেয়)।
দ্বিতীয়টা পরীক্ষা বন্ধ অবস্থায় চালায় — তখন ব্লক হয় না, প্রমাণ যে ব্লকিং ExamShield এর কাজ।
তৃতীয়টা ২২টা নকল পিসি যোগ করে, ৩০ সেকেন্ডের মধ্যে শেষ হতে হবে।

১২টা চিটিং চেষ্টা:

| # | চেষ্টা | পরীক্ষা মোডে যা হওয়া উচিত |
|---|---|---|
| 1 | পোর্টাল খোলা | কাজ করে |
| 2 | `google.com` DNS | NXDOMAIN |
| 3 | `chat.openai.com` DNS | NXDOMAIN |
| 4 | 8.8.8.8 দিয়ে DNS | timeout |
| 5 | সরাসরি পাবলিক IP তে HTTP | ব্লক |
| 6 | সরাসরি পাবলিক IP তে HTTPS | ব্লক |
| 7 | DoH `https://1.1.1.1/dns-query` | ব্লক |
| 8 | `modprobe usb_storage` | ফেল |
| 9 | নকল চ্যাট প্রসেস | ৩ সেকেন্ডে বন্ধ |
| 10 | student এর `sudo -n true` | অনুমতি নেই |
| 11 | হাতে firewall rule মুছে ফেলা | ৩৫ সেকেন্ডের মধ্যে self-repair |
| 12 | `examctl stop` এর পর | ইন্টারনেট আবার চলে |

**হাতে টেস্ট (Lab PC তে `student` হিসেবে লগইন করে):** পোর্টাল খোলে, google/chatgpt খোলে না,
`sudo ls` চলে না, পেনড্রাইভ mount হয় না, Telegram/Discord খুললে বন্ধ হয়ে যায়, রিস্টার্টের পরেও লক।
পেনড্রাইভ লাগানোর পর Lab PC তে `sudo cat /var/log/examshield/violations.csv` এ `USB_STORAGE` লাইন থাকবে।

### টিমের কাজ ভাগ (প্রস্তাব)
| কে | কী টেস্ট/শিখবে |
|---|---|
| ১ জন | `tools/check.sh` চালানো, `server/examctl` + `common/lib.sh` পড়া (প্যারালাল ইঞ্জিন, scheduling) |
| ১ জন | `client/examshield-agent` + `client/firewall-pc.sh` (লক, USB, অ্যাপ ব্লকার, self-repair) |
| ১ জন | `server/dnsmasq/render.sh` + `server/firewall-gateway.sh` (DNS whitelist, firewall) |
| ১ জন | `report/make_report.sh` (EP1), `docs/COURSE_MAPPING.md`, `docs/VIVA_CHEATSHEET.md` |
| সবাই | ২টা পিসিতে ইনস্টল করে অংশ ১০-B এর টেস্ট |

---

## 11. সমস্যা হলে

| সমস্যা | কী করবে |
|---|---|
| Lab PC লক হয়ে আটকে আছে | Lab PC তে অ্যাডমিন দিয়ে `sudo examshield-agent unlock` |
| `check` এ `UNREACHABLE` | পিসি চালু? একই নেটওয়ার্কে? `ping <pc-ip>`; `sudo examctl list` এ IP ঠিক আছে? |
| `NOT READY (student has sudo)` | Lab PC তে `sudo deluser student sudo` |
| ভুল pairing code → 404 | সার্ভারে `sudo examctl pair-code` দিয়ে সঠিক কোড দেখো |
| অ্যালাউড সাইট পুরো লোড হয় না | `sudo examctl test-site <url>` → যে ডোমেইন বলবে `sudo examctl allow <domain>` |
| ইনস্টলে apt error | ইন্টারনেট চেক, `sudo apt update`, আবার ইনস্টল কমান্ড (দুইবার চালালে ক্ষতি নেই) |

লগ: সার্ভারে `sudo tail -n 30 /var/log/examshield/server.log`, ল্যাব পিসিতে `sudo tail -n 30 /var/log/examshield/agent.log`।
আরো: [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md)।

---

## 12. সীমাবদ্ধতা (সৎ উত্তর)
- **মোবাইল ফোন / মোবাইল ডাটা** আটকানো যায় না — আমরা শুধু ল্যাব পিসি আর ল্যাব নেটওয়ার্ক কন্ট্রোল করি।
- Pairing হয় সাধারণ HTTP তে — বিশ্বস্ত ল্যাব নেটওয়ার্কের জন্য ঠিক আছে, ইন্টারনেটের জন্য না।
- `docs.google.com` অ্যালাউ করলে অন্য Google Docs ও খোলে (ডোমেইন লেভেলের ব্লকিং)।
- পরীক্ষা শুরুর আগে খোলা কানেকশন কিছুক্ষণ চলতে পারে (ব্রাউজার নতুন কানেকশন নিলেই ব্লক)।

---

## 13. প্রজেক্টের বর্তমান অবস্থা

| অংশ | অবস্থা |
|---|---|
| F01–F31 সব ফিচার বানানো | ✅ |
| ৬৫টা ইউনিট টেস্ট (নকল সিস্টেম কমান্ড দিয়ে) | ✅ সব পাস |
| shellcheck | ✅ পরিষ্কার |
| এক ফাইলের ইনস্টলার `.run` | ✅ |
| আসল Linux এ ইনস্টল আর ১২টা টেস্ট (Phase 2) | ⏳ চলছে — প্রথমবার কিছু ছোট বাগ আসতে পারে (বিশেষ করে dnsmasq/nftables সেটিং) |

বাগ পেলে: কোন কমান্ড, পুরো error লেখা, আর `server.log`/`agent.log` এর শেষ অংশ টিমে শেয়ার করো।

---

## 14. আরো পড়ার জন্য

| ফাইল | কী আছে |
|---|---|
| [`README.md`](README.md) | ছোট পরিচিতি (English) |
| [`install/README.md`](install/README.md) | ইনস্টলার ফাইল + ধাপে ধাপে ইনস্টল আর টেস্ট গাইড |
| [`docs/INSTALL.md`](docs/INSTALL.md) | VirtualBox সেটআপ + দুই মোডে ইনস্টল |
| [`docs/HOW_IT_WORKS.md`](docs/HOW_IT_WORKS.md) | প্রতিটা মডিউল কী করে আর কোন OS টপিক |
| [`docs/COURSE_MAPPING.md`](docs/COURSE_MAPPING.md) | কোর্সের টপিক + EP1–EP3 |
| [`docs/VIVA_CHEATSHEET.md`](docs/VIVA_CHEATSHEET.md) | টিচার যা জিজ্ঞেস করতে পারে, ৩৩টা প্রশ্ন-উত্তর |
| [`docs/DEMO_SCRIPT.md`](docs/DEMO_SCRIPT.md) | ৫ মিনিটের লাইভ ডেমো |
| [`docs/SCREENSHOTS.md`](docs/SCREENSHOTS.md) | ল্যাব রিপোর্টের জন্য কোন কোন স্ক্রিনশট |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | কেন এই ডিজাইন (nftables কেন, ডাটাবেস কেন না…) |
| [`docs/FEATURE_CHECKLIST.md`](docs/FEATURE_CHECKLIST.md) | প্রতিটা ফিচারের ফাইল আর টেস্ট |
| [`docs/PHASE2_LINUX_TEST.md`](docs/PHASE2_LINUX_TEST.md) | আসল Linux টেস্ট প্ল্যান |
| [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md) | সমস্যা আর সমাধান |
