# Hardware Verification Checklist

Use this checklist to verify a freshly built `out/KatoyOS-*.img.xz` image on a **Raspberry Pi 3 Model B** before a release.

---

## 1. Flashing & Boot Splash

- [ ] Flash `out/KatoyOS-*.img.xz` to a microSD card using [Raspberry Pi Imager](https://www.raspberrypi.com/software/) (**Use custom**).
- [ ] Insert the microSD card into the Pi 3B, connect HDMI, keyboard, mouse, and a 5V / 2.5A power supply, then power on.
- [ ] Confirm the **Plymouth** boot splash appears cleanly during startup without kernel text scrolling over it.

---

## 2. Auto-Login & Welcome Wizard

- [ ] Confirm the system auto-logins to the LXQt desktop as user `katoy`.
- [ ] Confirm the `katoy-welcome` wizard launches automatically on first boot.
- [ ] Complete all wizard steps:
  - [ ] **Network:** Connect to Wi-Fi or verify Ethernet connectivity.
  - [ ] **Region:** Set timezone and locale.
  - [ ] **Keyboard:** Select keyboard layout and verify typing.
  - [ ] **Password:** Change the default `katoy` user password.

---

## 3. Memory & Zram

Open a terminal and verify idle memory usage and zram swap:

- [ ] **Idle RAM (`< 400 MB`):**
  ```bash
  free -m
  ```
  Confirm used memory at idle is under `400 MB`.
- [ ] **Zram active:**
  ```bash
  swapon --show
  ```
  Confirm a `/dev/zram*` swap device is listed and active.

---

## 4. Hardware & Peripherals

- [ ] **Display output (1080p):** Connect a 1920x1080 HDMI monitor and verify native resolution, scaling, and desktop rendering.
- [ ] **Display output (non-1080p):** Connect a non-1080p monitor (e.g., 720p or 1366x768) and verify the desktop adapts cleanly without clipping or overscan issues.
- [ ] **Audio output:** Play a test sound or video and confirm audio works over HDMI and/or the 3.5mm jack.
- [ ] **Wi-Fi:** Confirm wireless networks scan, connect, and pass traffic (`ping -c 3 1.1.1.1`).
- [ ] **Bluetooth:** Confirm Bluetooth adapter is up (`bluetoothctl show`) and can scan for nearby devices.

---

## 5. KatoyOS Tools Sanity Checks

- [ ] **`katoy-browser`:** Launch `katoy-browser` from the menu or terminal and verify a webpage loads.
- [ ] **`katoy-update`:** Run `katoy-update` (or check its status) and confirm it executes without errors.
- [ ] **`katoy-powerwatch`:** Confirm `katoy-powerwatch` is running and reports no unexpected undervoltage/throttling errors on a proper 5V / 2.5A supply.
