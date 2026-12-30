#!/bin/bash
# gts7xl storage stall recorder. Run as root, best over ssh so the log leaves the tablet:
#   bash ufs-watch.sh [seconds, default 600] [MB to write, default 0 = write nothing]
#   sudo KICK=1 bash ufs-watch.sh ...: after 3 minutes of stall, ask the UFS driver for
#   one host reset, which also prints its registers (KICK must stand after sudo)
# After start-up it needs no storage: bash builtins plus RAM copies of bash,
# dmesg, tail and dd that are already running. No UFS query is sent once the
# line "LIVE" is printed. The log is also in /dev/shm/ufsw/log.
P=${P:-/proc} S=${S:-/sys} R=/dev/shm/ufsw
DUR=${1:-600} MB=${2:-0} KICK=${KICK:-0} DISK=${DISK:-sda} OUT=${OUT:-/var/tmp/ufsw.bin}
(( EUID == 0 )) || { echo "run this as root"; exit 1; }
export LC_ALL=C

# --- stage 1: copy the tools to RAM and restart from there
if [[ -z $UFSW_RAM ]]; then
	if [[ -s $R/log ]]; then
		{ read -r l <$R/pid; } 2>/dev/null && kill -0 "$l" 2>/dev/null && { echo "already running, log: $R/log"; exit 1; }
		mv $R/log /dev/shm/ufsw-log.$EPOCHSECONDS; echo "the log of the last run is now $(ls -t /dev/shm/ufsw-log.* | head -n1)"
	fi
	rm -rf /dev/shm/ufsw; mkdir -p $R/bin $R/lib || exit 1
	cp "$0" $R/run.sh || exit 1
	for p in bash dmesg tail dd; do
		b=$(type -P $p) && cp -L "$b" $R/bin/$p || { echo "cannot copy $p"; exit 1; }
		while read -r line; do
			for w in $line; do
				[[ $w == /* ]] || continue
				case $w in *ld-linux*) cp -L "$w" $R/ld.so;; *) cp -L "$w" $R/lib/;; esac
			done
		done < <(ldd "$b")
	done
	[[ -d $S/kernel/debug/clk ]] || mount -t debugfs none $S/kernel/debug
	# The log leaves through sshd, sudo and maybe Tailscale. Lock the files they run
	# from into memory, so a stalled disk cannot stop them. Ends with this script.
	pids=$(pidof sshd tailscaled NetworkManager wpa_supplicant iwd systemd-resolved 2>/dev/null); p=$$
	while (( p > 1 )); do pids+=" $p"; read -r _ p < <(grep '^PPid:' /proc/$p/status) || break; done
	held="no answer"
	read -rt 20 held < <(exec python3 -c '
import os, sys
try: import ctypes
except Exception as e: print("no ctypes:", e); sys.exit(1)
c = ctypes.CDLL(None, use_errno=True)
c.prctl(1, 9)                                   # end together with the script
c.mmap.restype = ctypes.c_void_p
c.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
c.mlock.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
files = set()
for pid in sys.argv[1:]:
    try:
        for l in open("/proc/%s/maps" % pid):
            f = l.rstrip("\n").split(None, 5)
            if len(f) == 6 and f[5].startswith("/") and "x" in f[1]: files.add(f[5])
    except OSError: pass
n = mb = 0
for f in files:
    try: fd = os.open(f, os.O_RDONLY); size = os.fstat(fd).st_size
    except OSError: continue
    a = c.mmap(None, size, 1, 1, fd, 0) if size else None
    if a and a != ctypes.c_void_p(-1).value and c.mlock(a, size) == 0: n += 1; mb += size / 1048576
    os.close(fd)
print("connection %s in memory: %d of %d files, %d MB" % ("held" if n else "NOT held", n, len(files), mb), flush=True)
z = os.open("/dev/null", os.O_RDWR); [os.dup2(z, i) for i in (0, 1, 2)]
import signal; signal.pause()' $pids 2>&1)
	echo "$held"
	if [[ $held != "connection held"* ]] && (( MB )); then
		echo "STOPPED before the write: the connection could not be held in memory. Nothing was written"; exit 1
	fi
	export UFSW_RAM=1 KICK DISK OUT P S
	exec $R/ld.so --library-path $R/lib $R/bin/bash $R/run.sh "$DUR" "$MB"
fi

# --- stage 2: everything from RAM
start(){ $R/ld.so --library-path $R/lib $R/bin/"$@" & }
cd / || exit 1
echo $$ >$R/pid
exec 3>&1 </dev/null >$R/log 2>&1
exec 9<> <(:)
exec 7>/dev/null; [[ -c /dev/pmsg0 && $P == /proc ]] && exec 7>/dev/pmsg0
trap '' HUP PIPE
start tail -n +1 -f $R/log >&3; TAILP=$!
exec 3>&-        # nothing that later hangs may hold the ssh pipe open
DMESGP=0; DDP=0
# gts7xl-hw sets console level 1, which also keeps messages out of ramoops
start dmesg -n 8
# in the background: on a stalled disk both hang, and then only they do
clean(){ (( DDP )) || return; kill $DDP 2>/dev/null; ( rm -f "$OUT" ) & }
trap 'clean; start dmesg -n 1; nap 2; kill $DMESGP $TAILP 2>/dev/null' EXIT
trap 'echo "stopped by hand"; exit 130' INT TERM

DBG=$S/kernel/debug
SD=$(cd -P $S/block/$DISK/device && pwd -P)       # .../1d84000.ufshc/host0/target0:0:0/0:0:0:0
HOST=${SD%/target*}; UFS=${HOST%/host*}; SHOST=$HOST/scsi_host/${HOST##*/}

nap(){ read -rt "$1" -u 9 _; }
out(){ printf '%s\n' "$*"; printf '%s\n' "$*" >&7; }
get(){ local v=; { read -r v <"$1"; } 2>/dev/null; printf -v "$2" %s "${v:-?}"; }
# mapfile, not "while read": read seeks back after every line, and each seek
# makes the kernel regenerate a /proc or debugfs file
show(){ local a; { mapfile -t a <"$1"; } 2>/dev/null; (( ${#a[@]} )) || return 0
	if (( ${#a[@]} == 1 )); then echo "$1=${a[0]}"; else echo "## $1"; printf '%s\n' "${a[@]}"; fi; }
showm(){ local a l; { mapfile -t a <"$1"; } 2>/dev/null; echo "## $1 ($2)"
	for l in "${a[@]}"; do [[ $l =~ $2 ]] && echo "$l"; done; return 0; }
tailf(){ local a n; { mapfile -t a <"$1"; } 2>/dev/null; n=$(( ${#a[@]} > $2 ? ${#a[@]} - $2 : 0 ))
	echo "## last lines of $1"; printf '%s\n' "${a[@]:n}"; }

sample(){
	local a l f k v x
	{ mapfile -t a <$P/diskstats; } 2>/dev/null
	for l in "${a[@]}"; do f=($l); [[ ${f[2]} == "$DISK" ]] && break; done
	io=$(( f[3] + f[7] + ${f[14]:-0} + ${f[18]:-0} )) mbw=$(( f[9] / 2048 )) rq=${f[11]}
	x=; { read -r x v <$S/block/$DISK/inflight; } 2>/dev/null; drv="${x:-?}/${v:-?}"
	get $SD/device_busy busy; get $SD/iotmo_cnt tmo; get $SHOST/state hst; get $SD/state sdst
	for f in $UFS/devfreq/*/target_freq; do get $f clk; done
	{ mapfile -t a <$P/meminfo; } 2>/dev/null; free=0 dirty=0 wb=0 cma=0
	for l in "${a[@]}"; do read -r k v _ <<<"$l"; case $k in
		MemFree:) free=$((v/1024));; CmaFree:) cma=$((v/1024));; Dirty:) dirty=$((v/1024));; Writeback:) wb=$((v/1024));; esac; done
	{ mapfile -t a <$P/vmstat; } 2>/dev/null; rk=0 rd=0
	for l in "${a[@]}"; do case $l in "pgscan_kswapd "*) rk=${l#* };; "pgscan_direct "*) rd=${l#* };; esac; done
	{ mapfile -t a <$P/interrupts; } 2>/dev/null; irq=0
	for l in "${a[@]}"; do [[ $l == *ufshcd* ]] || continue
		for x in ${l#*:}; do [[ $x == +([0-9]) ]] || break; irq=$((irq+x)); done; done
	get $S/kernel/oops_count oops; get $P/sys/kernel/tainted taint
	psi=; { read -r _ psi _ <$P/pressure/io; } 2>/dev/null
}
shopt -s extglob

dtasks(){ local d l s n a
	for d in $P/[0-9]*/task/[0-9]*; do
		{ read -r l <$d/stat; } 2>/dev/null || continue
		s=${l##*) }; s=${s:0:1}; get $d/comm n
		[[ $s == D || $n == @(kswapd*|scsi_eh*|jbd2*|kcompactd*) || ${d##*/} == $DDP ]] || continue
		a=(); { mapfile -t a <$d/stack; } 2>/dev/null
		a=("${a[@]#\[<0>\] }"); echo "TASK $s ${d##*/} $n: ${a[*]}"
	done; }

fast(){ local f
	echo "=== $1 fast"
	for f in $SHOST/state $SD/{state,device_busy,device_blocked,iorequest_cnt,iodone_cnt,ioerr_cnt,iotmo_cnt,queue_depth,timeout} \
		$S/block/$DISK/inflight $HOST/target*/*/power/{runtime_status,control} $UFS/power/{runtime_status,runtime_usage} \
		$UFS/{clkgate_enable,clkscale_enable,wb_on,rpm_lvl,spm_lvl} $UFS/power_info/* $UFS/devfreq/*/{target_freq,governor} \
		$DBG/block/$DISK/{state,pm_only,requeue_list} $DBG/block/$DISK/hctx*/{state,dispatch,dispatch_busy,active} \
		$DBG/block/$DISK/sched/* $DBG/ufshcd/*/{stats,saved_err,saved_uic_err} $P/meminfo $P/pressure/{io,memory,cpu} \
		$DBG/bdi/8:0/stats; do [[ -f $f ]] && show $f; done
	showm $P/interrupts ufshcd; showm $P/vmstat '^(nr_dirty|nr_writeback|pgscan|pgsteal|allocstall|oom|compact_stall|nr_free)'
	dtasks; echo "=== $1 fast end"; }
# each of these takes a kernel lock, so each gets its own process: a "begin"
# without an "end" means that lock is held by something stuck
slow(){ ( echo "=== $1 begin $2"; if [[ $3 ]]; then showm "$2" "$3"; else show "$2"; fi; echo "=== $1 end $2" ) & }
dump(){ local f c
	( fast "$1" ) &
	( echo "UFSW $1 sysrq $2" >/dev/kmsg; nap 2
	  for (( c=0; c<${#2}; c++ )); do echo "${2:c:1}" >$P/sysrq-trigger; nap 1; done ) &
	for f in $DBG/block/$DISK/hctx*/{busy,tags,tags_bitmap,sched_tags,sched_tags_bitmap}; do [[ -f $f ]] && slow "$1" $f; done
	slow "$1" $DBG/regulator/regulator_summary
	slow "$1" $DBG/pm_genpd/pm_genpd_summary
	slow "$1" $DBG/interconnect/interconnect_summary 'ufs|ebi|llcc'
	for f in $UFS/devfreq/*/cur_freq; do slow "$1" $f; done; }

echo "===== SNAPSHOT ====="
show $P/version
H=$P/device-tree/reserved-memory/adsp-rpc-remote-heap
if [[ -e $H/no-map ]]; then echo "heap=no-map (fixed)"; elif [[ -e $H/reusable ]]; then echo "heap=reusable (bug)"; else echo "heap=?"; fi
echo "bash $BASH_VERSION, ufs=$UFS disk=$SD"
for f in $S/module/ramoops/parameters/* $P/sys/vm/{dirty_*,min_free_kbytes,swappiness} $P/swaps \
	$S/block/$DISK/queue/{scheduler,nr_requests,max_sectors_kb,write_cache,io_timeout,wbt_lat_usec} \
	$SD/{vendor,model,rev} $UFS/{auto_hibern8,clkgate_delay_ms} $UFS/capabilities/* $UFS/ufshci_capabilities/*; do
	[[ -f $f ]] && show $f; done
# the only reads that send UFS queries, all before the test
for f in $UFS/health_descriptor/* $UFS/device_descriptor/specification_version $UFS/flags/bkops_enable \
	$UFS/attributes/{bkops_status,exception_event_control,exception_event_status}; do [[ -f $f ]] && show $f; done
for z in $S/class/thermal/thermal_zone*; do [[ -d $z ]] || continue; get $z/type t; get $z/temp c; echo "thermal $t=$c"; done
for f in $S/fs/pstore/* /var/lib/systemd/pstore/* /var/lib/systemd/pstore/*/*; do [[ -f $f ]] && tailf $f 80; done
fast before
# the same reads as during a stall, so a problem with one shows up in the rehearsal
slow before $DBG/regulator/regulator_summary
slow before $DBG/pm_genpd/pm_genpd_summary
slow before $DBG/interconnect/interconnect_summary 'ufs|ebi|llcc'
nap 2
echo "===== KERNEL LOG so far, then live ====="
start dmesg -w; DMESGP=$!
nap 3
echo "===== LIVE: io=completed requests rq=waiting in block layer drv=read/write in UFS driver tmo=timeouts ====="
sample; last=$io; lastt=$EPOCHSECONDS; stage=0 stalled=0 nst=0 oops0=$oops n=0 low=$free ddend=0 end=$(( EPOCHSECONDS + DUR )) hard=$(( EPOCHSECONDS + DUR + 600 ))
at=(8 45 150) keys=(wlm w tw)
while (( EPOCHSECONDS < end )); do
	sample; now=$EPOCHSECONDS
	out "S $now io=$io mb=$mbw rq=$rq drv=$drv busy=$busy tmo=$tmo host=$hst disk=$sdst clk=$clk irq=$irq dirty=$dirty wb=$wb free=$free cma=$cma scan=$rk/$rd oops=$oops taint=$taint io_$psi"
	(( free < low )) && low=$free
	(( ++n == 5 && MB > 0 )) && { out "starting dd, $MB MB to $OUT"; start dd if=/dev/zero of="$OUT" bs=4M count=$((MB/4)) conv=fsync; DDP=$!; out "dd is process $DDP (named ld.so, like all tools of this recorder)"; }
	(( n == 5 && MB == 0 )) && dump rehearsal wlm   # try every part of a dump once
	ddrun=0; (( DDP )) && kill -0 $DDP 2>/dev/null && ddrun=1
	# during the write only written data counts: small reads may still get through
	prog=$io; (( ddrun )) && prog=w$mbw
	if [[ $prog != "$last" ]]; then
		(( stalled )) && { out "RESUMED after $(( now - lastt )) s"; stalled=0; }
		last=$prog lastt=$now stage=0
	elif (( rq == 0 && wb == 0 && ddrun == 0 )); then lastt=$now
	elif (( stage < 3 && now - lastt >= at[stage] )); then
		(( stage == 0 )) && { stalled=1; (( nst++ )); (( end < now + 260 )) && end=$(( now + 260 )); (( end > hard )) && end=$hard; out "STALL: no progress for $(( now - lastt )) s. Leave it alone for 4 minutes."; }
		(( nst <= 3 || stage > 0 )) && dump "t+${at[stage]}" ${keys[stage]}; stage=$(( stage + 1 ))
	elif (( stage == 3 && now - lastt >= 180 )); then
		stage=4
		if (( KICK )); then out "KICK: asking for a UFS host reset"
			( for f in $DBG/ufshcd/*/saved_err; do echo 0x10000 >$f; done ) &
		fi
	fi
	# the write is finished and nothing is waiting: 5 more seconds, then stop
	(( DDP && !ddrun && !stalled && !ddend && rq == 0 && wb == 0 )) && { ddend=1; end=$(( now + 5 )); }
	nap 1
done
out "lowest free memory: $low MB, kernel errors: oops=$oops taint=$taint"
oops=$((oops-oops0))
if (( stalled )); then out "===== CAPTURE COMPLETE, storage still stalled ====="
elif [[ $sdst != @(running|\?) ]]; then out "===== CAPTURE COMPLETE, the kernel gave up on the disk ($sdst) ====="
elif (( ! DDP )); then out "===== DONE, storage works ====="
elif kill -0 $DDP 2>/dev/null; then out "===== TIME IS UP, the write is still running, it stalled $nst times ====="
elif ! wait $DDP; then out "===== WRITE FAILED with an error, stalled $nst times, new kernel errors $oops ====="
elif (( nst || oops )); then out "===== NOT PASSED: $MB MB were written, but it stalled $nst times, new kernel errors $oops ====="
else out "===== WRITE-TEST-PASSED, $MB MB, no stall ====="; fi
