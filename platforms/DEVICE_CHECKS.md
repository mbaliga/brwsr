# Device checks beyond Android

None of these has been run on a device. CI drives the real app on Linux, Windows and a Mac, and in the iPhone
simulator; what is left is what only a hand and a screen can tell.

## Ubuntu Touch

Install: copy the arm64 `.click` to the phone and open it, or `clickable install` from a computer.

1. **It starts.** A wall of sites, edge to edge, and the orb. Text is a normal size, not tiny or huge.
2. **A page opens.** Tap Wikipedia. It loads as a phone page and scrolls smoothly. If the page area stays black, the engine did not start: note the phone's name and version.
3. **The keyboard.** Tap the orb. The keyboard comes up and the address bar sits right above it. Type `moss`: suggestions appear.
4. **The orb.** Pull it left, right, down: back, forward, reload. Hold it, drag it to another corner: it stays there after a restart.
5. **Pinch.** On a page, close two fingers: the wall. On the wall, pinch: more or fewer to a row.
6. **Share.** Pull the orb up: the system's app chooser. Send the page to Messages.
7. **Files.** Download a picture: it asks, and on Save the chooser opens. On a site with an upload, choose a photo.
8. **Away and back.** Lock the phone for two minutes, unlock: the page is still there. Swipe brwsr away and open it: your pages are on the wall.

## Linux

Install: `sudo apt install ./brwsr_*.deb` on Ubuntu 26.04 or later.

1. **It starts** from the app grid with its icon, and the wall fills the window.
2. **Mouse.** Drag the orb left, right and down on a page: back, forward, reload. Up: "Address copied".
3. **Keys.** Ctrl L, type, Enter. Alt ↑ to the wall. Start typing there: the address bar opens with it.
4. **Ctrl and the wheel** on the wall: more or fewer to a row, and the tiles glide.
5. **Video.** Play one full screen. Escape leaves full screen only.
6. **Sign in somewhere.** It should fail or forget you. Orb, menu, This site, Allow cookies: now it holds after a restart.
7. **Default browser.** Choose brwsr in Settings. A link in another app opens as a new page in the brwsr already running.
8. **On Wayland with a scaled screen**, text and pages are sharp.

## Windows

Install: run the installer. Windows will warn that it doesn't know the publisher: More info, Run anyway.

1. It installs without asking for an administrator, and starts.
2. Orb by mouse and by touch, if there is a touch screen: all four pulls.
3. Two-finger pinch on the touchpad on the wall: more or fewer to a row.
4. A video plays, with sound. Some sites' videos may not: this engine has no H.264.
5. Settings, Default apps: brwsr is offered for web links. A link in Mail opens in it.
6. Sleep and wake: pages still work.
7. Uninstall from Settings: it goes, and is no longer offered.

## macOS

Install: open the disk image, drag brwsr to Applications. First start: right-click, Open, or allow it in System
Settings, Privacy & Security.

1. It starts, with its icon in the Dock.
2. ⌘L, ⌘T, ⌘W, ⌘[ and ⌘] do what they do in every Mac browser.
3. Pinch on the trackpad on the wall: more or fewer to a row.
4. The green button: full screen and back.
5. A link in Mail opens in brwsr once it is the default browser.
6. A video plays. Some sites' videos may not: this engine has no H.264.

## iPhone and iPad

Install: open `platforms/apple/brwsr.xcodeproj` in Xcode, set your team in `Config.xcconfig`, and run on the device.

1. **First start.** The wall under the clock, edge to edge, and the orb, as far from the side as from the bottom.
2. **The orb.** Left, right, down, up: back, forward, reload, share. Pulling down does not bring up the home gesture instead.
3. **Pinch in** on a page: the wall. Pinch on the wall: more or fewer to a row, with a click under the finger.
4. **The address bar** sits right above the keyboard, on iPhone and on iPad with a floating keyboard.
5. **Cookies.** Sign in somewhere: it forgets you. Allow cookies for the site: it holds after the app is swiped away.
6. **Downloads** ask, then appear in Files under brwsr.
7. **iPad:** rotate it, and use it in a narrow window beside another app: the wall and the menus still fit.
8. **Block lists.** Open Settings after a minute on Wi-Fi: tens of thousands of rules. The phone must not have stuttered while they were made.
