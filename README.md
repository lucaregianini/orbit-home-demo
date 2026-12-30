![Orbit Home on iPhone and iPad](docs/images/hero.png)

# Orbit Home

**One app that controls the whole house.** Lights, air conditioning, TVs, the robot vacuum and more, on iPhone, iPad, Apple Watch and Mac. It's built on [Home Assistant](https://www.home-assistant.io), the open-source smart home system.

> [!NOTE]
> **This isn't what the real app looks like.** I edited this version to make it public. For privacy, the people, floor plan, device names, energy figures and all other data are made up. The app my family uses is private.

## iPhone

<table>
<tr>
<td align="center"><img src="docs/images/iphone-home.png" width="200" alt="Home screen"><br><br><b>Home</b><br>Your room and favourites</td>
<td align="center"><img src="docs/images/iphone-rooms.png" width="200" alt="3D floor plan"><br><br><b>Rooms</b><br>A 3D floor plan you can turn</td>
<td align="center"><img src="docs/images/iphone-scenes.png" width="200" alt="Scenes"><br><br><b>Scenes</b><br>Many devices, one tap</td>
<td align="center"><img src="docs/images/iphone-settings.png" width="200" alt="Settings"><br><br><b>Settings</b><br>A profile for each person</td>
</tr>
</table>

There's a second complete design, Classic, which you can switch to in Settings.

<table>
<tr>
<td align="center"><img src="docs/images/iphone-classic-home.png" width="200" alt="Classic home screen"><br><br><b>Classic home</b></td>
<td align="center"><img src="docs/images/iphone-classic-settings.png" width="200" alt="Classic settings"><br><br><b>Classic settings</b></td>
</tr>
</table>

## iPad wall panel

A shared dashboard for the whole home, tuned to stay smooth on an older iPad.

![iPad wall panel](docs/images/ipad.png)

## Mac menu bar

![Mac menu bar panel with rooms, 3D printer and lights](docs/images/mac.png)

There are also widgets, Control Center buttons, Live Activities and an [Apple Watch app](OrbitHomeWatch).

## How it works

```mermaid
flowchart LR
  V[Screens] --> S[HomeStore]
  S -- commands --> H[Home Assistant]
  H -- live changes --> S
```

- **Taps feel instant.** The screen changes straight away and goes back if the command fails.
- **It stays live.** Changes arrive over a WebSocket, filtered so a busy sensor doesn't redraw the app.
- **The floor plan is just data.** Rooms are shapes drawn in SwiftUI, with my own 3D projection and tap detection.
- **Passwords stay in the Keychain**, never in the code.

## Try it

You don't need Home Assistant or any devices.

1. Open `OrbitHome.xcodeproj` in Xcode.
2. Choose **OrbitHome** and an iPhone or iPad simulator.
3. Run it. It starts in a made-up demo home.

## Known limits

- The device list is written for one home, so another home needs its own setup.
- There are no automated tests yet.
- Energy numbers are estimates, not meter readings.

## How I built this

I decided what it should do and how it should look, connected the real devices, and improved it with my family's feedback. I used AI coding assistants to write much of the code.

[MIT licence](LICENSE)
