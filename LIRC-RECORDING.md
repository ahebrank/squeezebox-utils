# Recording an IR Remote with LIRC

These steps use `irrecord` to capture buttons from a physical remote and
create a LIRC configuration file.

## Requirements

Recording requires an IR receiver connected to a receive-capable LIRC device.
The Raspberry Pi `gpio-ir-tx` overlay used for transmitting with the IR LED is
transmit-only; it cannot record remote signals. Add a compatible IR receiver
and enable the `gpio-ir` overlay for the GPIO pin it uses, or use a USB IR
receiver. Reboot after changing the overlay.

Install LIRC if it is not already installed:

```sh
sudo apt update
sudo apt install lirc
```

Find the receiver device:

```sh
ls -l /dev/lirc*
mode2 --list-devices
```

The examples below use `/dev/lirc0`; substitute the receive device shown on
your system.

## Confirm reception

Stop `lircd` so it does not hold the receiver open, then check that button
presses produce signal data:

```sh
sudo systemctl stop lircd
sudo mode2 --driver default --device /dev/lirc0
```

Press a remote button near the receiver. You should see pulse/space output.
Press `Ctrl-C` to stop `mode2`. If there is no output, check the receiver
wiring, overlay, and device path before proceeding.

## Record the remote

Run `irrecord` as root, replacing the name and output path as appropriate:

```sh
sudo irrecord --driver default --device /dev/lirc0 \
  "$HOME/RC-666S.lircd.conf"
```

Follow the prompts. Keep the remote pointed at the receiver, use buttons from
only this remote during the recording, and press each button as requested.
Give buttons simple names without spaces; those names are the commands passed
to `irsend`, for example `STANDBY_ON`:

```sh
irsend SEND_ONCE RC-666S STANDBY_ON
```

If protocol detection fails, first check reception and try recording again.
`irrecord --force` can create a raw-code configuration as a fallback, but
should not be the first choice.

## Install and test the configuration

Review the generated file, especially the remote `name` and the button names
under `begin codes`. Install it in LIRC's configuration directory:

```sh
sudo install -m 644 "$HOME/RC-666S.lircd.conf" \
  /etc/lirc/lircd.conf.d/RC-666S.conf
```

Make sure the main LIRC configuration includes this file. Some installations
load `/etc/lirc/lircd.conf.d/` automatically; otherwise add an include to
`/etc/lirc/lircd.conf`, for example:

```text
include "lircd.conf.d/RC-666S.conf"
```

Restart LIRC and check that it recognizes the remote and button:

```sh
sudo systemctl restart lircd
irsend LIST "" ""
irsend SEND_ONCE RC-666S STANDBY_ON
```

Use the remote name and button name exactly as they appear in the generated
configuration. If the test command fails, check `journalctl -u lircd` and
verify that the configured transmitter and remote definition are loaded.
