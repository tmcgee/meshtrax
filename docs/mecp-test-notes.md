Test build of MeshTrax for Android, iPhone, Mac, Linux and Windows, with MECP (Mesh Emergency Communication Protocol) messages. Not an official MeshTrax release.

## Install

For Android, Linux and Windows, pick the file for your device from the assets below. iPhone and Mac use TestFlight. Connect to your radio as you would with MeshTrax. Close regular MeshTrax first, since only one app can use the radio at a time.

### Android

- Needs a 64-bit (arm64) phone. Download `meshtrax-mecp-TAG-arm64.apk` and open it. Allow installs from your browser or file manager if Android asks.
- It installs beside regular MeshTrax as **MeshTrax MECP**, with its own settings and messages. Your regular MeshTrax is not changed.

### Linux

- Needs a 64-bit system: `uname -m` prints `x86_64` (Intel or AMD PC) or `aarch64` (Raspberry Pi and other 64-bit ARM). Take `meshtrax-mecp-linux-x64-TAG.zip` or `meshtrax-mecp-linux-arm64-TAG.zip` to match. Built on Ubuntu 22.04, so it needs Ubuntu 22.04, Debian 12, Fedora 36 or newer.
- Unzip it into a folder of its own, then run `./meshtrax` in that folder.
- For a USB-serial radio, add yourself to the `dialout` group: `sudo usermod -aG dialout $USER`, then log out and back in.

### Windows

- Download `meshtrax-mecp-windows-x64-TAG.zip`, unzip it into a folder of its own, and run `meshtrax.exe`.
- The build isn't signed, so Windows may say it protected your PC. Click **More info**, then **Run anyway**.

### iPhone and Mac

- Install through Apple's TestFlight app, not from the assets below. You need an invitation: ask the person who told you about this build.
- Needs iOS 16.4 or macOS 12, or newer.
- It installs beside regular MeshTrax as **MeshTrax MECP**, with its own settings and messages.
- If the assets include `meshtrax-mecp-ios-unsigned-TAG.ipa`, it is only for iDroid, which runs iPhone apps on Android. It won't install on a real iPhone.

### Desktop: shared messages

On Linux and Windows, MeshTrax MECP has its own settings, but it keeps messages, photos and maps in the same Documents folder as regular MeshTrax. If you also use regular MeshTrax on the same computer:

- **Never run both at the same time.**
- Back up `meshtrax.sqlite` in your Documents folder before you start.
- Expect each app to show the other's messages. Better still, test on a computer or user account without regular MeshTrax.

## Turn it on

Settings → Messaging → **Compose/expand MECP messages**. With it off, MECP lines stay plain text and the composer is hidden.

## Test safely

A real MECP MAYDAY or URGENT on a public channel sets off alarms in other people's apps (mesh-client sounds a siren). Please:

- Test on a **private channel** shared only with other testers.
- Or add a drill code: **D01** (This is a drill) or **D02** (This is a test). Drills never show as an SOS.
- If you send something by mistake, send **D04** (Ignore previous, sent in error). It cancels your earlier MECP card.

## What to try

1. **Compose:** in a chat, tap **+** → **MECP**. Pick a severity and codes, and optionally attach your location, set People and add text. Check the preview and the byte count, then Insert and Send.
2. **MAYDAY check:** a MAYDAY asks "Insert a MAYDAY?" and shows the exact line before it goes into the message box.
3. **Cards:** MECP lines from others show as cards. A MAYDAY with a position is an SOS, a MAYDAY without one or an URGENT is an alert, and SAFETY and ROUTINE are notices. People, ETA, time and callsign read in words.
4. **Acknowledge:** on someone else's MECP card, tap **Acknowledge**. It starts an R01 line that repeats their codes. It tells them their message was heard, not that help is coming.
5. **Other apps:** if you can, exchange lines with mesh-client, Wadamesh or the MECP web tool, and check that each reads the other's lines.

## Example: coffee and Acknowledge

A safe first test with two testers, A and B. ROUTINE lines never pin and never sound an alarm.

1. **A sends coffee:** tap **+** → **MECP**. Pick **ROUTINE**. Open category **C** and tap **C08** (Rendezvous at), then open category **L** and tap **L02** (Coffee). Leave the location off. In the extra text, type `@1000 Plaza`. The preview shows:

   `MECP/3/C08 L02 @1000 Plaza`

   Insert and Send.
2. **B sees a notice card:** "ROUTINE: Rendezvous at, Coffee" with "at 10:00" below it, then the raw line.
3. **B acknowledges:** tap **Acknowledge** on the card. The composer opens with the title **Acknowledge** and the line:

   `MECP/3/R01 C08 L02`

   Insert and Send.
4. **A sees the reply:** a notice card reading "ROUTINE: Acknowledged, Rendezvous at, Coffee".

MECP times have no date or time zone, so `@1000` means 10:00 on the sender's clock, with no day. For a meetup on another day, use a MeshTrax event instead.

## Known limits

- This test focuses on English and Spanish. MECP wording in other languages is included but hasn't been reviewed.
- Code meanings, severities and categories follow the app's language in German, Spanish, French, Italian, Japanese, Dutch, Polish, Portuguese, Russian, Slovak, Swedish, Ukrainian and Chinese, from MECP's own language packs. Bulgarian, Hungarian, Korean and Slovenian have no MECP pack yet and read in English.
- The words for people, ETA, time, callsign, language and app on cards are in Spanish and English; other languages read them in English for now.
- Messages are sent once, like any MeshTrax message. There are no automatic retries or repeating beacons.

## Report problems

Tell the person who gave you this build. Include what you sent or received (the `MECP/...` line), what you expected, and a screenshot if you can.
