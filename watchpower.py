#!/usr/bin/python
# runs on the player, watches the player's power status as reported by the server
# and sends lirc commands to turn an amp on or off

import os
import re
import select
import socket
import subprocess
import sys
import time
import uuid

SERVER_HOST = "slug"
SERVER_PORT = 9090

RESTART_DELAY = 30
RECONNECT_INTERVAL = 300
STATUS_QUERY_TIMEOUT = 5
DEBUG = False

IRSEND = "/usr/bin/irsend"
REMOTE = "RC-666S"
STATE_FILE = "/var/lib/watchpower/amp_power"

def log(message, debug_only=False):
  if debug_only and not DEBUG:
    return
  print("[%s] %s" % (time.strftime('%Y-%m-%d %H:%M:%S'), message))


def get_mac():
  """
  get the mac address, used by squeezeserver to identify the player
  """
  mac = uuid.getnode()
  return '%3A'.join(("%012x" % mac)[i:i+2] for i in range(0, 12, 2))


def load_expected_power():
  """
  Return the last known amplifier power state. On first run, assume off.
  """
  try:
    with open(STATE_FILE, "r") as state_file:
      power_status = state_file.read().strip()
    if power_status in ("0", "1"):
      return power_status
  except FileNotFoundError:
    pass
  except OSError as e:
    log("Unable to read amplifier state (%s); assuming off" % e)

  return "0"


def save_expected_power(power_status):
  """
  Save the amplifier state expected after a successful IR transmission.
  """
  try:
    os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
    with open(STATE_FILE, "w") as state_file:
      state_file.write(power_status + "\n")
  except OSError as e:
    log("Unable to save amplifier state (%s)" % e)


def send_lirc(cmd):
  """
  send an IR command out
  """
  log("Sending LIRC command: %s" % cmd, debug_only=True)
  result = subprocess.call([IRSEND, "SEND_ONCE", REMOTE, cmd])
  if result != 0:
    log("irsend exited with status %d" % result)
  return result == 0


def sync_amp(power_status, expected_power):
  """
  Toggle the amplifier only when its expected state differs from the player.
  """
  if power_status == expected_power:
    return expected_power

  log("Player power is %s; toggling amplifier" %
      ("on" if power_status == "1" else "off"))
  if send_lirc("STANDBY_ON"):
    save_expected_power(power_status)
    return power_status
  return expected_power


def subscribe_squeezebox():
  """
  open a socket to the server and watch player power and amp-volume commands
  """
  mac = get_mac()
  power_pat = r'^%s power ([10])$' % re.escape(mac)
  power_regex = re.compile(power_pat)
  amp_volume_pat = r'^%s ampvolume (up|down)$' % re.escape(mac)
  amp_volume_regex = re.compile(amp_volume_pat)
  expected_power = load_expected_power()

  s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
  log("Connecting to %s:%d" % (SERVER_HOST, SERVER_PORT), debug_only=True)
  try:
    s.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
    s.settimeout(2)
    s.connect((SERVER_HOST, SERVER_PORT))
    s.sendall(b"subscribe power,ampvolume\n")
    s.sendall(("%s power ?\n" % mac).encode("ascii"))
  except OSError as e:
    log("Unable to connect (%s); retrying in %d seconds" % (e, RESTART_DELAY))
    s.close()
    return

  log("Connected; subscribed to power events for %s" % mac, debug_only=True)
  try:
    buffer = ""
    received_power_status = False
    # Periodically reconnect even if no events arrive. A dropped connection
    # without a TCP close notification would otherwise leave select() blocked.
    while 1:
      timeout = (RECONNECT_INTERVAL if received_power_status
                 else STATUS_QUERY_TIMEOUT)
      read_sockets, write_sockets, error_sockets = select.select(
        [s], [], [], timeout)

      if not read_sockets:
        if not received_power_status:
          log("No power status received from server; reconnecting")
        else:
          log("Refreshing socket connection after %d seconds without data" %
              RECONNECT_INTERVAL)
        return

      for sock in read_sockets:
        if sock == s:
          data = sock.recv(4096)
          if not data:
            # socket probably lost so restart the socket
            log("Lost socket connection; restarting in %d seconds" % RESTART_DELAY)
            return
          else:
            buffer += data.decode("utf-8", errors="replace")
            while "\n" in buffer:
              line, buffer = buffer.split("\n", 1)
              line = line.strip()
              power_match = power_regex.match(line)
              amp_volume_match = amp_volume_regex.match(line)
              if power_match is not None:
                power_status = power_match.group(1)
                received_power_status = True
                log("Received power status: %s" % power_status,
                    debug_only=True)
                expected_power = sync_amp(power_status, expected_power)
              elif amp_volume_match is not None:
                ir_command = ("VOLUME_UP" if amp_volume_match.group(1) == "up"
                              else "VOLUME_DOWN")
                log("Received amp volume command: %s" % ir_command)
                send_lirc(ir_command)
              else:
                log("Received data with no matching power event: %r" % line,
                    debug_only=True)
  except (OSError, select.error) as e:
    log("Socket error (%s); restarting in %d seconds" % (e, RESTART_DELAY))
  finally:
    s.close()

if __name__ == "__main__":
  if '-d' in sys.argv or '--debug' in sys.argv:
    DEBUG = True
    log("Debug logging enabled")

  # loop forever
  # if the socket expires, restart it
  while 1:
    subscribe_squeezebox()
    time.sleep(RESTART_DELAY)
