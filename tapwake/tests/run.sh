#!/bin/bash
# The service against a pretend tablet: a made-up /sys and /dev, a private session bus, a stand-in PowerDevil
# usage: run.sh <binary> [how to start it, e.g. "qemu-aarch64-static -L root"]
set -u
BIN=$(realpath "$1"); RUNNER=${2:-}; D=$(dirname "$(realpath "$0")"); W=$(mktemp -d "$D/w.XXXXXX"); fails=0
ok() { echo "ok   $*"; }; bad() { echo "FAIL $*"; fails=$((fails + 1)); }
mk() {	# a tree with the device as event3
	R=$W/$1; mkdir -p $R/dev/input $R/sys/class/input/event0/device $R/sys/class/input/event3/device/device/power $R/sys/class/input/mouse0
	echo "STM FTS Touchscreen" > $R/sys/class/input/event0/device/name; : > $R/dev/input/event0
	echo "STM FTS Double Tap" > $R/sys/class/input/event3/device/name; mkfifo $R/dev/input/event3
	echo enabled > $R/sys/class/input/event3/device/device/power/wakeup; echo 7 > $R/sys/class/input/event3/device/device/power/wakeup_active_count
	echo 0 > $R/sys/class/input/event3/device/device/power/wakeup_count # stands still while the tablet is awake
}
export -f mk ok bad; export BIN RUNNER D W
dbus-run-session -- bash -c '
fails=0; ok() { echo "ok   $*"; }; bad() { echo "FAIL $*"; fails=$((fails + 1)); }
run() { TAPWAKE_ROOT=$R $RUNNER $BIN "$@"; }
bg() { TAPWAKE_ROOT=$R exec $RUNNER $BIN "$@" 9>&-; }	# in the background: the pid is the program itself
wait_for() { for i in $(seq 100); do grep -q "$1" "$2" 2> /dev/null && return 0; sleep 0.1; done; return 1; }
count() { [ -f $W/calls ] && grep -c wakeup $W/calls || echo 0; }
EV=1; KEY_WAKEUP=143; KEY_POWER=116

# --- check, nothing there
R=$W/empty; mkdir -p $R/sys/class/input $R/dev/input
o=$(run check); [ $? = 1 ] && grep -q "NO  kernel" <<< "$o" && grep -q TAPWAKE-NOT-READY <<< "$o" && ok "check without the device: says the kernel has no double tap" || bad "check without device: $o"

# --- check, all there
mk full; $D/fake_pd $W/calls > $W/pd.out & PD=$!; wait_for ready $W/pd.out || bad "stand-in PowerDevil did not start"
exec 9<> $R/dev/input/event3	# keep the pipe open so that reads block as on a real device
o=$(run check); rc=$?; [ $rc = 0 ] && [ "$(grep -c "^OK" <<< "$o")" = 4 ] && grep -q "seen since the start: 7" <<< "$o" && [ "$(tail -n1 <<< "$o")" = TAPWAKE-OK ] && ok "check with everything in place: 4 x OK, tap count, TAPWAKE-OK" || bad "check: rc $rc: $o"
[ "$(count)" = 0 ] && ok "check does not light the screen" || bad "check called wakeup"
echo disabled > $R/sys/class/input/event3/device/device/power/wakeup
o=$(run check); [ $? = 1 ] && grep -q "NO  switch" <<< "$o" && grep -q TAPWAKE-NOT-READY <<< "$o" && ok "check with the switch off: says so" || bad "check switch: $o"
echo enabled > $R/sys/class/input/event3/device/device/power/wakeup

