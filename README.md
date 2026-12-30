# Agneta

A password manager for the desktop, written in Free Pascal with Lazarus.
The vault is one encrypted file that travels with the program. Logins are
offered beside a password box when it gets the focus, and a global hotkey
brings up the assistant anywhere else; user name and password are dragged
into the form, or typed by a second hotkey.

Agneta is young, and nobody outside the project has checked its security yet.
Keep a copy of important passwords elsewhere too.

## What it does

- **Window**: the size of a phone, one screen at a time: search and list,
  the entry, settings. User name, password, one-time code and address have
  a button that copies with a click and drags into other programs.
- **Vault**: logins and notes with folder, favorite, notes, attachments and
  one-time codes (TOTP), bank cards with their security code, and people
  with name, address, phone and email. Each entry keeps its earlier values, and a deleted
  one stays in the trash for 30 days, to be restored or removed for good.
  With "Add to Agneta Vault" in the file manager's menu (Linux and Windows,
  turned on in the settings), a file goes into a new entry or one you open.
  Once it reads back from the vault the same, byte for byte, Agneta offers to
  delete the original. That is a plain delete, not a shredding.
  Agneta locks when the screen locks, the
  computer sleeps or another user takes over (Linux), and after a time you
  set; that time is off at first. It takes a copied password off the
  clipboard and asks programs that keep a history to leave it out.
- **LastPass import**: reads the CSV export, notes of several lines included.
  After saving, the vault is read back from disk and every field compared
  with the export; anything that differs is listed. Columns Agneta has no
  field for are kept with the entry. LastPass leaves attachments out of the
  export: save them there and attach them here. LastPass exports its bank
  cards and addresses as notes; Agneta brings them in as bank cards and people.
- **Export**: writes everything as a CSV file with LastPass's columns, or as
  Bitwarden's JSON with folders, earlier passwords and other fields, and the
  attachments into a folder. It asks for the master password, says what the
  chosen format has no place for, and compares the file with the vault. The
  export is not encrypted.
- **Audit**: passwords used twice, weak ones, and ones older than a set
  number of years. It runs on this computer only.
- **Changing passwords**: the key in the audit list opens the page where a
  site lets you change that password. It comes from a list Apple keeps, or
  the site is asked: the standard address for it, then links on its pages.
- **Back**: the back button of the mouse and Escape go back a page.
- **New passwords at the box**: at a password box on a web page Agneta also
  offers to make a new password. It is kept in the vault first, then typed into
  the box and the one that asks to repeat it. Later, at the same site, Agneta
  offers to save the login. The last 50 are listed under Password generator,
  with the site and the time, and can be copied, saved as a new login or put
  into one that is there.
- **Site icons**: when switched on in Settings, each site is asked for its own
  icon, over https, and it is shown in the list on computer and phone. No icon
  service is asked, as that would learn which sites you use. Sites in your own
  network are left out.
- **Known leaks**: click an email address to see which leaks it turned up in.
  The free services XposedOrNot and LeakCheck are asked; the first gets the
  address, the second the first 24 characters of its SHA-256. Nothing is looked up without a click,
  and the answers are kept in the vault.
  haveibeenpwned.com opens in the browser, as its own lookup costs money.
- **Unlocking with the phone** (Linux and Windows, Android 12 or later): the app in
  `android` opens the vault with a fingerprint or face, over Bluetooth, without a
  server. Phone in the menu has it all in one window: bring the app to the
  phone, connect the two, and keep the passwords on both the same. With
  `agneta.apk` beside the program the phone gets the app by a QR code, from
  the computer itself. The computer answers on port 28461 (TCP) while that
  code is shown, so a firewall has to let it through. That download is not
  encrypted, so do it in a network you trust. Later versions go over
  Bluetooth: Agneta says when the phone has an older one and sends the new one
  at a click, and you confirm it on the phone. The master password always
  works too.
- **Passwords on the phone**: if you want, the phone keeps a copy of the
  locked vault file. It opens with the fingerprint or face, or the master password, to
  browse by folder, search, copy, open web sites, and to add and change
  entries. A long press on an entry in the list copies its user name or
  password without opening it.
- **A phone without a computer**: the app makes a vault of its own, opens it
  with the master password, a fingerprint or recovery words, and has the
  generator, the audit and the LastPass import. It asks for a saved copy from
  time to time, as the phone has the only one. A computer can be connected
  later. Another vault never takes the place of this one without asking.
