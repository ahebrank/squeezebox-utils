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
   irsend SEND_ONCE RC-666S STANDBY_ON
   ```

Run `watchpower -d` to see per-send debug output.

## Running with systemd

The `systemd/` directory contains a unit file for running `watchpower` as a
service. The script targets Python 3.11 and has no third-party Python
dependencies.

For installing and configuring the Squeezelite player itself, see
[SQUEEZELITE.md](SQUEEZELITE.md).

The example units assume:

* The script is installed in `/opt/squeezebox-utils`.
* The service runs as `root` so it can access the LIRC socket.
* Python 3.11 is at `/usr/bin/python`.

Adjust the unit file before installation if your paths or Python interpreter
differ. For a more restricted setup, change `User=` to a dedicated account
with permission to access the LIRC socket.

Install the script and unit:

```sh
sudo install -d /opt/squeezebox-utils
sudo install -m 755 watchpower.py /opt/squeezebox-utils/
sudo install -m 644 systemd/watchpower.service /etc/systemd/system/
```

Before starting the service, configure the server hostname in `watchpower.py`
(`SERVER_HOST`; the server CLI port is `9090`).

On connection, `watchpower` queries LMS for the player's current power state
and compares it with its saved expected amplifier state in
`/var/lib/watchpower/amp_power`. On first run it assumes the amplifier is off.
Because the IR command is a toggle and provides no feedback, manually changing
the amplifier or a missed IR transmission can still leave the states out of
sync.

Then enable the power watcher:

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now watchpower.service
```

Check their status and logs with:

```sh
systemctl status watchpower.service
journalctl -u watchpower.service -f
```
