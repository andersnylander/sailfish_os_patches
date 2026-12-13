#!/bin/sh
# Run as root (devel-su). Stops the capture and makes the files readable by defaultuser.
systemctl stop btmon-capture
chown defaultuser:defaultuser /home/defaultuser/car-*.btsnoop
ls -l /home/defaultuser/car-*.btsnoop
