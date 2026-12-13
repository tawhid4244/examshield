# ExamShield 1.0.0 – ইনস্টল + টেস্ট গাইড

এই ফোল্ডারে ২টা জিনিস:

| ফাইল | কী |
|---|---|
| [`examshield-1.0.0.run`](examshield-1.0.0.run) | **পুরো সফটওয়্যার এক ফাইলে** (এক ফাইলের ইনস্টলার) |
| `README.md` | এই গাইড |

> **সংক্ষেপে:** শুধু **Teacher PC** তে `.run` ফাইলটা নামাও আর ইনস্টল করো।
> **Student PC** তে কোনো ফাইল লাগবে না — এক লাইনের কমান্ডে সে নিজেই Teacher PC থেকে ExamShield নামিয়ে নেবে।
> পেনড্রাইভ লাগবে না।

```bash
# TEACHER PC
wget https://github.com/tawhid4244/examshield/raw/master/install/examshield-1.0.0.run
sudo bash examshield-1.0.0.run --role server --mode lan --lab 504

# STUDENT PC (Teacher PC র ইনস্টল শেষে এই লাইনটা দেখাবে)
wget -nv -O- http://<server-ip>/examshield/join.sh | sudo bash -s <pairing-code>
```

**নিয়ম:**
- `<...>` এর ভেতরেরটা নিজের মান দিয়ে বদলাও (যেমন `<server-ip>` → `192.168.0.105`)।
- `sudo` পাসওয়ার্ড চাইলে নিজের Linux পাসওয়ার্ড দাও (টাইপ করলে কিছু দেখাবে না — এটা স্বাভাবিক)।
- কোথায় কমান্ড দেবে লেখা আছে: **[TEACHER]** বা **[STUDENT]**।

