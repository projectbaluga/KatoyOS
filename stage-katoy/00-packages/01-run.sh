#!/bin/bash -e
R="${ROOTFS_DIR:?ROOTFS_DIR must point to the target root filesystem}"

# Enable periodic package-list refreshes and unattended security upgrades.
install -d "$R/etc/apt/apt.conf.d"
install -m 644 files/20auto-upgrades "$R/etc/apt/apt.conf.d/20auto-upgrades"

# Nice-to-have packages: a missing one must not break the whole build.
on_chroot << 'CHEOF'
for p in fonts-inter papirus-icon-theme dmz-cursor-theme python3-pyqt6.qtwebengine falkon featherpad lximage-qt; do
	apt-get install -y --no-install-recommends "$p" || echo "WARNING: optional package $p was not installed"
done
CHEOF
