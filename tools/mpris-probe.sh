#!/bin/bash
# Crusty Player debugging: logs MPRIS players, what mpris-proxy forwards to BlueZ,
# BlueZ device/player signals and mpris-proxy restarts. Remove when done.
LOG=/home/defaultuser/mpris-probe.log
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/100000/dbus/user_bus_socket
ts() { date '+%F %T'; }
log() { echo "### $(ts) $*" >> $LOG; }
log "probe start (boot $(cut -d. -f1 /proc/uptime)s ago)"

# Session bus: MPRIS property changes and player names appearing/vanishing.
dbus-monitor --session \
  "type='signal',interface='org.freedesktop.DBus.Properties',path='/org/mpris/MediaPlayer2'" \
  "type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0namespace='org.mpris'" \
  2>&1 | awk '{ print "S " $0; fflush() }' >> $LOG &

# System bus: keep only mpris-proxy's forwarded players (/_...) and org.bluez objects.
dbus-monitor --system "type='signal'" 2>/dev/null | awk '
  /^signal / { keep = ($0 ~ /path=\/_/ || $0 ~ /path=\/org\/bluez/) }
  /^(method|error|method return)/ { keep = 0 }
  keep { print "Y " $0; fflush() }' >> $LOG &

# Every 10 s: mpris-proxy pid and the MPRIS players with their status (logged on change).
last=""
while true; do
  pp=$(pgrep -f /usr/bin/mpris-proxy | tr '\n' ' ')
  names=$(dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames 2>/dev/null | grep -o 'org.mpris[^"]*' | sort)
  st=""
  for n in $names; do
    s=$(dbus-send --session --print-reply --reply-timeout=2000 --dest=$n /org/mpris/MediaPlayer2 org.freedesktop.DBus.Properties.Get string:org.mpris.MediaPlayer2.Player string:PlaybackStatus 2>/dev/null | tail -1 | awk '{print $NF}')
    st="$st $n=$s"
  done
  cur="mpris-proxy pid: ${pp:-NONE} | players:${st:- none}"
  [ "$cur" != "$last" ] && log "$cur"
  last=$cur
  # keep the log under ~50 MB
  [ $(stat -c %s $LOG) -gt 52428800 ] && { mv $LOG $LOG.1; log "rotated"; }
  sleep 10
done
