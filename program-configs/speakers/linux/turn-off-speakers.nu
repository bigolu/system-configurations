#!/usr/bin/env nu

# Stop the speakers if the system is about to shut down or suspend.
#
# Apparently, NetworkManager's shutdown is not handled by systemd[1]. Instead,
# it shuts itself down after receiving a dbus signal from logind. To work around
# this, I register this script to run before NetworkManager turns off any
# network interface.
#
# [1]: https://unix.stackexchange.com/a/687849

# TODO: Sometimes the speakers don't shut off so I'm going to always run it and
# log a message if the real detection fails. Then I'll search the logs for that
# message.
#
# `systemctl is-system-running` exits with a non-zero code if the system isn't
# in the "running" state. If that happens, we don't want the script to exit so we
# use `complete`. Since `<cmd> e> /dev/stderr` doesn't work in systemd, we use
# `print`.
let systemctl_result = systemctl is-system-running | complete
if ($systemctl_result.stderr | is-not-empty) {
  print --stderr $systemctl_result.stderr
}
if $systemctl_result.stdout == 'stopping' or (journalctl --since '5 seconds ago' | str contains 'suspend') {
  print --stderr system-is-stopping
} else {
  print --stderr system-is-not-stopping
}

sudo systemctl stop speakers.service
