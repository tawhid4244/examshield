#!/usr/bin/env bash
# =============================================================================
# server/scheduler.sh - CPU-scheduling algorithms applied to ExamShield's jobs.
# (Course topics: FCFS, SJF, Round Robin scheduling - CSE 324 weeks 6 and 8)
#
# The idea:
#   - every per-PC job of examctl (one SSH call to one lab PC) = a PROCESS
#   - its run time, measured last time                       = its BURST TIME
#   - the MAX_PARALLEL slots of the parallel engine            = the CPUs
# The real engine (common/lib.sh, sched_order) starts jobs in SJF or FCFS order.
# This file CALCULATES waiting and turnaround times, so we can compare the
# algorithms on real measured data ("examctl sched-report").
#
# Input of every function: lines "name burst_ms", all jobs arrive at time 0.
# Output: lines "name burst waiting turnaround" (all in ms).
# This file is sourced by examctl.
# =============================================================================

# sched_fcfs <"name burst" lines...> : First Come First Served (in the given order).
sched_fcfs() {
  local line name burst clock=0
  for line in "$@"; do
    read -r name burst <<<"$line"
    # waiting time = time when the job starts; turnaround = time when it ends
    printf '%s %s %s %s\n' "$name" "$burst" "$clock" "$(( clock + burst ))"
    clock=$(( clock + burst ))
  done
}

# sort_by_burst <lines...> : shortest burst first (stable: ties keep the given order).
sort_by_burst() {
  printf '%s\n' "$@" | sort -s -n -k2,2
}

# sched_sjf <lines...> : Shortest Job First (non-preemptive) = FCFS on the sorted list.
sched_sjf() {
  local -a sorted
  mapfile -t sorted < <(sort_by_burst "$@")
  sched_fcfs "${sorted[@]}"
}

# sched_rr <quantum-ms> <lines...> : Round Robin. Each job runs at most one quantum,
# then goes to the back of the queue, until its burst is finished.
sched_rr() {
  local quantum="$1" i n done_count=0 clock=0 run
  shift
  local -a names=() bursts=() left=() finish=()
  (( quantum > 0 )) || quantum=1
  for i in "$@"; do
    read -r n run <<<"$i"
    names+=("$n")
    bursts+=("$run")
    left+=("$run")
    finish+=(0)
    # a job with burst 0 is finished at once
    if (( run == 0 )); then done_count=$(( done_count + 1 )); fi
  done
  n=${#names[@]}
  while (( done_count < n )); do
    for (( i = 0; i < n; i++ )); do
      (( left[i] > 0 )) || continue
      # run one quantum (or less, if the job needs less)
      run=$(( left[i] < quantum ? left[i] : quantum ))
      clock=$(( clock + run ))
      left[i]=$(( left[i] - run ))
      if (( left[i] == 0 )); then
        finish[i]=$clock
        done_count=$(( done_count + 1 ))
      fi
    done
  done
  for (( i = 0; i < n; i++ )); do
    printf '%s %s %s %s\n' "${names[i]}" "${bursts[i]}" "$(( finish[i] - bursts[i] ))" "${finish[i]}"
  done
}

# sched_slots <slots> <lines...> : the REAL engine - jobs start in the given order,
# each on the slot (CPU) that becomes free first.
sched_slots() {
  local slots="$1" line name burst i best
  shift
  local -a free=()
  for (( i = 0; i < slots; i++ )); do free+=(0); done
  for line in "$@"; do
    read -r name burst <<<"$line"
    # find the slot that is free first
    best=0
    for (( i = 1; i < slots; i++ )); do
      (( free[i] < free[best] )) && best=$i
    done
    printf '%s %s %s %s\n' "$name" "$burst" "${free[best]}" "$(( free[best] + burst ))"
    free[best]=$(( free[best] + burst ))
  done
}

# sched_summary : read "name burst waiting turnaround" lines on stdin and print
# "avg_waiting avg_turnaround total_time" in seconds (2 decimals).
sched_summary() {
  awk '{ w += $3; t += $4; if ($4 > m) m = $4; n++ }
       END { if (n == 0) n = 1; printf "%.2f %.2f %.2f\n", w / n / 1000, t / n / 1000, m / 1000 }'
}

# sched_report <slots> <quantum-ms> <"name burst" lines...> : the comparison table.
sched_report() {
  local slots="$1" quantum="$2" fw ft fm sw st sm rw rt rm
  shift 2
  read -r fw ft fm < <(sched_fcfs "$@" | sched_summary)
  read -r sw st sm < <(sched_sjf "$@" | sched_summary)
  read -r rw rt rm < <(sched_rr "$quantum" "$@" | sched_summary)
  echo "1) Textbook view: one CPU, all ${#} jobs arrive at time 0"
  printf '   %-22s %13s %16s\n' "Algorithm" "Avg waiting" "Avg turnaround"
  printf '   %-22s %12ss %15ss\n' "FCFS" "$fw" "$ft"
  printf '   %-22s %12ss %15ss\n' "SJF (non-preemptive)" "$sw" "$st"
  printf '   %-22s %12ss %15ss\n' "Round Robin (q=${quantum}ms)" "$rw" "$rt"
  echo ""
  local -a sorted
  mapfile -t sorted < <(sort_by_burst "$@")
  read -r fw ft fm < <(sched_slots "$slots" "$@" | sched_summary)
  read -r sw st sm < <(sched_slots "$slots" "${sorted[@]}" | sched_summary)
  echo "2) Real ExamShield engine: $slots slots (MAX_PARALLEL), no preemption (an SSH call cannot be paused)"
  printf '   %-22s %13s %16s %12s\n' "Order" "Avg waiting" "Avg turnaround" "Total time"
  printf '   %-22s %12ss %15ss %11ss\n' "FCFS (by name)" "$fw" "$ft" "$fm"
  printf '   %-22s %12ss %15ss %11ss\n' "SJF (shortest first)" "$sw" "$st" "$sm"
}
