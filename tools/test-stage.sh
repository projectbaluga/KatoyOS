#!/bin/bash
# Dry-run harness for stage-katoy sub-stages
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "=== Setting up fake rootfs in $WORK_DIR ==="
mkdir -p "$WORK_DIR/etc" "$WORK_DIR/boot/firmware"

cat > "$WORK_DIR/etc/os-release" <<'EOF'
PRETTY_NAME="Debian GNU/Linux trixie/sid"
NAME="Debian GNU/Linux"
VERSION_CODENAME=trixie
ID=debian
HOME_URL="https://www.debian.org/"
SUPPORT_URL="https://www.debian.org/support"
BUG_REPORT_URL="https://bugs.debian.org/"
EOF

cat > "$WORK_DIR/boot/firmware/config.txt" <<'EOF'
# Enable audio (loads snd_bcm2835)
dtparam=audio=on

# Automatically load initramfs files, if found
auto_initramfs=1

# Enable DRM VC4 V3D driver
dtoverlay=vc4-kms-v3d
max_framebuffers=2

# Don't have the firmware create an initial video= setting in cmdline.txt.
disable_fw_kms_setup=1

[cm4]
otg_mode=1

[cm5]
dtoverlay=dwc2,dr_mode=host

[pi5]
CONSOLE_UART=1

[all]
EOF

cat > "$WORK_DIR/boot/firmware/cmdline.txt" <<'EOF'
console=serial0,115200 console=tty1 root=ROOTDEV rootfstype=ext4 fsck.repair=yes rootwait
EOF

# Minimal stand-ins for files that earlier pi-gen stages and Debian packages provide
mkdir -p "$WORK_DIR/etc/xdg/openbox" "$WORK_DIR/usr/share/lxqt/themes/dark"
touch "$WORK_DIR/usr/share/lxqt/themes/dark/arrow-right.svg" "$WORK_DIR/usr/share/lxqt/themes/dark/preview.png"
cat > "$WORK_DIR/etc/xdg/openbox/rc.xml" <<'EOF'
<openbox_config>
<theme>
  <name>Clearlooks</name>
  <titleLayout>NLIMC</titleLayout>
  <font place="ActiveWindow">
    <name>sans</name>
    <size>8</size>
    <weight>bold</weight>
  </font>
</theme>
</openbox_config>
EOF

# Define stub on_chroot function and export required variables
on_chroot() {
    echo "[STUB on_chroot]"
    cat
}
export -f on_chroot

export ROOTFS_DIR="$WORK_DIR"
export FIRST_USER_NAME="katoy"
export KATOY_PRUNE_KERNELS=1

echo "=== Running package configuration stage ==="
(
    cd "$REPO_ROOT/stage-katoy/00-packages"
    ./01-run.sh
)

echo "=== Running sub-stages ==="
for stage in 01-branding 02-desktop 03-tools 04-pi3; do
    echo "Running $stage/00-run.sh..."
    (
        cd "$REPO_ROOT/stage-katoy/$stage"
        ./00-run.sh
    )
done

echo "=== Running Assertions ==="

# 1. Assert full-KMS + EDID defaults; legacy fake-KMS/1080p is opt-in.
CFG="$WORK_DIR/boot/firmware/config.txt"
PI3_STAGE="$REPO_ROOT/stage-katoy/04-pi3/00-run.sh"
KMS_COUNT=$(grep -c "dtoverlay=vc4-kms-v3d" "$CFG" || true)
[ "$KMS_COUNT" -eq 1 ] || { echo "FAIL: expected one full-KMS overlay, found $KMS_COUNT"; exit 1; }
FKMS_COUNT=$(grep -c "dtoverlay=vc4-fkms-v3d" "$CFG" || true)
[ "$FKMS_COUNT" -eq 0 ] || { echo "FAIL: fake-KMS enabled by default"; exit 1; }
grep -q "disable_splash=1" "$CFG" || { echo "FAIL: config.txt missing disable_splash=1"; exit 1; }
grep -q "hdmi_force_hotplug=1" "$CFG" || { echo "FAIL: config.txt missing hdmi_force_hotplug=1"; exit 1; }
if grep -Eq '^hdmi_(group|mode|drive)=' "$CFG"; then
    echo "FAIL: forced HDMI mode is enabled by default"
    exit 1
