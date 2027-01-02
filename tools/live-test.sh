#!/bin/bash
# Tests Total Mayhem on a real, empty TF2 server and keeps the log. .github/workflows/live-test.yml runs it as root
# on a throwaway GitHub-hosted runner.
#
#   live-test.sh <map> <second map> <bots> <out dir> <times faster than real time> <0 or 1: play a round too>
#
# It passes when the plugin loads, every check of tools/mayhemtest.sp is ok, the server is still there and SourceMod
# logged no error. With a round the bots also play one to its end, and after a map change players
# keep killing.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && $(id -u) == 0 && ! -e /srv/tf2 ]] || { echo "only as root on a fresh GitHub-hosted runner"; exit 2; }
MAP=$1 NEXT=$2 BOTS=$3 OUT=$4 SPEED=$5 ROUND=$6
[[ $MAP$NEXT =~ ^[A-Za-z0-9_-]+$ && $BOTS =~ ^[0-9]+$ && $SPEED =~ ^[1-4]$ && $ROUND =~ ^[01]$ ]] || { echo "bad input"; exit 2; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PLUGIN=totalmayhem TEST=mayhemtest
T=/srv/tf2 SRV=/srv/tf2/server TF=/srv/tf2/server/tf
SM=$TF/addons/sourcemod
FIFO=/run/console LOG=/var/log/srcds.log
say() { echo; echo "=== $*"; }
smlog() { cat $SM/logs/L*.log 2>/dev/null | tr -d '\r' || true; }
errors() { cat $SM/logs/errors_*.log 2>/dev/null | tr -d '\r' || true; }
tests() { smlog | grep -F "[$TEST.smx]" | sed "s/.*\[$TEST.smx\] //" || true; }
keep() { mkdir -p "$OUT"; cp $LOG "$OUT/console.log" 2>/dev/null || true; smlog >"$OUT/sourcemod.log"; errors >"$OUT/errors.log"; cp $TF/cfg/sourcemod/$PLUGIN.cfg "$OUT/" 2>/dev/null || true; chmod -R a+rX "$OUT"; }
die() { echo "FAILED: $*"; echo "**Failed**: $*" >>"$GITHUB_STEP_SUMMARY"; tests | tail -n 60; errors | tail -n 20; tail -n 30 $LOG 2>/dev/null || true; keep; exit 1; }
as_tf2() { runuser -u tf2 -- env HOME=$T "$@"; }
get() { # url, sha256, file
	curl -fsSL --retry 3 -o "$3" "$1"
	echo "$2  $3" | sha256sum -c --quiet || { echo "$1 is not the pinned file"; exit 1; }
}

say "SourceMod and this plugin"
get https://mms.alliedmods.net/mmsdrop/2.0/mmsource-2.0.0-git1286-linux.tar.gz 3813528baf8de57a9ff9417785c788c54ba0d56e10d2a9712a447bee2b53a05a /tmp/mm.tar.gz
get https://sm.alliedmods.net/smdrop/1.12/sourcemod-1.12.0-git7265-linux.tar.gz 10e91e2baf0417eb8ee1d2a378f2fc7e4375741fb823773f89f80ce85b277e49 /tmp/sm.tar.gz
# TF2 Attributes, which the plugin needs
get https://github.com/FlaminSarge/tf2attributes/releases/download/v1.7.5.1/tf2attributes.smx 4f0ceeaf8318c493a7430c3f8c707f5b98d6dfe931c3734262d1b2ffb88d1b4d /tmp/tf2attributes.smx
get https://github.com/FlaminSarge/tf2attributes/releases/download/v1.7.5.1/tf2.attributes.txt be6c3c62b2bda83da2c33ecde00a111572591d3386fe51e59c7f2283078dda22 /tmp/tf2.attributes.txt
# Compiled before the game is there, so a mistake shows after seconds
mkdir -p /tmp/sm /tmp/smx
tar -xzf /tmp/sm.tar.gz -C /tmp/sm addons/sourcemod/scripting
SPCOMP=/tmp/sm/addons/sourcemod/scripting/spcomp64
chmod +x $SPCOMP
$SPCOMP "$ROOT/scripting/$PLUGIN.sp" -i/tmp/sm/addons/sourcemod/scripting/include -i"$ROOT/scripting/include" -o/tmp/smx/$PLUGIN.smx -E || die "the plugin does not compile"
$SPCOMP "$ROOT/tools/$TEST.sp" -i/tmp/sm/addons/sourcemod/scripting/include -i"$ROOT/scripting/include" -o/tmp/smx/$TEST.smx -E || die "the test does not compile"

say "packages and TF2 (app 232250)"
export DEBIAN_FRONTEND=noninteractive
rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL	# room for the game
dpkg --add-architecture i386
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 update -qq
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 install -y -qq lib32gcc-s1 lib32stdc++6 libcurl4-gnutls-dev:i386 libtinfo5:i386 libncurses5:i386 libsdl2-2.0-0:i386 >/dev/null
useradd -m -d $T -s /bin/bash tf2
as_tf2 mkdir -p $T/steamcmd $T/.steam/sdk32
curl -fsSL --retry 3 https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz | as_tf2 tar -xz -C $T/steamcmd
for _ in 1 2 3; do
	as_tf2 $T/steamcmd/steamcmd.sh +force_install_dir $SRV +login anonymous +app_update 232250 +quit >/tmp/steamcmd.log 2>&1 && [[ -f $TF/steam.inf ]] && break
	sleep 15
done
[[ -f $TF/steam.inf ]] || { tail -n 30 /tmp/steamcmd.log; die "no TF2"; }
as_tf2 ln -sf $T/steamcmd/linux32/steamclient.so $T/.steam/sdk32/steamclient.so
grep PatchVersion $TF/steam.inf
tar -xzf /tmp/mm.tar.gz -C $TF
tar -xzf /tmp/sm.tar.gz -C $TF
cp /tmp/smx/*.smx $SM/plugins/
cp /tmp/tf2attributes.smx $SM/plugins/
cp /tmp/tf2.attributes.txt $SM/gamedata/
rm -f $SM/plugins/{nextmap,randomcycle,rockthevote,nominations,mapchooser}.smx
mkdir -p $SM/logs $TF/cfg/sourcemod
chown -R tf2:tf2 $TF/addons $TF/cfg
printf '%s\n' 'hostname "plugin test"' 'sv_lan 1' 'mp_timelimit 0' 'mp_winlimit 0' 'mp_maxrounds 0' \
	'tf_allow_server_hibernation 0' 'log on' 'sv_logecho 1' 'sv_logfile 0' "tf_bot_quota $BOTS" 'tf_bot_quota_mode normal' \
	'tf_bot_join_after_player 0' 'mp_autoteambalance 0' 'mp_teams_unbalance_limit 0' >$TF/cfg/server.cfg

mkfifo $FIFO; : >$LOG
exec 9<>$FIFO
send() { echo "$1" >&9; }
await() { # seconds, what, pattern in the log of the test
	local end=$((SECONDS + $1))
	until tests | grep -qE "$3"; do
		pgrep -x srcds_linux >/dev/null || ((end - SECONDS > $1 - 20)) || die "the server crashed ($2)"
		((SECONDS < end)) || die "$2: not in time"
		sleep 3
	done
}
# The game adds no bots while nobody at all is on, so the first one goes in by hand
first_bot() { sleep 10; send 'tf_bot_add 1 heavyweapons blue noquota "Stand-in"'; }

say "the checks, on $MAP with $BOTS bots"
cd $SRV
# script gives the server a terminal, so its output reaches the log at once
setsid script -qfc "setpriv --reuid=tf2 --regid=tf2 --init-groups env HOME=$T LD_LIBRARY_PATH=.:bin ./srcds_linux -game tf -console -norestart -insecure -nohltv -port 27015 +ip 0.0.0.0 +sv_lan 1 +maxplayers 32 +map $MAP" /dev/null <$FIFO >>$LOG 2>&1 &
end=$((SECONDS + 240))
until smlog | grep -qiE 'log file (session )?started'; do ((SECONDS < end)) || die "the server did not start"; sleep 2; done
first_bot
await 300 "checks" '^Tests done: '
tests | grep -E '^Test'

if [[ $ROUND == 1 ]]; then
	say "a round of the bots, $SPEED times as fast"
	((SPEED == 1)) || { send "sv_cheats 1"; send "host_timescale $SPEED"; }
	await 1200 "a round" '^Round won by (RED|BLU)'

	say "a map change to $NEXT"
	send "changelevel $NEXT"
	sleep 15; first_bot
	await 400 "play on $NEXT" "^Play: $NEXT, ([5-9]|[0-9]{2,}) kills, [0-9]+ of"
fi
send "sm plugins info $PLUGIN"
send "sm plugins unload $PLUGIN"
send status; sleep 5
pgrep -x srcds_linux >/dev/null || die "the server crashed (unload)"
keep

say "what happened"
ERRORS=$(errors | grep -c . || true)
errors | cut -c1-200 | sort | uniq -c | sort -rn | head -n 20
{
	echo "**$MAP, $BOTS bots, round $ROUND**: $(tests | grep '^Tests done' | tail -n 1). $ERRORS error lines"
	echo '```'; tests; smlog | grep -F "[$PLUGIN.smx]" | sed "s/.*\[$PLUGIN.smx\] //"; echo '```'
} | tee -a "$GITHUB_STEP_SUMMARY"
[[ $ERRORS == 0 ]] || die "$ERRORS lines in SourceMod's error log"
tests | grep -q '^Tests done: [1-9][0-9]* ok, 0 failed' || die "a check failed"
grep -q '^sm_totalmayhem_factor "2.0"' $TF/cfg/sourcemod/$PLUGIN.cfg || die "the settings file was not written"
say "PASSED"
send quit
