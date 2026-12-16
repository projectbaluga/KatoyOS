#!/bin/bash -e
R="${ROOTFS_DIR}"
install -d "$R/usr/bin" "$R/usr/lib/katoyos" "$R/usr/share/katoyos/win11" "$R/usr/share/applications" "$R/usr/share/polkit-1/actions" "$R/etc/xdg/autostart"
install -m 755 files/katoy-browser   "$R/usr/bin/katoy-browser"
install -m 755 files/katoy-welcome   "$R/usr/bin/katoy-welcome"
install -m 755 files/katoy-powerwatch "$R/usr/bin/katoy-powerwatch"
install -m 755 files/katoy-update    "$R/usr/bin/katoy-update"
install -m 755 files/katoy-control-center "$R/usr/bin/katoy-control-center"
install -m 755 files/katoy-display-power "$R/usr/bin/katoy-display-power"
install -m 755 files/katoy-helper    "$R/usr/lib/katoyos/helper"
install -m 644 files/os.katoy.helper.policy "$R/usr/share/polkit-1/actions/os.katoy.helper.policy"
install -m 644 files/katoy-browser.desktop "$R/usr/share/applications/katoy-browser.desktop"
install -m 644 files/katoy-welcome.desktop  "$R/usr/share/applications/katoy-welcome.desktop"
install -m 644 files/katoy-update.desktop   "$R/usr/share/applications/katoy-update.desktop"
install -m 644 files/katoy-control-center.desktop "$R/usr/share/applications/katoy-control-center.desktop"
install -m 644 files/katoy-welcome-autostart.desktop "$R/etc/xdg/autostart/katoy-welcome.desktop"
install -m 644 files/katoy-powerwatch.desktop        "$R/etc/xdg/autostart/katoy-powerwatch.desktop"
install -m 644 files/katoy-noblank.desktop           "$R/etc/xdg/autostart/katoy-noblank.desktop"
# SSH is installed for the Control Center toggle but remains disabled by default.
systemctl --root="$R" disable ssh.service 2>/dev/null || true
systemctl --root="$R" disable ssh.socket 2>/dev/null || true
install -m 644 files/win11/katoy-win11.qss files/win11/check.svg files/win11/chevron-down.svg "$R/usr/share/katoyos/win11/"
