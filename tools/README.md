# Debugging tools for the phone

Recovered from the Crusty Player AVRCP investigation (December 2026).

- `btmon-start.sh` / `btmon-stop.sh`: Bluetooth HCI capture that keeps running
  without SSH, a terminal or Wi-Fi. `btmon` runs as a transient system service
  (`btmon-capture`) and writes `/home/defaultuser/car-<date>-<time>.btsnoop`.
  Needs `bluez5-tools`. On the phone:

  ```sh
  devel-su sh ~/btmon-start.sh   # before the test
  devel-su sh ~/btmon-stop.sh    # after; makes the captures readable by defaultuser
  btmon -r ~/car-<...>.btsnoop   # decode (no root needed)
  ```

  A capture can contain the pairing link keys of the phone and the devices it
  talks to: keep it private, or re-pair afterwards.

- `mpris-probe.service` + `mpris-probe.sh`: user service that logs MPRIS
  players, the players mpris-proxy forwards to BlueZ and `org.bluez` signals to
  `~/mpris-probe.log`. Install the script as `~/.local/bin/mpris-probe.sh` and the
  unit in `~/.config/systemd/user/`, then `systemctl --user daemon-reload` and
  `systemctl --user start mpris-probe`. Remove when done.
