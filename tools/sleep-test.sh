#!/bin/bash
# sleep-test.sh: test system sleep on the Galaxy Tab S7+ (SM-T970), one step at a time.
#
#   bash sleep-test.sh                  show the state, change nothing
#   bash sleep-test.sh result           show the result of the last test
#   sudo bash sleep-test.sh freezer     1. stop all programs for 5 s, no real sleep
#   sudo bash sleep-test.sh devices     2. also put every driver to sleep for 5 s
#   sudo bash sleep-test.sh platform    3. also the last stage of the drivers
#   sudo bash sleep-test.sh sleep [s]   4. real sleep, 20 s by default
#   sudo bash sleep-test.sh repeat n [s]   the same n times, stops at the first failure
#   sudo bash sleep-test.sh wake        5. sleep for 5 min, to be woken by hand
#   sudo bash sleep-test.sh system [s]  6. through systemd and the desktop, 180 s by default
#   sudo bash sleep-test.sh doubletap on|off   double tap to wake, until the next restart
#   sudo bash sleep-test.sh restore     undo what a test that crashed has left behind
#
# Every test sets the clock's alarm before it sleeps, and refuses to start without one.
# Steps 4 and 6 are only good if that alarm ended the sleep, and on time. Step 5 is only
# good if something else did, at least 15 s after the tablet went to sleep.
# With the charger plugged in it refuses too; --charger as the last word allows it.
# Only "system" touches the sleep targets: it unmasks two of them and masks them again,
# also at the next start if the tablet crashes. Hibernation is not part of this.

R=${SLEEP_TEST_ROOT:-}		# a pretend system, for testing this script
VAR=$R/var/lib/sleep-test
LOG=$VAR/last.log
P=$R/sys/power
HOOKS=$R/usr/lib/systemd/system-sleep
UNITS=$R/etc/systemd/system
GUARD=sleep-test-restore.service
UNIT=sleep-test-run.service
TARGETS="sleep.target suspend.target"
HOOKED=$R/run/sleep-test-hooked	# there while the sleep hooks' "post" is still to come

die() { echo "STOP: $*" >&2; exit 1; }
rd() { cat "$1" 2>/dev/null || echo "${2--}"; }
num() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]]; }
busy() { case $(systemctl is-active "$1") in active|activating|deactivating|reloading) ;; *) false ;; esac; }
# Can systemd still put the tablet to sleep? Masking does not stop what already runs
sleeping() {
	busy systemd-suspend.service ||
		systemctl list-jobs --no-legend 2>/dev/null | grep -qE 'systemd-suspend\.service|suspend\.target'
}
masked() { [ "$(readlink "$UNITS/$1")" = /dev/null ]; }

rtc() {
	local r
	for r in "$R"/sys/class/rtc/rtc*; do
		[ -e "$r/wakealarm" ] && { echo "$r"; return 0; }
	done
	return 1
}

touch_dev() {
	local d
	for d in "$R"/sys/bus/i2c/devices/*-0049; do
		[ -e "$d/power/wakeup" ] && { echo "$d"; return 0; }
	done
	return 1
}

on_charger() { [ "$(rd "$R/sys/class/power_supply/max77705-usbc/online" 0)" = 1 ]; }
battery() { rd "$R/sys/class/power_supply/max170xx_battery/$1" "$2"; }

stats() {
	local f
	for f in success fail last_failed_dev last_failed_step last_failed_errno; do
		[ -e "$P/suspend_stats/$f" ] &&
			echo "  $f: $(tr '\n' ' ' < "$P/suspend_stats/$f")"
	done
}

status() {
	local t d
	echo "kernel: $(uname -r)"
	echo "sleep modes: $(rd "$P/mem_sleep")"
	if [ -e "$P/pm_test" ]; then
		echo "pm_test: $(rd "$P/pm_test")"
	else
		echo "pm_test: not in this kernel, so steps 1 to 3 are not possible"
	fi
	echo "sleeps since the start:"
	stats
	for t in $TARGETS hibernate.target; do
		if masked "$t"; then echo "$t: masked (off)"; else echo "$t: not masked"; fi
	done
	{ [ -e "$UNITS/$GUARD" ] || [ -e "$HOOKED" ]; } && echo "NOTE: a test did not finish. Run: sudo bash $0 restore "
	if d=$(rtc); then
		echo "clock alarm: ${d##*/}, set: $([ -n "$(rd "$d/wakealarm" "")" ] && echo yes || echo no)"
	else
		echo "clock alarm: MISSING, no test is possible"
	fi
	echo "battery: $(battery capacity) %"
	echo "charger: $(on_charger && echo plugged in || echo not plugged in)"
	if d=$(touch_dev); then
		echo "double tap to wake: $(rd "$d/power/wakeup")"
	else
		echo "double tap to wake: not in this kernel"
	fi
	[ "$(id -u)" = 0 ] || echo "(with sudo it also counts the crash logs)"
	[ "$(id -u)" = 0 ] && echo "crash logs: $(find "$R/sys/fs/pstore" "$R/var/lib/systemd/pstore" -type f 2>/dev/null | wc -l)"
	echo "STATUS-DONE"
}