fi
grep -Fq 'KATOY_USE_FKMS=0' "$REPO_ROOT/config" || { echo "FAIL: config does not default to full KMS"; exit 1; }
grep -Fq 'KATOY_USE_FKMS:-0' "$PI3_STAGE" || { echo "FAIL: Pi stage does not default fake-KMS off"; exit 1; }
grep -Fq 'hdmi_group=1' "$PI3_STAGE" && grep -Fq 'hdmi_mode=16' "$PI3_STAGE" || { echo "FAIL: compatibility 1080p mode is missing"; exit 1; }

# 2. Assert cmdline.txt is still one line and keeps ROOTDEV
CMD="$WORK_DIR/boot/firmware/cmdline.txt"
LINE_COUNT=$(wc -l < "$CMD")
if [ "$LINE_COUNT" -ne 1 ]; then
    echo "FAIL: cmdline.txt must be exactly 1 line, found $LINE_COUNT"
    exit 1
fi

if ! grep -q "root=ROOTDEV" "$CMD"; then
    echo "FAIL: cmdline.txt lost ROOTDEV placeholder"
    exit 1
fi

if ! grep -q "quiet splash plymouth.ignore-serial-consoles" "$CMD"; then
    echo "FAIL: cmdline.txt missing quiet splash tokens"
    exit 1
fi

# 3. Assert os-release has ID=debian and KatoyOS branding
OS_REL="$WORK_DIR/etc/os-release"
if ! grep -q "^ID=debian" "$OS_REL"; then
    echo "FAIL: os-release missing ID=debian"
    exit 1
fi

if ! grep -q 'NAME="KatoyOS"' "$OS_REL"; then
    echo "FAIL: os-release missing NAME=\"KatoyOS\""
    exit 1
fi

# 4. Assert lightdm autologin file is correct
LDM_CONF="$WORK_DIR/etc/lightdm/lightdm.conf.d/50-katoy.conf"
if ! grep -q "autologin-user=katoy" "$LDM_CONF"; then
    echo "FAIL: LightDM autologin user katoy not set correctly"
    exit 1
fi

# 5. Assert installed tools and files exist with correct modes
[ -x "$WORK_DIR/usr/bin/katoy-welcome" ] || { echo "FAIL: katoy-welcome missing or not executable"; exit 1; }
[ -x "$WORK_DIR/usr/bin/katoy-control-center" ] || { echo "FAIL: katoy-control-center missing or not executable"; exit 1; }
[ -x "$WORK_DIR/usr/bin/katoy-display-power" ] || { echo "FAIL: katoy-display-power missing or not executable"; exit 1; }
[ -f "$WORK_DIR/usr/share/applications/katoy-control-center.desktop" ] || { echo "FAIL: Control Center launcher missing"; exit 1; }
grep -Fq 'set-ssh)' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-helper" || { echo "FAIL: helper has no set-ssh action"; exit 1; }
grep -Fq 'systemctl disable --now ssh.socket' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-helper" || { echo "FAIL: SSH socket handling missing"; exit 1; }
grep -Fq 'systemctl enable --now ssh.service' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-helper" || { echo "FAIL: SSH enable action missing"; exit 1; }
grep -Fq 'systemctl disable --now ssh.service ssh.socket' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-helper" || { echo "FAIL: SSH disable action missing"; exit 1; }
grep -Fq 'os.katoy.helper' "$REPO_ROOT/stage-katoy/03-tools/files/os.katoy.helper.policy" || { echo "FAIL: helper Polkit policy missing"; exit 1; }
grep -Fq 'display.conf' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-display-power" || { echo "FAIL: display power script does not read user config"; exit 1; }
grep -Fq 'xset dpms' "$REPO_ROOT/stage-katoy/03-tools/files/katoy-display-power" || { echo "FAIL: display power script does not apply DPMS"; exit 1; }
[ -x "$WORK_DIR/usr/lib/katoyos/helper" ] || { echo "FAIL: katoy-helper missing or not executable"; exit 1; }
[ -f "$WORK_DIR/etc/xdg/autostart/katoy-noblank.desktop" ] || { echo "FAIL: katoy-noblank.desktop missing"; exit 1; }
grep -Fq 'Exec=/usr/bin/katoy-display-power' "$WORK_DIR/etc/xdg/autostart/katoy-noblank.desktop" || { echo "FAIL: display autostart does not load user preferences"; exit 1; }

