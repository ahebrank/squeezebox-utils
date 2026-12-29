# Squeezelite Setup

These steps install Squeezelite as a player on Raspberry Pi OS or another
Debian-based system. They assume Logitech Media Server (LMS) is already
running and reachable on the network.

## Install

```sh
sudo apt update
sudo apt install squeezelite alsa-utils
```

List the available audio devices:

```sh
squeezelite -l
aplay -l
```

Choose the device connected to the speakers or DAC. The name shown by
`squeezelite -l` is the value to use for `SL_SOUNDCARD` below. For a HiFiBerry
card identified as `sndrpihifiberry`, use
`sysdefault:CARD=sndrpihifiberry` if that exact name appears in the list.

## Configure

Edit the package defaults:

```sh
sudo nano /etc/default/squeezelite
```

Set a recognizable player name, the audio device, and the LMS hostname. Keep
the player name to one word (the Debian init script splits arguments on
spaces). For example:

```sh
SL_NAME="Living-Room"
SL_SOUNDCARD="sysdefault:CARD=sndrpihifiberry"
SB_SERVER_IP="slug"
```

Replace `Living-Room` and `slug` with values for this player and your network.
If `squeezelite -l` lists a different ALSA name for the HiFiBerry, use that
exact name for `SL_SOUNDCARD`. Use the server setting name provided by your
installed `/etc/default/squeezelite`; on this setup it is `SB_SERVER_IP`. If
automatic LMS discovery is configured, the server setting can be left unset.

## Start and verify

Enable the package service and start it now:

```sh
sudo systemctl enable --now squeezelite
systemctl status squeezelite
```

The player should appear in LMS under the configured name. If it does not,
check the service log and confirm the server hostname and audio device:

```sh
journalctl -u squeezelite -n 100 --no-pager
```

After changing `/etc/default/squeezelite`, restart the service:

```sh
sudo systemctl restart squeezelite
```
