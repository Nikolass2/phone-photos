# Photos: phone ⇄ PC

Send photos and videos between a Windows PC and a phone (**iPhone or Android**) over your home Wi-Fi, in **original quality**. No cloud, no cables, no app on the phone: just scan a QR code.

- **PC → phone:** drag photos onto the **To phone** icon, scan the QR code, save.
- **Phone → PC:** open **From phone**, scan the QR code, pick photos, done.
- Files go straight across your local network, byte for byte. Nothing is uploaded to the internet.
- No admin rights, nothing to install on the phone, about 80 KB.

> **Note:** Android support has not been tested on a real device yet. It should work the same way, but if something goes wrong, please open an issue.

## Download

Get **PhonePhotos-Setup.exe** from the [latest release](../../releases/latest) and run it.

> The installer is not code-signed, so Windows SmartScreen may show *"Windows protected your PC"*. Click **More info → Run anyway**.

After installing you get:

| Where | What |
|---|---|
| Desktop | **To phone** and **From phone** icons |
| Right-click → Show more options → Send to | **To phone** |
| Start menu | **Photos phone-PC** folder |

## How to use

**Before you start:** the phone and the PC must be on the **same Wi-Fi network**. The first time, Windows asks whether PowerShell may use the network. Click **Allow**, and if your network is marked *Public*, tick that box too.

### From the PC to the phone

1. Select photos in File Explorer and drag them onto the **To phone** desktop icon.
   (Or double-click the icon and pick files.)
2. A page with a QR code opens on the PC. Point the phone camera at it and tap the link.
   On Android you can also use Google Lens.
3. Save the photos:
   - **iPhone:** touch and hold a photo → **Save to Photos**. Videos: tap **Download** (they go to Files → Downloads).
   - **Android:** tap **Download all**. The files appear in Downloads and in Gallery / Google Photos.

### From the phone to the PC

1. Double-click **From phone** on the desktop. A QR code appears.
2. Scan it with the phone and tap **Choose photos and send**.
3. Photos are saved to **Pictures → From phone** on the PC. The page has a button to open that folder.

Keep the phone screen on while sending. Locking it stops the upload.

The transfer stops when you click **Done, stop**, or by itself after 15 minutes of inactivity.

## Good to know

- **Quality:** files are sent exactly as they are, with no recompression on the PC side. When sending *from* an iPhone, iOS itself may convert HEIC to JPEG or compress videos before the browser gets them. That happens on the phone and is outside this tool's control.
- **Privacy:** each session uses a new random link, so other devices on the network can't guess it. The server only runs while the QR page is open, and only on port `8765`.
- **Saving many photos on iPhone:** they have to be saved one by one, because iOS allows "save all" only for HTTPS sites.
- **VPNs** such as Radmin, Tailscale and ZeroTier are skipped automatically, and the real Wi-Fi address is used.

## Uninstall

**Settings → Apps → Installed apps → Photos: phone ⇄ PC → Uninstall.**
Photos you received stay in your Pictures folder.

## How it works

The app is a small PowerShell script (`send.ps1`) that starts a tiny web server on your PC and shows a QR code with its local address. The phone opens that address in its browser:

- `pc.html` is the page shown on the PC: the QR code (generated locally, no internet needed), the list of received files and the stop button.
- `phone.html` is the page shown on the phone: the photo gallery with download buttons and the upload button.

The installer (`installer/Setup.cs`) is a small C# program. It copies these files to `%LOCALAPPDATA%\Programs\PhonePhotos`, creates the shortcuts and registers an uninstall entry. Everything is per-user.

## Build from source

You need only Windows 10/11. The C# compiler that ships with Windows (.NET Framework 4) is enough:

```powershell
powershell -ExecutionPolicy Bypass -File installer\build.ps1
```

The installer is written to `dist\PhonePhotos-Setup.exe`.

Installer options:

| Command | Action |
|---|---|
| `PhonePhotos-Setup.exe` | install |
| `PhonePhotos-Setup.exe /quiet` | install without dialogs |
| `uninstall.exe /uninstall` | uninstall (from the install folder) |
| `uninstall.exe /uninstall /quiet` | uninstall without dialogs |

## Project layout

```
send.ps1            web server + QR page launcher
phone.html          page shown on the phone
pc.html             page shown on the PC (QR code)
installer/
  Setup.cs          installer / uninstaller
  build.ps1         builds dist/PhonePhotos-Setup.exe and app.ico
```