- **Logins filled in on the phone**: as Android's autofill service the app
  fills in user name, password and one-time code in apps and in the browser,
  after a tap on its line under the box and your fingerprint or face. "Fill in logins" in
  its menu leads through the settings of Android and the browser. Brave is
  the one it was tried with; browsers from Chrome's family have a switch for it. At a
  sign-up it makes a new password and saves it first, and a login you typed
  yourself it offers to keep. A browser is believed about the page it shows
  only when its signature is known. In an app you pick the login the first
  time, and the app is remembered by its signature. A web page inside another
  app is never filled in without asking.
- **Sync with the phone**: over Bluetooth, without a server, while Agneta is
  unlocked and the phone is near. The computer calls after each change and
  every ten minutes, or at Sync now in the phone window, where syncing can be
  turned off too. Changes from both sides are merged value by value: a new
  password from the phone and a new note
  from the computer both stay. When the same value was changed on both, the
  later one wins and the other goes to the history. Attached files go along
  both ways, each still sealed with its own key. On the phone, pictures and
  text open inside Agneta; another kind of file opens in an app you choose,
  after a word that this app can read it. A photo or document shared to
  Agneta from another app goes into a new entry or one you tap, as it is,
  after the vault is unlocked; the original stays where it was.
- **Several phones**: a computer can know more than one phone. Each unlocks it
  and keeps the passwords the same, and a change on one reaches the others
  through the computer. A phone you still have can be disconnected by itself;
  for a lost one the vault gets a new key.
- **Several computers, one phone**: each computer has its own connection to the
  phone, and the phone carries the vault from one to the next. It never goes
  over the Internet. On a new computer, start Agneta and choose "Copy my
  vault from my phone...", compare the six digits and use your fingerprint
  or face. The phone then asks whether that computer may open your passwords;
  allow it, and no master password is needed there. Two computers that are near the phone at the same time follow
  each other within seconds. After a new master password, connect the phone
  again on that computer; the others ask for the new one once.
- **Updates**: when it starts, and every six hours after that, Agneta asks tonystone.us whether there is a newer
  version. The request says which version of Agneta asks and on which system,
  and nothing else. A switch in Settings turns it off, and "Check for
  updates" in the menu asks at once. Nothing is installed before you say so, and
  only with the right signature. The new app for the phone comes along: the
  phone never goes on the Internet, and "Check for updates" in its menu asks
  the computer instead.
- **Encryption**: the vault is sealed twice, with AES-256-GCM and then with
  ChaCha20-Poly1305 around it. Each has a 256-bit key of its own, so one of the
  two could fail and the vault would still be shut. Attachments and the log are
  sealed the same way. Argon2id (6 passes, 256 MB, 4 lanes) turns the master password into what
  opens the random key behind both. A wrong password or a changed file is refused. A new
  master password makes a new key and shuts the phone out. A forgotten
  master password cannot be recovered, unless you made recovery words. Phone and computer pair with P-256 and
  ML-KEM-1024 together, so a quantum computer cannot open a recording later either.
- **Recovery words**: off until you turn them on in Settings. Agneta shows 24
  words once, as Bitcoin wallets do, and you write them on paper; three of
  them are asked back before they count. They open the vault when the master
  password is forgotten, and then a new one has to be chosen. Agneta does not
  keep the words. Whoever has them and a copy of the vault gets in, so keep
  the paper away from any USB stick with the vault on it. New words, or none,
  can be had at any time, with a new key for the vault too when the old
  paper may have been seen. A new master password takes the words away.
- **Saving**: the new file is written beside the old one, read back, and only
  then takes its place. The last 10 versions and one for each of the last 30
  days are in `vault/vaultbackups`. A backup opens with the master password it was
  saved with, or with the phone that was set up then. A file that a sync or
  another copy of Agneta changed meanwhile is not replaced without asking. A vault from an earlier Agneta is converted on the first
  unlock, and the old file is kept there too.
- **Revisions**: the line at the bottom shows the number of the vault, which
  goes up with each save, and four characters that stand for its contents, as
  in "Revision 412 · 7F3A". The phone shows them too: the same on both means
  the same passwords on both.
- **Log**: a click on that line, or Log in the menu, shows what Agneta did:
  unlocking, wrong passwords, which entries a save changed, calls to the
  phone, exports. It names entries and never their values, keeps the last
  1000 lines and is encrypted too, in `vault/vault.log`.
