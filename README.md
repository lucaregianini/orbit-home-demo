<div align="center">

# Orbit Home

**A smart home app for iPhone, iPad, Apple Watch and Mac, built on Home Assistant.**

![Swift](https://img.shields.io/badge/SwiftUI-iPhone_%C2%B7_iPad_%C2%B7_Watch_%C2%B7_Mac-F05138?logo=swift&logoColor=white)
![Home Assistant](https://img.shields.io/badge/Home_Assistant-REST_%2B_WebSocket-18BCF2?logo=homeassistant&logoColor=white)

![Home, rooms, scenes and the classic design](docs/images/iphone.png)

</div>

> [!NOTE]
> **This is a demo edition, made so I can share the project publicly.** It isn't what the app my family uses looks like. For privacy, I replaced the people, rooms, floor plan, device names, energy figures and all sample data with made-up ones, and left out the original history. The original app is private.

I built Orbit Home because my family needed one simple place to control a house full of devices from different brands. Everyone gets their own home screen, and it works on whatever they have nearby.

## What it does

- **A home screen for each person**, with their own room, favourites and scenes
- **A 3D floor plan** you can turn, zoom and tap to open a room
- **Climate, lights, TVs, a robot vacuum and a 3D printer** in one place
- **Energy estimates**, activity history and device health
- **Timed routines**, such as cooling a room for an hour before bed
- **Widgets, Control Center, Siri and Live Activities**
- **Two complete designs**, Classic and Nova, switchable in Settings

## On every screen

### iPad wall panel

A shared dashboard for the whole home, tuned to run smoothly on an older iPad.

![iPad wall panel](docs/images/ipad.png)

### Mac menu bar

![Mac menu bar panel](docs/images/mac.png)

### Apple Watch

A companion app with favourites, rooms and AC control. The iPhone sets it up, then it talks to Home Assistant directly. The source is in [`OrbitHomeWatch`](OrbitHomeWatch).

## How it works

```mermaid
flowchart LR
  V[SwiftUI screens] --> S[HomeStore]
  S -- commands --> A[REST API]
  A --> H[Home Assistant]
  H -- live changes --> W[WebSocket]
  W --> S
```

- **Taps feel instant.** The screen changes straight away, then rolls back if Home Assistant reports a failure.
- **Only useful updates.** Changes are filtered and grouped, so a chatty sensor doesn't redraw the whole app.
- **Credentials stay in the Keychain**, never in the code.
- **The floor plan is data.** Rooms are polygons drawn in SwiftUI's Canvas, with their own projection and hit testing.

| Folder | What's in it |
|---|---|
| `OrbitHome` | iPhone and iPad app |
| `OrbitHomeWidgets` | Widgets, controls and Live Activities |
| `OrbitHomeWatch` | Apple Watch app |
| `OrbitHomeMac` | Mac menu bar app |

## Try the demo

You don't need Home Assistant or any devices.

1. Open `OrbitHome.xcodeproj` in Xcode.
2. Choose the **OrbitHome** scheme and an iPhone or iPad simulator.
3. Run it. The app starts in demo mode with a fictional home.

To run it on a real device, set your own team and bundle IDs first.

## Known limits

- Device mappings are written for one home. Another home needs its own entity IDs in Settings.
- There are no automated tests yet.
- Energy numbers are estimates, not meter readings.

## How I built this

I decided what it should do and how it should look, wired up the real devices, and refined it with my family's feedback. I used AI coding assistants to write much of the code.

## Licence

[MIT](LICENSE)