# --- watch
bg watch 2> $W/log & SV=$!
wait_for "waiting for double taps" $W/log && ok "watch finds the device by its name" || bad "watch did not start: $(cat $W/log)"
python3 $D/press.py $R/dev/input/event3 $EV $KEY_WAKEUP 1 0 0 0 $EV $KEY_WAKEUP 0 0 0 0
wait_for "double tap 1: screen on" $W/log && [ "$(count)" = 1 ] && ok "one double tap: one call of wakeup, one log line" || bad "tap: calls $(count), log: $(cat $W/log)"
python3 $D/press.py $R/dev/input/event3 $EV $KEY_POWER 1 0 0 0 $EV $KEY_POWER 0 0 0 0 3 0 5 $EV $KEY_WAKEUP 2 0 0 0; sleep 0.5
[ "$(count)" = 1 ] && ok "other keys, other event types and key repeat: nothing" || bad "other events lit the screen: $(count)"
for i in 1 2 3 4 5; do python3 $D/press.py $R/dev/input/event3 $EV $KEY_WAKEUP 1 0 0 0 $EV $KEY_WAKEUP 0 0 0 0; done
wait_for "double tap 6: screen on" $W/log && [ "$(count)" = 6 ] && ok "five more: six calls in all" || bad "more taps: $(count)"

# --- PowerDevil away, then back
kill $PD; wait $PD 2> /dev/null
python3 $D/press.py $R/dev/input/event3 $EV $KEY_WAKEUP 1 0 0 0
wait_for "PowerDevil did not light the screen" $W/log && kill -0 $SV 2> /dev/null && ok "PowerDevil gone: logged, service stays" || bad "no PowerDevil: $(tail -n3 $W/log)"
$D/fake_pd $W/calls > $W/pd2.out 9>&- & PD=$!; wait_for ready $W/pd2.out
python3 $D/press.py $R/dev/input/event3 $EV $KEY_WAKEUP 1 0 0 0
wait_for "double tap 8: screen on" $W/log && [ "$(count)" = 7 ] && ok "PowerDevil back: works again without a restart" || bad "PowerDevil back: $(count) $(tail -n3 $W/log)"

# --- the device goes away and comes back as another event number
exec 9>&-; rm $R/dev/input/event3; rm -r $R/sys/class/input/event3
wait_for "went away" $W/log && kill -0 $SV 2> /dev/null && ok "device gone: noticed, service stays" || bad "device gone: $(tail -n3 $W/log)"
wait_for "this kernel has no double tap" $W/log && ok "says once that the device is missing" || bad "missing device not reported"
kill $SV; wait $SV 2> /dev/null
mkdir -p $R/sys/class/input/event9/device; echo "STM FTS Double Tap" > $R/sys/class/input/event9/device/name; mkfifo $R/dev/input/event9; exec 9<> $R/dev/input/event9
bg watch 2> $W/log2 & SV=$!
wait_for "waiting for double taps" $W/log2; python3 $D/press.py $R/dev/input/event9 $EV $KEY_WAKEUP 1 0 0 0
wait_for "double tap 1: screen on" $W/log2 && [ "$(count)" = 8 ] && ok "found again under another event number" || bad "event9: $(count) $(cat $W/log2)"
kill $SV; wait $SV 2> /dev/null

# --- not allowed to read (only meaningful when not root)
if [ "$(id -u)" != 0 ]; then chmod 000 $R/dev/input/event9; o=$(run check); grep -q "NO  access" <<< "$o" && ok "check without permission: says so" || bad "access: $o"; chmod 600 $R/dev/input/event9; fi

# --- a PowerDevil without the method
kill $PD; wait $PD 2> /dev/null; $D/fake_pd $W/calls old > $W/pd3.out 9>&- & PD=$!; wait_for ready $W/pd3.out
o=$(run check); [ $? = 1 ] && grep -q "NO  PowerDevil" <<< "$o" && ok "check with a PowerDevil that has no wakeup: says so" || bad "old PowerDevil: $o"
kill $PD; wait $PD 2> /dev/null
o=$(run check); [ $? = 1 ] && grep -q "NO  PowerDevil" <<< "$o" && ok "check without PowerDevil: says so" || bad "no PowerDevil check: $o"
exit $fails
'; fails=$?
rm -rf "$W"; [ $fails = 0 ] && echo ALL-OK || echo "$fails FAILED"; exit $fails