- **In the tray**: only one Agneta runs; starting it again brings up the
  one there is. Closing the window leaves it in the tray, and a double click
  on the icon opens it again. It can start with the desktop. Settings also
  makes it the program for vault files.
- **On a USB stick**: the programs for Linux, Windows and macOS can sit
  together on one stick and share its vault, so the stick works on any of
  them. Each computer keeps its own place for the window. Pulled out while
  Agneta runs, the stick takes nothing along that was open: Agneta clears the
  clipboard and ends. On Linux and macOS it can start when the stick goes in
  (Settings); Windows has no such start for a program on a stick.
- **Memory**: memory that Agneta gives back is wiped first, and it leaves no
  crash dump. On Linux and macOS other programs of the same user cannot read
  its memory. On Linux it stays out of swap when the system allows that much
  memory to be held.
- **Logins by themselves**: when a login box gets the focus, Agneta puts a
  frame around it and a panel with the logins for it beside it. A click types the login in, on a
  web page the user name and the password, whichever box you were in. The
  eye shows the password first, and the button after it opens the entry.
  The browser's own list of suggestions is closed meanwhile (X11). Web pages are told apart by
  their address, never by their title. A login saved for a neighbor under the
  same name says so, and a page without encryption is not offered a login
  saved for one with it. With no login for a site, one for the same name under
  another ending is shown with a question mark, and offered there only after
  you agree: such names are also what fake sites use.
- **Agneta Anywhere** (Android): the phone types into a computer that has no
  Agneta. It is a Bluetooth keyboard there, so nothing is installed and nothing
  goes over a clipboard. Put the cursor into the box and tap the keyboard
  beside the user name, the password, the code or the address. A new
  computer is paired first, with "Type on a computer as a keyboard..." in the menu, and
  your own stays paired. A long press picks another computer.
  The computer has to be set to an American keyboard. The phone is a keyboard
  only while the app is in sight. Not every phone's maker leaves this in.
  Only Bluetooth's own encryption protects the typing, not Agneta's, and an app
  cannot demand the strongest kind. Agneta warns the first time on a computer.
  From Android 16 QPR2 on it can look: it types nothing over an unencrypted
  connection and warns each time about a weak one.
- **Locks when the phone goes away** (Linux and Windows, an option in Settings): while the
  vault is open Agneta keeps a connection to the phone. When the phone stays out
  of reach for half a minute, the vault locks, however it was unlocked. It goes
  faster when the phone notices it is being carried and its signal fades;
  Windows does not report the signal strength, so there the connection has to break first.
  Bluetooth reaches through walls, so this does not replace the screen lock. A
  change on the phone also comes over at once this way.
- **One-time codes**: the six digits many sites ask for after the password, as
  Google Authenticator and Aegis make them, with no server. When a page shows
  its QR code and you click the box for the digits, Agneta offers to keep the
  code with the login and types the digits, and at every later sign-in it
  offers them by itself. The page "One-time codes" lists all of them, scans a
  QR code on the screen, and reads pictures and the exports of Aegis, andOTP
  and Google Authenticator (its QR code for moving codes). On the phone codes
  are shown and copied, not scanned yet.
- **Signing up**: the same panel opens a small window beside the browser to
  choose a new password: its strength, its length, with symbols or without.
  "Use it" types it into both boxes of the page. The window follows the
  browser, takes the user name from the page, and has the password at hand
  when the form comes back empty. Title and address can be changed there. Once
  the form was sent it asks whether the account was made; with "Not yet" it
  stays, and the next login page gets the new login to try, also when that
  page is at another address. A password of your own has to be typed there
  once more, as browsers do not tell what is in a password box.
  Agneta waits for the desktop's accessibility service to report the box
  and uses no processor time meanwhile. On Linux, Windows and macOS; the
  browsers it was tried with are listed under "Tried on". On Linux the
  Chrome family has to be started with an option for this, and Firefox with
  the desktop's accessibility turned on or a setting of its own: Settings,
  "Set up the browsers", adds it to your menu entries and desktop shortcuts
  and takes it out again. Agneta says so when a browser runs without it.
  The same goes for the sign-in window of Steam on Linux.
  Windows needs nothing. On macOS Agneta asks once for the Accessibility
  permission (System Settings, Privacy & Security).
