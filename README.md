# Squeezebox Utilities

Miscellaneous utilities (mostly having to do with power status) for Squeezebox players.

## watchpower

This script runs on a player and queries the server for its own power status.  When a power change event is noted, it sends the relevant LIRC command to an IR flasher (to turn on or turn off an amplifier).

### Raspberry Pi IR transmitter

The following circuit uses a PN2222A transistor to drive a 5 mm, 940 nm IR LED from GPIO27:

![PN2222A Raspberry Pi IR LED driver and 40-pin GPIO pinout](ir-led-pn2222a-180.png)

#### LIRC setup

1. In `/boot/firmware/config.txt` (or `/boot/config.txt` on older Raspberry Pi OS), enable the GPIO transmitter:

   ```ini
   dtoverlay=gpio-ir-tx,gpio_pin=27
   ```

   `gpio_pin` uses BCM numbering: GPIO27 is physical header pin 13. The `gpio-ir-tx` overlay is the transmit overlay; `lirc-rpi` is not needed. Add `gpio-ir` only if you also have an IR receiver connected.

2. Reboot. Confirm the transmit device exists and supports sending:

   ```sh
   ls -l /dev/lirc*
   ir-ctl --features -d /dev/lirc0
   ```

3. Set `/etc/lirc/lirc_options.conf` to use the transmitter:

   ```ini
   [lircd]
   driver = default
   device = /dev/lirc0
   ```

   Restart LIRC with `systemctl restart lircd`.

4. Make sure your remote definition is loaded. On this Raspberry Pi's LIRC 0.9.4c setup, `/etc/lirc/lircd.conf` did not include `lircd.conf.d` automatically. To load a file from that directory, add an include such as:

   ```text
   include "lircd.conf.d/your-remote.conf"
   ```

   Then restart `lircd` and check `irsend LIST "" ""`. For the tested Onkyo setup, the remote name is `RC-666S`; verify the remote profile and button names for your own equipment.

   ```sh
   irsend SEND_ONCE _RC-666S KEY_POWER
   irsend SEND_ONCE RC-666S KEY_SLEEP
   ```

Run `watchpower -d` to see per-send debug output.

## watchidle

Intended to be run on a cron, this script checks whether individual players have been idle (i.e., power on but stopped) for more than a certain number of minutes.  If so, the script triggers a power-off event for that player.

(You're probably better off using Jason Holtzapple's helpful plugin PowerSave for this -- it will detect idle state from the server, and power off the player. Then `watchpower` above can trigger an external action.)

## Running with systemd

The `systemd/` directory contains unit files for running `watchpower` as a
service and scheduling `watchidle` with a timer. `watchidle` exits after each
check, so it should be run by the timer rather than kept running as a service.

These scripts are legacy Python 2 programs. Install Python 2 and the
dependencies they need before enabling the units; `watchidle` also needs the
Python 2 `BeautifulSoup` module. They will not run unchanged with Python 3.

The example units assume:

* The scripts are installed in `/opt/squeezebox-utils`.
* The service account is `pi`.
* Python 2 is at `/usr/bin/python2`.

Adjust the unit files before installation if your paths, account, or Python
interpreter differ. `watchpower` also needs permission to use the LIRC socket.
If the `pi` account does not have that permission, configure the appropriate
LIRC group/access on your system or change `User=` in `watchpower.service`.

Install the scripts and units:

```sh
sudo install -d /opt/squeezebox-utils
sudo install -m 755 watchpower.py watchidle.py /opt/squeezebox-utils/
sudo install -m 644 systemd/watchpower.service /etc/systemd/system/
sudo install -m 644 systemd/watchidle.service /etc/systemd/system/
sudo install -m 644 systemd/watchidle.timer /etc/systemd/system/
```

Before starting the units, configure the server hostname in each script:
`watchpower.py` uses `SERVER_HOST` and port `9090`; `watchidle.py` uses the
hostname passed to `SqueezeComm` and port `9000`.

Then enable the power watcher and the idle-check timer:

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now watchpower.service watchidle.timer
```

Check their status and logs with:

```sh
systemctl status watchpower.service watchidle.timer
journalctl -u watchpower.service -f
journalctl -u watchidle.service
```

`watchidle` runs two minutes after boot and then every five minutes. Its
`.playerstatus` state file is stored in the home directory of the account in
`watchidle.service` (by default `/home/pi/.playerstatus`).