# --- from here on: root, in a systemd unit of its own ---

arm() {	# seconds
	local d now at left
	d=$(rtc) || die "the clock has no alarm"
	echo 0 > "$d/wakealarm" || die "cannot clear the alarm"
	echo "+$1" > "$d/wakealarm" || die "cannot set the alarm"
	at=$(rd "$d/wakealarm" 0)
	now=$(rd "$d/since_epoch" 0)
	left=$((${at:-0} - now))
	[ $left -ge $(($1 - 2)) ] && [ $left -le $(($1 + 2)) ] ||
		die "the alarm did not take (alarm '$at', clock '$now')"
	ARMED=$now
}

since_armed() { echo $(($(rd "$(rtc)/since_epoch" 0) - ARMED)); }

# Clear the alarm, but only once nothing can put the tablet to sleep any more
disarm() {	# seconds to wait for that
	local d i
	for ((i = 0; i < ${1:-0}; i++)); do
		sleeping || break
		sleep 1
	done
	if sleeping; then
		(arm 600)
		echo "systemd is still busy with a sleep. The alarm stays: it wakes the tablet in 10 min."
		return 1
	fi
	d=$(rtc) && echo 0 > "$d/wakealarm"
}

hooks() {	# pre or post, as systemd does
	local h
	[ "$1" = pre ] && : > "$HOOKED"
	for h in "$HOOKS"/*; do
		[ -x "$h" ] || continue
		"$h" "$1" suspend || echo "hook ${h##*/} $1 failed"
	done
	[ "$1" = post ] && rm -f "$HOOKED"
	return 0
}

wakeups() {	# event_count: wakeup_count stands still unless user space uses /sys/power/wakeup_count
	local w
	for w in "$R"/sys/class/wakeup/wakeup*; do
		[ -e "$w/event_count" ] && echo "$(rd "$w/name") $(rd "$w/event_count")"
	done | sort
}

woken_by() {	# call it at once after the sleep
	local irq list
	irq=$(rd "$P/pm_wakeup_irq" "")
	list=$(comm -13 <(echo "$W0") <(wakeups) | awk '{print $1}' | sort -u | tr '\n' ' ')
	[ -n "$irq" ] && echo "interrupt $irq ($(rd "$R/sys/kernel/irq/$irq/actions" "no name"))"
	echo "sources with events: ${list:-none}"
}

before() {	# name
	S0=$(rd "$P/suspend_stats/success" 0)
	F0=$(rd "$P/suspend_stats/fail" 0)
	W0=$(wakeups)
	T0=$(rd "$(rtc)/since_epoch" 0)
	C0=$(battery charge_counter 0)
	echo "sleep-test: $1 starts" > "$R/dev/kmsg"
}

# True if the kernel counted another sleep and no failure, and it ended as it should:
# "alarm": by the alarm and on time, "hand": before the alarm, "any": no matter
after() {	# name, seconds slept, seconds of the alarm, how
	local s f t c
	s=$(rd "$P/suspend_stats/success" 0)
	f=$(rd "$P/suspend_stats/fail" 0)
	t=$(($(rd "$(rtc)/since_epoch" 0) - T0))
	c=$((C0 - $(battery charge_counter 0)))
	c=${c#-}	# the gauge can count up or down
	echo "sleep-test: $1 is back" > "$R/dev/kmsg"
	echo "back after $2 s, the alarm was set to $3 s, battery used $((c / 1000)) mAh"
	[ $t -ge 300 ] && echo "average $((c * 36 / 10 / t)) mA"
	echo "woken by:"
	echo "$BY" | sed 's/^/  /'
	echo "kernel messages:"
	dmesg | awk -v m="sleep-test: $1 starts" 'index($0, m) { n = 0 } { l[n++] = $0 }
			END { for (i = 0; i < n; i++) print l[i] }' |
		grep -iE 'fail|error|timeout|timed out|stuck|crash|touch interrupt|direct charging|no standby' |
		tail -n 25 | sed 's/^/  /'
	if [ "$s" -le "$S0" ] || [ "$f" -ne "$F0" ]; then
		echo "NOT GOOD: the kernel did not sleep, or not without an error. Its own record:"
		stats
		return 1
	fi
	case $4 in
	alarm)
		if [ "$2" -lt $(($3 - 3)) ]; then
			echo "NOT GOOD: awake too early, after $2 s and not $3 s. See \"woken by\"."
			return 1
		elif [ "$2" -gt $(($3 + 15)) ]; then
			echo "NOT GOOD: awake too late, after $2 s and not $3 s. The alarm did not wake it."
			return 1
		fi ;;
	hand)
		if [ "$2" -ge $(($3 - 3)) ]; then
			echo "NOT GOOD: nothing you did woke it. It slept until the alarm."
			return 1
		elif [ "$2" -lt 15 ]; then
			echo "NOT GOOD: awake after only $2 s, before you were meant to wake it."
			return 1
		fi
		echo "It woke after $2 s. Check that this is when you woke it." ;;
	esac
}