- **Logins you type yourself**: when you sign in on an encrypted page with a
  login the vault does not have, Agneta offers to save it once the page let
  you in. The user name comes from the page; the password is typed once more,
  as browsers do not tell what is in a password box. It also asks when the
  password is not as long as the saved one. While the vault is locked, a small
  notice offers to unlock it; the site and the user name wait in memory for
  that, 15 minutes at most, and are never written anywhere. "Not for this
  site" ends the questions and the offers for a site, in every copy of the
  vault; Settings, "Sites not asked about", lists those sites and takes them
  back.
  Pages without encryption are left out, unless Settings says to offer
  there too, for a router or another device at home.
- **Assistant**: a hotkey opens a small window beside the active one, with
  a search box and your logins. The ones for the page you are on, or used
  in this program before, come first. Agneta remembers the program when you
  drag a login into it or type it by the hotkey; the entry's menu lists
  those programs and takes them out again. Browsers are never remembered,
  as there the address of the page decides.
- **Generator**: length, character classes, your own symbol set, no
  look-alike characters, no repeats; a reshuffle button and a strength
  meter. A hotkey generates a password without opening the window and
  another types it where the caret is.
- **On disk**: if the vault file changes while it is open, by a sync or
  another copy of Agneta, a strip asks whether to load it or keep yours.

## When the computer dies

The phone has the whole vault, still locked with the master password. To bring
it to a new computer:

1. On the phone, choose **Save a copy of the vault...** in the menu and put it
   on a USB stick, in a cloud drive, or anywhere the new computer can reach.
2. Install Agneta on the new computer. Its first screen offers **Bring my vault
   from a saved copy...**: choose the file.
3. Type the master password, or use the recovery words if it is forgotten.
   Then connect the phone again under Phone in the menu.

On Linux and Windows the phone can also hand it over by Bluetooth: **Copy my vault
from my phone...** on the same first screen. A file from the computer's
own `vault/vaultbackups` folder works the same way. Attachments live beside the vault
on the computer and are not on the phone, so only a backup of that folder
brings them back.

## Next to the others

How Agneta compares with the big names. Prices are the list prices of late
2026 in US dollars, rounded; plans, prices and features change often, so
check them before you choose. ✓ yes, ◐ partly or on some plans,
✗ no. KeePassXC counts KeePassDX or Keepass2Android on the phone.

| | Agneta | LastPass | 1Password | Bitwarden | KeePassXC | Proton Pass | Dashlane | Enpass |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| A year, for one person | free | $36 | $48 | free, or $20 | free | free, or $24 to $60 | $60 | $24 |
| Open source | ✓ | ✗ | ✗ | ✓ | ✓ | ✓ | ✗ | ✗ |
| No account, no server | ✓ | ✗ | ✗ | ◐ | ✓ | ✗ | ✗ | ✓ |
| Sync without the Internet | ✓ | ✗ | ✗ | ◐ | ◐ | ✗ | ✗ | ✓ |
| Linux app | ✓ | ✗ | ✓ | ✓ | ✓ | ✓ | ✗ | ✓ |
| Windows and Mac apps | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ◐ | ✓ |
| Android app | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| iPhone app | ✗ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Fills logins in the browser | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Fills logins on the phone | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| One-time codes (TOTP) | ✓ | ◐ | ✓ | ◐ | ✓ | ✓ | ✓ | ✓ |
| Passkeys | ◐ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Notes and attachments | ✓ | ✓ | ✓ | ✓ | ✓ | ◐ | ✓ | ✓ |
| Weak and reused passwords found | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Leaked logins checked | ◐ | ✓ | ✓ | ◐ | ◐ | ✓ | ✓ | ✓ |
| Earlier passwords and trash | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Unlock with fingerprint or face | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Phone unlocks the computer | ✓ | ✗ | ✗ | ◐ | ✗ | ✗ | ✗ | ✗ |
| Locks when the phone walks away | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ |
| Phone types into any computer as a keyboard | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ |
| Hardware key (YubiKey) | ◐ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ |
| Sharing and emergency access | ✗ | ✓ | ✓ | ✓ | ◐ | ✓ | ◐ | ◐ |
| Bank cards and addresses filled in | ✗ | ✓ | ✓ | ✓ | ◐ | ✓ | ✓ | ✓ |
| Imports from other managers | ◐ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Outside security audit | ✗ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