# 5a. Assert unattended-upgrades is installed and periodic updates are enabled.
AUTO_UPGRADES="$WORK_DIR/etc/apt/apt.conf.d/20auto-upgrades"
[ -f "$AUTO_UPGRADES" ] || { echo "FAIL: 20auto-upgrades config missing"; exit 1; }
grep -Fq 'APT::Periodic::Update-Package-Lists "1";' "$AUTO_UPGRADES" || { echo "FAIL: APT package-list refresh is not enabled"; exit 1; }
grep -Fq 'APT::Periodic::Unattended-Upgrade "1";' "$AUTO_UPGRADES" || { echo "FAIL: unattended upgrades are not enabled"; exit 1; }
grep -qx 'unattended-upgrades' "$REPO_ROOT/stage-katoy/00-packages/00-packages-nr" || { echo "FAIL: unattended-upgrades is not a required package"; exit 1; }

# 5b. Assert the Pi stage installs rpi-swap when absent and enables its service.
PI3_STAGE="$REPO_ROOT/stage-katoy/04-pi3/00-run.sh"
grep -Fq 'dpkg-query -W' "$PI3_STAGE" && grep -Fq 'rpi-swap 2>/dev/null' "$PI3_STAGE" || { echo "FAIL: Pi stage does not check rpi-swap installation"; exit 1; }
grep -Fq 'apt-get install -y --no-install-recommends rpi-swap' "$PI3_STAGE" || { echo "FAIL: Pi stage does not install missing rpi-swap"; exit 1; }
[ -f "$WORK_DIR/etc/rpi/swap.conf.d/10-katoyos.conf" ] || { echo "FAIL: rpi-swap configuration missing"; exit 1; }
grep -Fq 'Mechanism=zram+file' "$WORK_DIR/etc/rpi/swap.conf.d/10-katoyos.conf" || { echo "FAIL: rpi-swap is not configured for zram"; exit 1; }
grep -Fq '/usr/lib/systemd/system-generators/rpi-swap-generator' "$PI3_STAGE" || { echo "FAIL: Pi stage does not verify the rpi-swap systemd generator"; exit 1; }
[ -f "$WORK_DIR/usr/share/backgrounds/katoyos/default.png" ] || { echo "FAIL: wallpaper missing"; exit 1; }
[ -f "$WORK_DIR/usr/share/icons/hicolor/scalable/apps/katoyos.svg" ] || { echo "FAIL: katoyos.svg missing"; exit 1; }

# 6. Assert new runtime packages exist in package list
PKGS_FILE="$REPO_ROOT/stage-katoy/00-packages/00-packages-nr"
for pkg in "dbus-x11" "accountsservice" "x11-xserver-utils" "unattended-upgrades" "openssh-server" \
            "blueman" "xarchiver" "screengrab" "qpdfview" "light-locker"; do
    if ! grep -q "^$pkg$" "$PKGS_FILE"; then
        echo "FAIL: Package $pkg missing from $PKGS_FILE"
        exit 1
    fi
done

# 7. Assert the Windows 11 theme pieces are installed and wired up
for f in usr/share/katoyos/win11/katoy-win11.qss \
         usr/share/themes/Katoy-Win11/openbox-3/themerc \
         usr/share/themes/Katoy-Win11/openbox-3/close.xbm \
         usr/share/lxqt/themes/katoy-win11/lxqt-panel.qss \
         usr/share/lxqt/themes/katoy-win11/lxqt-notificationd.qss \
         usr/share/lxqt/themes/katoy-win11/lxqt-runner.qss \
         usr/share/lxqt/themes/katoy-win11/arrow-right.svg; do
    [ -f "$WORK_DIR/$f" ] || { echo "FAIL: $f missing"; exit 1; }
done
[ ! -e "$WORK_DIR/usr/share/lxqt/themes/katoy-win11/preview.png" ] || { echo "FAIL: stale dark-theme preview copied"; exit 1; }