# Mask the targets again. The guard unit does the same at the next start.
restore() {
	local t
	[ -e "$UNITS/$GUARD" ] || { echo "nothing to restore"; return 0; }
	for t in $(sed -n 's/^# masked: //p' "$UNITS/$GUARD"); do
		ln -sfn /dev/null "$UNITS/$t" || die "cannot mask $t again"
	done
	rm -f "${UNITS:?}/sysinit.target.wants/${GUARD:?}" "${UNITS:?}/${GUARD:?}"
	systemctl daemon-reload
	echo "sleep targets are masked again"
}

unmask() {
	local t list=
	for t in $TARGETS; do masked "$t" && list="$list $t"; done
	[ -n "$list" ] || return 0
	mkdir -p "$UNITS/sysinit.target.wants" || return 1
	{
		echo "# masked:$list"
		echo "[Unit]"
		echo "Description=Mask the sleep targets again after a sleep test that crashed"
		echo "DefaultDependencies=no"
		echo "After=local-fs.target"
		echo "[Service]"
		echo "Type=oneshot"
		for t in $list; do
			echo "ExecStart=/usr/bin/ln -sfn /dev/null /etc/systemd/system/$t"
		done
		echo "ExecStart=/usr/bin/rm -f /etc/systemd/system/sysinit.target.wants/$GUARD /etc/systemd/system/$GUARD"
		echo "ExecStart=/usr/bin/systemctl --no-block daemon-reload"
	} > "$UNITS/$GUARD" || return 1
	ln -sfn "../$GUARD" "$UNITS/sysinit.target.wants/$GUARD" && sync || return 1
	for t in $list; do rm -f "${UNITS:?}/${t:?}" || return 1; done
	systemctl daemon-reload
}

LEVEL=""
cleanup() {
	[ -e "$P/pm_test" ] && echo none > "$P/pm_test"
	[ -n "$LEVEL" ] && dmesg -n "$LEVEL"
	[ -e "$UNITS/$GUARD" ] && restore
	[ -e "$HOOKED" ] && hooks post
	disarm
}

go() {	# seconds, name, how it should end
	local rc=0 slept
	before "$2"
	hooks pre
	sync
	arm "$1"	# last, so that the hooks cannot use up its time
	echo freeze > "$P/state" || rc=1
	slept=$(since_armed)
	BY=$(woken_by)
	hooks post
	disarm
	after "$2" "$slept" "$1" "$3" && [ $rc = 0 ]
}

pmtest() {
	local rc
	grep -qw "$1" "$P/pm_test" 2>/dev/null ||
		die "this kernel has no pm_test, it needs CONFIG_PM_DEBUG"
	echo "$1" > "$P/pm_test" || die "pm_test does not take $1"
	go 120 "$1" any
	rc=$?
	echo none > "$P/pm_test"
	return $rc
}

through_systemd() {	# seconds
	local i rc slept
	before system
	arm "$1"
	unmask || die "cannot unmask the sleep targets"
	systemctl suspend --check-inhibitors=no || die "systemd refused to sleep"
	# sleep's clock stands still while the tablet sleeps: this is 90 s awake
	for ((i = 0; i < 90; i++)); do
		[ "$(rd "$P/suspend_stats/success" 0) $(rd "$P/suspend_stats/fail" 0)" != "$S0 $F0" ] && break
		sleep 1
	done
	slept=$(since_armed)
	BY=$(woken_by)
	# At once: the desktop may want to sleep again, and then without an alarm
	[ -e "$UNITS/$GUARD" ] && restore
	disarm 60
	rc=$?
	after system "$slept" "$1" alarm || rc=1
	echo "A dark screen after the alarm is normal in KDE. Press the power key once."
	return $rc
}