Agneta fills logins without a browser extension, on Linux, Windows and macOS. Its import is
from LastPass and is checked field by field against the export. Attachments
stay on the computer they were added on for now. The phone app keeps passkeys.
A security key such as a YubiKey opens the vault on Linux, and on the phone when
it is held to it (NFC); Windows and macOS come later. Bank cards and addresses can be stored and copied, not filled in yet.

### How the vault is locked

| | Key from the master password | Cipher | Besides |
|---|---|---|---|
| Agneta | Argon2id, 256 MB, 6 passes | AES-256-GCM inside ChaCha20-Poly1305, each with its own key | Phone link: P-256 and ML-KEM-1024 together |
| LastPass | PBKDF2-SHA256, 600,000 rounds | AES-256-CBC | Older accounts can have far fewer rounds |
| 1Password | PBKDF2-SHA256, 650,000 rounds, plus a 128-bit Secret Key | AES-256-GCM | The Secret Key never leaves your devices |
| Bitwarden | PBKDF2-SHA256, 600,000 rounds, or Argon2id, 64 MB, 3 passes | AES-256-CBC with HMAC-SHA256 | |
| KeePassXC | Argon2d or Argon2id, 64 MB, passes tuned to 1 second | AES-256, ChaCha20 or Twofish, one of them | Key file and YubiKey optional |
| Proton Pass | bcrypt for the sign-in | AES-256-GCM, keys sealed with OpenPGP | |
| Dashlane | Argon2d, 32 MB, 3 passes | AES-256-CBC with HMAC-SHA256 | |
| Enpass | PBKDF2-SHA512, 320,000 rounds | AES-256 (SQLCipher) | |

What that means for somebody who stole the vault file and guesses the
password:

- **Guessing is slowest with Agneta.** PBKDF2 runs fast on graphics cards,
  because it needs almost no memory. Argon2 needs memory for every guess, and
  Agneta asks for 256 MB: four times the default of KeePassXC and Bitwarden's
  Argon2, eight times Dashlane's. A guess that costs little with LastPass,
  Bitwarden's default or Enpass costs a lot more with Agneta.
- **1Password is out of reach for guessing.** Its Secret Key adds 128 random
  bits that are not in the stolen data, so the master password alone does not
  open it. Agneta has nothing like that yet; the master password is the lock,
  so make it a long one.
- **The ciphers are all strong.** Nobody can break AES-256 today. Agneta seals
  twice, with two unrelated ciphers, so the vault still holds if one of them
  falls one day. KeePassXC lets you pick one of three, the others use AES
  alone.
- **The link to the phone** mixes a classic key exchange with a post-quantum
  one, so a recording of it stays shut as long as either one holds.
- **What Agneta lacks** is an outside audit. Strong math does not prove the
  code around it has no mistakes.

## Building

