#!/bin/sh
# Run as root (devel-su). Starts btmon as a temporary system service, so it keeps
# running without a terminal, SSH or WiFi. Stop with btmon-stop.sh.
set -e
out=/home/defaultuser/car-$(date +%Y%m%d-%H%M%S).btsnoop
systemd-run --unit=btmon-capture --description="btmon capture for Crusty Player car test" \
    /usr/bin/btmon -w "$out"
sleep 1
systemctl is-active btmon-capture && echo "Capturing to $out"