inside() {
	local step=$1 n rc=0
	shift
	trap cleanup EXIT
	trap 'exit 1' TERM INT HUP
	LEVEL=$(awk '{print $1}' "$R/proc/sys/kernel/printk" 2>/dev/null)
	dmesg -n 8	# so that a crash leaves its messages in pstore
	echo "test: $step $* on $(uname -r), $(date '+%F %T')"
	case $step in
	freezer|devices|platform) pmtest "$step" || rc=1 ;;
	sleep) go "$1" sleep alarm || rc=1 ;;
	wake) go 300 wake hand || rc=1 ;;
	repeat)
		for ((n = 1; n <= $1; n++)); do
			echo "--- $n of $1"
			go "$2" "repeat-$n" alarm || { rc=1; break; }
			sleep 10	# Wi-Fi and the sensors come back
		done ;;
	system) through_systemd "$1" || rc=1 ;;
	*) die "no such step" ;;
	esac
	trap - EXIT
	cleanup
	if [ $rc = 0 ]; then echo "RESULT: good"; else echo "RESULT: FAILED"; fi
	return $rc
}

finished() { grep -q '^RESULT:\|^STOP:' "$LOG"; }

result() {
	[ -e "$LOG" ] || die "no test has run yet"
	cat "$LOG"
	finished || echo "RESULT: none. The test still runs, or the tablet did not survive it."
	echo "RESULT-DONE"
}

launch() {
	local step=$1 self cap i charger=
	shift
	[ "${*: -1}" = --charger ] && { charger=1; set -- "${@:1:$#-1}"; }
	case $step in
	sleep)
		set -- "${1:-20}"
		num "$1" && [ "$1" -ge 10 ] || die "seconds: 10 or more" ;;
	system)
		set -- "${1:-180}"
		num "$1" && [ "$1" -ge 120 ] || die "seconds: 120 or more" ;;
	repeat)
		set -- "${1:-10}" "${2:-20}"
		num "$1" && num "$2" && [ "$2" -ge 10 ] ||
			die "repeat: how often, then seconds (10 or more)" ;;
	*) set -- ;;
	esac
	[ "$(id -u)" = 0 ] || die "this step needs sudo"
	grep -q s2idle "$P/mem_sleep" 2>/dev/null || die "this kernel has no s2idle"
	rtc > /dev/null || die "the clock has no alarm"
	busy "$UNIT" && die "a test is running"
	sleeping && die "systemd is busy with a sleep"
	{ [ -e "$UNITS/$GUARD" ] || [ -e "$HOOKED" ]; } && die "an earlier test did not finish. First run: sudo bash $0 restore "
	cap=$(battery capacity 0)
	num "$cap" && [ "$cap" -ge 30 ] || die "battery at $cap %, a test needs 30 or more"
	on_charger && [ -z "$charger" ] && die "unplug the charger first"
	mkdir -p "$VAR" || die "cannot write $VAR"
	[ -e "$LOG" ] && mv "$LOG" "$VAR/before.log"
	: > "$LOG"
	self=$(readlink -f "$0")
	# A unit of its own: ssh may drop, and systemd freezes the user's programs for sleep
	systemd-run -q --collect --unit="$UNIT" \
		-p "StandardOutput=append:$LOG" -p "StandardError=append:$LOG" \
		-p "ExecStopPost=-/bin/bash $self --cleanup" \
		/bin/bash "$self" --inside "$step" "$@" || die "cannot start the test"
	echo "The test runs. The connection can stop for a while."
	echo "If it does not come back, connect again and run: bash $0 result "
	until finished; do
		sleep 1
		busy "$UNIT" || break
	done
	# It still cleans up. Not for ever, a part of it can hang
	for ((i = 0; i < 20; i++)); do
		busy "$UNIT" || break
		sleep 1
	done
	result
	grep -q '^RESULT: good' "$LOG"
}

doubletap() {
	local d w
	case $1 in
	on) w=enabled ;;
	off) w=disabled ;;
	*) die "write doubletap on, or doubletap off" ;;
	esac
	d=$(touch_dev) || die "this kernel has no double tap to wake"
	echo $w > "$d/power/wakeup" || die "this step needs sudo"
	echo "double tap to wake: $(rd "$d/power/wakeup") (until the next restart)"
}

case ${1:-status} in
status) status ;;
result) result ;;
freezer|devices|platform|sleep|repeat|wake|system) launch "$@" ;;
doubletap) doubletap "$2" ;;
restore)
	[ "$(id -u)" = 0 ] || die "this step needs sudo"
	busy "$UNIT" && die "a test is running"
	restore
	[ -e "$HOOKED" ] && { hooks post; echo "Wi-Fi, Bluetooth and the sensors are started again"; }
	disarm
	echo "RESTORE-DONE" ;;
--inside) shift; inside "$@" ;;
--cleanup)	# also runs if the test was killed
	[ -e "$P/pm_test" ] && echo none > "$P/pm_test"
	[ -e "$UNITS/$GUARD" ] && restore
	[ -e "$HOOKED" ] && { echo "the test was killed, starting Wi-Fi and Bluetooth again"; hooks post; }
	disarm
	exit 0 ;;
*) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