The project needs these packages registered with Lazarus:
[LazInk](https://github.com/TonyStone31/LazInk),
[LazHIDControl](https://github.com/TonyStone31/LazHIDControl),
[InfoBarToast](https://github.com/TonyStone31/InfoBarToast),
[FileEye](https://github.com/TonyStone31/FileEye),
[FileAss](https://github.com/TonyStone31/FileAss),
[CrossDragDrop](https://github.com/TonyStone31/CrossDragDrop),
[HotKeyBox](https://github.com/TonyStone31/HotKeyBox),
[Houston](https://github.com/TonyStone31/Houston)
and CryptoLib4Pascal with its HashLib4Pascal and SimpleBaseLib4Pascal.
Open `agneta.lpi` in Lazarus, or run `./build.sh`, which calls `lazbuild` (set `LAZARUS_DIR` to the Lazarus
source tree, and pass `--pcp=<directory>` when the packages are registered
in a separate configuration). The program is `bin/agneta` then.

| Folder | What is in it |
|---|---|
| `src` | the units and forms of the desktop program |
| `android` | the phone app; its vault code is `src` again |
| `images` | icons and pictures |
| `bin` | the built program, with the phone app beside it |
| `dist` | packages made by `./release.sh` |

Agneta keeps its files in folders beside the executable:

| Folder | What is in it |
|---|---|
| `vault` | the vault (`vault.agneta`), its log, a `phone*.key` for each phone, the attachments (`vaultattachments`) and the backups (`vaultbackups`) |
| `settings` | the settings, the same on every computer |
| `computers` | one small file for each computer, with the place of the window there |
| `logs` | the diagnostic log, which holds no passwords, names or sites |

Attachments are encrypted files of their own: copy the whole folder along
with the vault.

Linux (GTK3) is where it is used every day; Windows and macOS builds come
from the same sources (`lazbuild --os=win64 --cpu=x86_64 agneta.lpi` here,
and `lazbuild agneta.lpi` on a Mac, which makes `Agneta.app`). The window,
hotkey and typing code is LazHIDControl's.

## What is checked

Automated checks cover the parts without a window: the generator, the vault
file, backups, attachments, the LastPass import, the export, bank cards,
one-time codes, the audit, and the matching of logins to web sites and programs. They use made-up data.

## Tried on

By hand: Linux with GTK3 on X11, a Windows 11 laptop, macOS 15 in a
virtual machine with an Intel processor, and a Samsung phone with
Android. The automated checks run on all three desktops too. ✓ works,
✗ not there yet, an empty cell has not been tried.

| | Linux | Windows 11 | macOS 15 |
|---|:-:|:-:|:-:|
| The automated checks pass | ✓ | ✓ | ✓ |
| A new vault, logins, notes, the generator | ✓ | ✓ | ✓ |
| Bank cards and people | ✓ | ✓ | |
| Locks and opens with the master password | ✓ | ✓ | ✓ |
| Locks with the screen | ✓ | ✓ | ✓ |
| Locks when the computer sleeps | ✓ | | |
| Recovery words | ✓ | ✓ | ✓ |
| Global hotkeys | ✓ | | ✓ |
| Icon in the tray or menu bar | ✓ | | ✓ |
| Dark mode | ✓ | ✗ | ✓ |
| Logins offered at the login box of a web page | ✓ | ✓ | ✓ |
| User name and password filled in | ✓ | ✓ | ✓ |
| A new login offered for saving once the form is sent | ✓ | ✓ | ✓ |
| One-time code boxes recognized and filled | ✓ | ✓ | ✓ |
| A new password made and filled in on sign-up pages | ✓ | ✓ | ✓ (Safari) |
| The phone unlocks the computer | ✓ | ✓ | ✗ |
| Locks when the phone walks away | ✓ | ✓ | ✗ |
| The phone types into it as a keyboard | ✓ | ✓ | |
| Updates itself | ✓ | ✓ | ✓ |
| Runs from a USB stick | ✓ | ✓ | |
| Starts when the stick goes in | ✓ | ✗ | |
| Pulling the stick out ends it | ✓ | | |

The browsers, with logins offered, filled, saved and one-time codes, and Steam:

| | Linux | Windows 11 | macOS 15 |
|---|:-:|:-:|:-:|
| Brave | ✓ | ✓ | ✓ |
| Chrome | ✓ | ✓ | ✓ |
| Chromium | ✓ | | |
| Edge | ✓ | ✓ | ✓ |
| Firefox | ✓ | ✓ | ✓ |
| Opera | ✓ | | |
| Safari | | | ✓ |
| Steam's own window, logins offered and filled | ✓ | | |
| Vivaldi | ✓ | ✓ | |

The phone app was tried on a Samsung phone with Android: it opens the
vault, fills logins in other apps, unlocks the computer and types into it.

## Not done

- Logins are not offered by themselves in terminals. The hotkey works
  everywhere.
- The phone does not connect to a Mac over Bluetooth yet.
- The Windows and macOS builds are not signed, so Windows SmartScreen and
  macOS Gatekeeper warn the first time. Apple silicon has not been tried.
- Global hotkeys are not available on Wayland sessions yet; LazHIDControl
  is where that work goes.

## The phone app

`android` has a Kotlin project without libraries besides Android's own; the
vault is opened by the Pascal code of the desktop. `./build-vault.sh` compiles
that for the phone and says what it needs. `./make-release-key.sh` makes the
signing key once, in a folder outside the project (`AGNETA_SIGNING_DIR`), and
`AGNETA_SIGNING` names its `signing.properties` when `./gradlew assembleRelease`
builds the app. `./build.sh`
packs it into the program when there is an `fpcres` (set `FPCRES` to one that is
not on the path), and the program puts it beside itself as `agneta.apk` when it
is needed.

## License

[0BSD](LICENSE). CryptoLib4Pascal and its libraries are MIT, and so is the
list in `src/apple`, which is Apple's ([its license](src/apple/LICENSE)).
The word list for the recovery words is the English list of BIP-39.

Agneta collects nothing about the people who use it. The
[privacy policy](https://tonystone.us/agneta/privacy/) lists every time it
goes on the Internet.