grep -q "^theme=katoy-win11" "$WORK_DIR/etc/xdg/lxqt/lxqt.conf" || { echo "FAIL: lxqt.conf does not select katoy-win11"; exit 1; }
grep -q "^panelSize=48" "$WORK_DIR/etc/xdg/lxqt/panel.conf" || { echo "FAIL: panel.conf is not 48px"; exit 1; }
grep -Fq 'apps\4\desktop=/usr/share/applications/screengrab.desktop' "$WORK_DIR/etc/xdg/lxqt/panel.conf" || { echo "FAIL: Screengrab is not pinned in quicklaunch"; exit 1; }
grep -Fq 'apps\size=4' "$WORK_DIR/etc/xdg/lxqt/panel.conf" || { echo "FAIL: quicklaunch app count is not 4"; exit 1; }
grep -q "<name>Katoy-Win11</name>" "$WORK_DIR/etc/xdg/openbox/rc.xml" || { echo "FAIL: Openbox theme not selected in rc.xml"; exit 1; }
grep -q "DMZ-White" "$WORK_DIR/usr/share/icons/default/index.theme" || { echo "FAIL: default cursor theme not set"; exit 1; }

# Every plugin listed in panel.conf must have its own section
PANEL="$WORK_DIR/etc/xdg/lxqt/panel.conf"
for plugin in $(sed -n 's/^plugins=//p' "$PANEL" | tr -d ' ' | tr ',' ' '); do
    grep -q "^\\[$plugin\\]" "$PANEL" || { echo "FAIL: panel.conf lists $plugin but has no [$plugin] section"; exit 1; }
done

# Python tools must compile
python3 -m py_compile "$REPO_ROOT/stage-katoy/03-tools/files/katoy-welcome" "$REPO_ROOT/stage-katoy/03-tools/files/katoy-browser" \
    "$REPO_ROOT/stage-katoy/03-tools/files/katoy-control-center" \
    || { echo "FAIL: Python tools do not compile"; exit 1; }

# 8. Unit test katoy-powerwatch bitmask decoding and non-spam transitions
(
    NOTIFS=""
    notify-send() {
        NOTIFS="${NOTIFS}${NOTIFS:+$'\n'}$5"
    }
    # shellcheck source=/dev/null
    source "$REPO_ROOT/stage-katoy/03-tools/files/katoy-powerwatch"

    # Clean state produces no notifications
    check_throttled "0x0"
    [ -z "$NOTIFS" ] || { echo "FAIL: powerwatch notified on 0x0: $NOTIFS"; exit 1; }

    # Sticky under-voltage occurred (0x10000) fires once, not on repeat
    check_throttled "0x10000"
    [ "$NOTIFS" = "Power dip detected" ] || { echo "FAIL: expected 'Power dip detected' on 0x10000, got: $NOTIFS"; exit 1; }
    NOTIFS=""
    check_throttled "0x10000"
    [ -z "$NOTIFS" ] || { echo "FAIL: powerwatch spammed on repeated 0x10000: $NOTIFS"; exit 1; }

    # Live under-voltage (0x1) fires once, not on repeat
    check_throttled "0x10001"
    [ "$NOTIFS" = "Weak power supply" ] || { echo "FAIL: expected 'Weak power supply' on 0x10001, got: $NOTIFS"; exit 1; }
    NOTIFS=""
    check_throttled "0x10001"
    [ -z "$NOTIFS" ] || { echo "FAIL: powerwatch spammed on repeated 0x10001: $NOTIFS"; exit 1; }

    # Active throttling (0x4) fires 'Running hot' once
    check_throttled "0x4"
    [ "$NOTIFS" = "Running hot" ] || { echo "FAIL: expected 'Running hot' on 0x4, got: $NOTIFS"; exit 1; }
    NOTIFS=""
    check_throttled "0x8"
    [ -z "$NOTIFS" ] || { echo "FAIL: powerwatch spammed while still hot on 0x8: $NOTIFS"; exit 1; }

    # Sticky throttling occurred (bare hex 40000 without 0x) fires once after reset
    # These globals are consumed by check_throttled() from the sourced powerwatch script.
    # shellcheck disable=SC2034
    uv_prev=0
    # shellcheck disable=SC2034
    uv_ever_prev=0
    # shellcheck disable=SC2034
    hot_prev=0
    # shellcheck disable=SC2034
    hot_ever_prev=0
    check_throttled "40000"
    [ "$NOTIFS" = "Thermal throttling occurred" ] || { echo "FAIL: expected 'Thermal throttling occurred' on 40000, got: $NOTIFS"; exit 1; }

    # Invalid input returns non-zero without crashing
    if check_throttled "not-hex"; then
        echo "FAIL: powerwatch accepted invalid input"
        exit 1
    fi
)

echo "=== All test harness assertions PASSED successfully! ==="