## সূচিপত্র
- [অংশ A – প্রস্তুতি](#অংশ-a--প্রস্তুতি)
- [অংশ B – TEACHER PC তে ইনস্টল](#অংশ-b--teacher-pc-তে-ইনস্টল)
- [অংশ C – STUDENT PC তে ইনস্টল](#অংশ-c--student-pc-তে-ইনস্টল)
- [অংশ D – টেস্ট (১৪টা, ধাপে ধাপে)](#অংশ-d--টেস্ট-১৪টা-ধাপে-ধাপে)
- [অংশ E – ফলাফলের টেবিল](#অংশ-e--ফলাফলের-টেবিল)
- [অংশ F – সমস্যা হলে](#অংশ-f--সমস্যা-হলে)
- [অংশ G – সব কমান্ড এক জায়গায়](#অংশ-g--সব-কমান্ড-এক-জায়গায়)

---

## অংশ A – প্রস্তুতি

1. **দুইটা কম্পিউটার:**
   - **TEACHER PC** = Linux Mint / Ubuntu পিসি → এখানে শুধু `server`।
   - **STUDENT PC** = আরেকটা Ubuntu / Mint পিসি → এখানে `client`।
   - দ্বিতীয় পিসি না থাকলে: Teacher PC তে VirtualBox এ একটা Ubuntu VM, Network = **Bridged Adapter**।

   > ⚠️ **TEACHER PC তে কখনো `client` ইনস্টল করবে না** — ওই পিসির নিজের ইন্টারনেট বন্ধ হয়ে যাবে।

2. দুইটা পিসি **একই Wi-Fi / একই রাউটারে**, দুইটাতেই ইন্টারনেট চলছে।

---

## অংশ B – TEACHER PC তে ইনস্টল

**B1. টার্মিনাল খোলো** (`Ctrl + Alt + T`) আর একটা ফোল্ডার বানাও:
```bash
mkdir -p ~/examshield
cd ~/examshield
```

**B2. ইনস্টলার নামাও** (GitHub থেকে সরাসরি):
```bash
wget https://github.com/tawhid4244/examshield/raw/master/install/examshield-1.0.0.run
ls -l
```
→ `examshield-1.0.0.run` দেখা যাবে।

**B3. এই পিসির IP দেখো** (লিখে রাখো):
```bash
hostname -I
```
→ প্রথম সংখ্যাটা, যেমন `192.168.0.105`।

**B4. ইনস্টল করো** (আসল কমান্ড):
```bash
sudo apt update
sudo bash examshield-1.0.0.run --role server --mode lan --lab 504
```
`--mode lan` = রাউটার বা নেটওয়ার্কে কিছু বদলায় না, DHCP চালু করে না, শুধু DNS দেয়।

শেষে এরকম একটা বক্স আসবে:
```
=====================================================================
 ExamShield TEACHER SERVER installed  (version 1.0.0)
   Network mode : lan
   Server IP    : 192.168.0.105
   Pairing code : 4829-13
   Demo portal  : http://192.168.0.105/portal/
 Install every lab PC with ONE command (run it ON THE LAB PC):
   wget -nv -O- http://192.168.0.105/examshield/join.sh | sudo bash -s 4829-13
=====================================================================
```
> 📌 **`wget ...` লাইনটা পুরোটা লিখে রাখো (বা ছবি তোলো)।** এটাই Student PC র কমান্ড।
> পরে আবার দেখতে: `sudo examctl pair-code`

**B5. চেক করো:**
```bash
systemctl status dnsmasq nginx --no-pager
curl -I http://<server-ip>/portal/
```
→ দুইটাতেই `active (running)`, আর `200 OK`।

**B6. firewall (ufw) চালু থাকলে পোর্ট খোলো:**
```bash
sudo ufw status
```
`Status: active` দেখালে:
```bash
sudo ufw allow 80/tcp
sudo ufw allow 53
```
(`inactive` হলে কিছু করতে হবে না।)

---

## অংশ C – STUDENT PC তে ইনস্টল

কোনো ফাইল কপি লাগবে না। Student PC তে **নিজের admin অ্যাকাউন্টে** লগইন করো (যেটা দিয়ে Linux ইনস্টল করেছো — `student` দিয়ে না)। টার্মিনাল খোলো।

**C1. Teacher PC কে পাওয়া যাচ্ছে কিনা:**
```bash
ping -c 3 <server-ip>
```
→ `3 received`

**C2. (টেস্ট) ভুল কোড দিয়ে একবার — থেমে যাওয়া উচিত:**
```bash
wget -nv -O- http://<server-ip>/examshield/join.sh | sudo bash -s 0000-00
```
→ `Wrong pairing code '0000-00'` দেখিয়ে থেমে যাবে। ✅

**C3. ইনস্টল করো** (Teacher PC র বক্সের লাইনটা):
```bash
wget -nv -O- http://<server-ip>/examshield/join.sh | sudo bash -s <pairing-code>
```
উদাহরণ: `wget -nv -O- http://192.168.0.105/examshield/join.sh | sudo bash -s 4829-13`

এটা যা করে: সার্ভার থেকে প্যাকেজ নামায় → pairing code দিয়ে সার্ভারের key নেয় →
`examadmin` ইউজার (সার্ভার কন্ট্রোলের জন্য) → `student` ইউজার (পাসওয়ার্ড `student`, sudo নেই) →
firewall, USB rule, app blocker, self-repair ইনস্টল।

শেষে দেখাবে:
```
 ExamShield LAB PC installed
   PC name : <name>
   PC IP   : <ip>
```
নাম আর IP লিখে রাখো। আরো Student PC থাকলে প্রতিটাতে C1–C3।

> **বিকল্প** (`wget ... join.sh` কাজ না করলে): Student PC তেও `.run` ফাইলটা নামাও (B2 এর মতো), তারপর
> `sudo bash examshield-1.0.0.run --role client --server <server-ip> --code <pairing-code>`

---

## অংশ D – টেস্ট (১৪টা, ধাপে ধাপে)

### D-1: সংযোগ আর প্রস্তুতি

**টেস্ট 1 – Student PC খুঁজে পাওয়া** · [TEACHER]
```bash
sudo examctl discover
sudo examctl list
```
✅ প্রত্যাশা: Student PC র নাম আর IP লিস্টে। না পেলে: `sudo examctl add <pc-name> <pc-ip>`

**টেস্ট 2 – রেডি চেক** · [TEACHER]
```bash
sudo examctl check
```
✅ প্রত্যাশা: পিসির পাশে `READY`, শেষে `READY 1 / NOT READY 0 / UNREACHABLE 0`

### D-2: পরীক্ষা চালু

**টেস্ট 3 – Exam START** · [TEACHER]
```bash
sudo examctl start --lab 504 --allow-preset demo-portal
sudo examctl status
```
✅ প্রত্যাশা:
```
[1/5] SSH to 1 lab PCs ........ OK
[2/5] USB + app lock .......... OK
[3/5] DNS + gateway policy .... OK
[4/5] Readiness: <pc> OK
[5/5] Logging ................. ON
EXAM MODE: ACTIVE   (lab 504, 1 PCs, ... s)
```
`status` এ Mode = EXAM, পিসির STATE = exam।

### D-3: চিটিং চেষ্টা — Student PC তে `student` হিসেবে লগইন করে (পাসওয়ার্ড: `student`)

**টেস্ট 4 – পরীক্ষার পেজ খোলে:** ব্রাউজারে `http://<server-ip>/portal/` → ✅ খোলে।

**টেস্ট 5 – অন্য সাইট ব্লক:** ব্রাউজারে google.com, chatgpt.com, facebook.com → ✅ খোলে না। টার্মিনালে:
```bash
curl -m 5 https://www.google.com
ping -c 2 8.8.8.8
```
✅ প্রত্যাশা: error / timeout, কোনো উত্তর নেই।

**টেস্ট 6 – sudo নেই:**
```bash
sudo ls
```
✅ প্রত্যাশা: `student is not in the sudoers file`

**টেস্ট 7 – চ্যাট অ্যাপ বন্ধ হয়:** Telegram/Discord থাকলে খোলো → ২ সেকেন্ডে বন্ধ। না থাকলে নকল অ্যাপ:
```bash
cp /bin/sleep /tmp/telegram
/tmp/telegram 100
```
✅ প্রত্যাশা: ২–৩ সেকেন্ডের মধ্যে `Killed`।

**টেস্ট 8 – পেনড্রাইভ কাজ করে না:** পেনড্রাইভ লাগাও → ✅ ফাইল ম্যানেজারে আসে না।
(VM হলে: VirtualBox মেনু **Devices → USB →** পেনড্রাইভ।)

### D-4: admin দিয়ে ভাঙার চেষ্টা — Student PC তে নিজের admin অ্যাকাউন্টে

**টেস্ট 9 – USB মডিউল লোড হয় না:**
```bash
sudo modprobe usb_storage
sudo cat /var/log/examshield/violations.csv
```
✅ প্রত্যাশা: modprobe error; লগে টেস্ট 7/8 এর লাইন (`APP_KILLED` / `USB_STORAGE`)।

**টেস্ট 10 – Self-repair:**
```bash
sudo nft delete table inet examshield_pc
sudo nft list tables
```
→ `examshield_pc` নেই। **৩৫ সেকেন্ড** অপেক্ষা করো, তারপর:
```bash
sudo nft list tables
```
✅ প্রত্যাশা: `table inet examshield_pc` আবার ফিরে এসেছে।

**টেস্ট 11 – Restart এর পরেও লক:** Student PC restart করো, `student` দিয়ে লগইন করে google.com খোলো → ✅ এখনো ব্লক।
[TEACHER] `sudo examctl status` → ✅ পিসি এখনো exam।

### D-5: অটোমেটিক — ১২টা চিটিং চেষ্টা একসাথে

**টেস্ট 12 – Integration matrix** · [TEACHER] (পরীক্ষা চালু থাকা অবস্থায়)
```bash
cd /usr/local/src/examshield-1.0.0
sudo tests/integration/run_matrix.sh <pc-name>
```
✅ প্রত্যাশা: ১২টাই `PASS` (শেষে নিজে `examctl stop` দেয়)।
তারপর পরীক্ষা বন্ধ অবস্থায় (প্রমাণ যে ব্লকিং ExamShield এর কাজ):
```bash
sudo tests/integration/run_matrix.sh <pc-name> --mode normal
```
✅ প্রত্যাশা: ব্লকিং টেস্টগুলো "খোলা"। ফলাফল CSV: `tests/integration/results/`

### D-6: পরীক্ষা বন্ধ, রিপোর্ট

**টেস্ট 13 – Stop + রিপোর্ট + scheduling** · [TEACHER]
(টেস্ট 12 এর পর আবার চালু করতে: `sudo examctl start --lab 504 --allow-preset demo-portal`)
```bash
sudo examctl stop
sudo examctl report
sudo examctl sched-report
sudo examshield
```
✅ প্রত্যাশা:
- `stop` → `EXAM MODE: OFF`, Student PC তে google.com আবার খোলে।
- `report` → শেষে `Web: http://<server-ip>/examshield/report/latest/report.html` — ব্রাউজারে খোলো (হাজিরা, ব্লক হওয়া সাইট, firewall drop, USB, অ্যাপ)।
- `sched-report` → FCFS / SJF / Round Robin টেবিল।
- `examshield` → মেনু খোলে, প্রতিটা অপশন চেষ্টা করো।

### D-7: কঠিন অবস্থা

**টেস্ট 14 – Student PC বন্ধ থাকলে stop** · [TEACHER]
```bash
sudo examctl start --lab 504 --allow-preset demo-portal
```
Student PC **Shut down** করো, তারপর:
```bash
sudo examctl stop
sudo examctl stop --force
```
✅ প্রত্যাশা: প্রথমটা থেমে যায় (`--force` দিতে বলে), দ্বিতীয়টা `EXAM MODE: OFF`।
Student PC চালু করো, ১ মিনিট অপেক্ষা → ✅ নিজে নিজে আনলক (google.com খোলে)।

**(ঐচ্ছিক) স্কেল টেস্ট — ২২টা নকল পিসি** · [TEACHER]
```bash
cd /usr/local/src/examshield-1.0.0
sudo tests/integration/scale_test.sh
```
✅ প্রত্যাশা: ৩০ সেকেন্ডের কম; নকল পিসি `UNREACHABLE`, আসলটা ঠিক।

---

## অংশ E – ফলাফলের টেবিল

| # | টেস্ট | PASS / FAIL | নোট |
|---|---|---|---|
| 1 | discover / list | | |
| 2 | check → READY | | |
| 3 | start (৫ ধাপ) | | |
| 4 | portal খোলে | | |
| 5 | অন্য সাইট ব্লক | | |
| 6 | student এর sudo নেই | | |
| 7 | চ্যাট অ্যাপ বন্ধ | | |
| 8 | পেনড্রাইভ mount হয় না | | |
| 9 | `modprobe usb_storage` ফেল | | |
| 10 | self-repair ৩৫ সেকেন্ডে | | |
| 11 | restart এর পরেও লক | | |
| 12 | `run_matrix` ১২/১২ PASS | | |
| 13 | stop + report + sched-report | | |
| 14 | `stop --force` + নিজে আনলক | | |

**FAIL হলে** টিমে শেয়ার করো: কোন টেস্ট, পুরো error লেখা, আর এই লগের শেষ অংশ:
```bash
sudo tail -n 40 /var/log/examshield/server.log
sudo tail -n 40 /var/log/examshield/agent.log
```
(প্রথমটা Teacher PC তে, দ্বিতীয়টা Student PC তে।)

---

## অংশ F – সমস্যা হলে

| সমস্যা | কী করবে |
|---|---|
| Student PC লক হয়ে আটকে আছে | Student PC তে admin দিয়ে: `sudo examshield-agent unlock` |
| C3 এ `wget` কিছুই করে না / "Cannot download" | Teacher PC চালু? একই Wi-Fi? `ping -c 3 <server-ip>`; ufw চালু থাকলে B6 |
| "Wrong pairing code" | Teacher PC তে `sudo examctl pair-code` → সঠিক কোড আর কমান্ড |
| `check` এ `UNREACHABLE` | Student PC চালু? `ping -c 3 <pc-ip>`; `sudo examctl list` এ IP ঠিক আছে? |
| `NOT READY (student has sudo)` | Student PC তে: `sudo deluser student sudo` |
| অ্যালাউড সাইট পুরো লোড হয় না | `sudo examctl test-site <url>` → যে ডোমেইন বলবে: `sudo examctl allow <domain>` |
| ইনস্টলে apt error | ইন্টারনেট চেক, `sudo apt update`, তারপর ইনস্টল কমান্ড আবার (দুইবার দিলে ক্ষতি নেই) |

**সব মুছে আগের অবস্থায় ফেরত** (আগে Student PC, তারপর Teacher PC):
```bash
sudo /usr/local/lib/examshield/examshield-install --uninstall
```

---

## অংশ G – সব কমান্ড এক জায়গায়

**TEACHER PC — একবার ইনস্টল:**
```bash
wget https://github.com/tawhid4244/examshield/raw/master/install/examshield-1.0.0.run
sudo apt update
sudo bash examshield-1.0.0.run --role server --mode lan --lab 504
```

**STUDENT PC — একবার ইনস্টল (কোনো ফাইল লাগে না):**
```bash
wget -nv -O- http://<server-ip>/examshield/join.sh | sudo bash -s <pairing-code>
```

**TEACHER PC — প্রতিটা পরীক্ষায়:**
| কমান্ড | কী করে |
|---|---|
| `sudo examctl discover` | পিসি খোঁজা |
| `sudo examctl check` | সব রেডি? |
| `sudo examctl start --lab 504 --allow-preset demo-portal` | পরীক্ষা শুরু |
| `sudo examctl status` | অবস্থা |
| `sudo examctl allow <site>` | চলাকালীন সাইট যোগ |
| `sudo examctl stop` | পরীক্ষা শেষ |
| `sudo examctl report` | রিপোর্ট |
| `sudo examctl sched-report` | CPU scheduling তুলনা |
| `sudo examshield` | মেনু |
| `sudo examctl pair-code` | কোড + Student PC র কমান্ড |
| `sudo examctl --help` | সব কমান্ডের সাহায্য |

পুরো প্রজেক্টের ব্যাখ্যা (কোন ফাইল কী করে, সব ফিচার, EP1–EP3): [`../PROJECT_GUIDE.md`](../PROJECT_GUIDE.md)

---
*ExamShield – CSE 324 Operating Systems Lab, Daffodil International University*
