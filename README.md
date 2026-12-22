<div align="center">

<img src="docs/media/hero.svg" alt="Ses Ver — a phone under rubble sends acoustic chirps; the rescuer's phone shows the frame on a spectrogram, decodes the payload and warms up" width="100%">

<p>
  <img alt="iOS" src="https://img.shields.io/badge/iOS-Swift%20%2B%20SwiftUI-ff7a1a?style=for-the-badge&labelColor=0d0705">
  <img alt="Android" src="https://img.shields.io/badge/Android-Kotlin-ffd23f?style=for-the-badge&labelColor=0d0705">
  <img alt="Offline" src="https://img.shields.io/badge/network-not%20required-3ad1ff?style=for-the-badge&labelColor=0d0705">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-ff7a1a?style=for-the-badge&labelColor=0d0705">
</p>

<p><em>The name comes from the call rescuers shout over a collapsed building: "Can anyone hear me? Make a sound!"<br>
A phone under the rubble answers with a designed signal, and the rescuer's phone listens for it.</em></p>

</div>

<img src="docs/media/divider.svg" width="100%" alt="">

## What it is

**Research prototype · F0 field validation pending.** Ses Ver explores whether a phone can transmit a short acoustic signal through rubble. The Swift and Kotlin receivers can be tested with prerecorded samples. Detection range, locked-screen activation, battery endurance and location accuracy still need device or field evidence. Do not rely on this prototype in an emergency.

The [implementation and test plan](docs/uygulama-plani.md) tracks the remaining work. Signal v1 carries a session ID, optional group information, a last-touch time band and a battery band. The 72-hour target and backup alerts are experimental.

## Planned location experiments

The team plans to compare signal strength at several positions and test two-way acoustic ranging. The diagram shows the intended experiments.

```mermaid
flowchart LR
  V[Victim phone<br/>beacon · duty cycle] -- acoustic signal --> R[Rescuer phone<br/>detector]
  R --> HC[Hot-cold map<br/>SNR + ARKit position]
  R <--> BB[Two-way ranging<br/>BeepBeep · no clock sync]
  HC --> Z[Search area]
  BB --> Z
```

<img src="docs/media/divider.svg" width="100%" alt="">

## Honest by design

This is a life-safety domain, so the project is strict about what it claims:

- **No "this saves lives" promise** in any store text until field data supports it.
- **A whistle is still recommended** on the preparation screen; the app is not a replacement.
- **A missing touch is explicitly encoded as unknown.** A received frame alone provides no evidence of a recent user action.
- **Field evidence first.** Speaker audibility through rubble and the 72-hour battery target require independent measurements.

<img src="docs/media/divider.svg" width="100%" alt="">

## The signal (SignalSpec v1)

The beacon is a chirp-spread-spectrum frame designed to be found in noise and to carry a little data. It lives in the 1.2–3 kHz band, which also suits professional geophones and listening devices rescuers already carry.

| Part | Value |
|---|---|
| Sample rate | 48 kHz (receivers resample if needed) |
| Band | 1 200 – 3 000 Hz (1 800 Hz wide) |
| Preamble | Three rising chirps of 96 ms with 80 ms gaps, then one falling sync chirp |
| Data | Ten 64 ms CSS symbols (cyclically shifted chirps), 16-symbol alphabet = 4 bits each |
| Error correction | Reed–Solomon RS(10, 6) over GF(16): 6 data symbols, 4 parity |
| Frame | 1 264 ms, of which 1 024 ms is sound |
| Windows | Half-Hann ramps (5 ms on chirps, 2 ms on symbols) to avoid clicks |

The 24-bit payload, most significant bit first:

| Field | Bits | Meaning |
|---|---|---|
| `id` | 12 | Random per activation, shown as `K-7F2` |
| `people` | 3 | Not given · 1–6 · 7 or more |
| `injured` | 1 | Someone is injured |
| `lifeAge` | 4 | Time since the last "I'm here" touch, in bands |
| `battery` | 2 | Charge in quarters |
| `mode` | 2 | Live · alert chain · automatic night watch · reply |

<img src="docs/media/divider.svg" width="100%" alt="">

## Decisions on record

| ADR | Decision |
|---|---|
| 0001 | Native Swift 6 and SwiftUI on iOS |
| 0002 | Signal v0: chirp preamble with CSS data |
| 0003 | A layered beacon: the live signal plus a notification chain |
| 0004 | Signal v1: band, error correction and payload layout |
| 0005 | Android as a first-class twin with matching behaviour |

CI runs Python, Swift and Android tests. It builds the iOS app, spikes, FieldRecorder and Android debug APK. A separate security review runs on pull requests.

<img src="docs/media/divider.svg" width="100%" alt="">

## Türkçe özet

**Ses Ver**, enkaz altında akustik işaret iletimini araştıran bir iOS ve Android prototipi. Sinyal üretimi ve çözümleme örnek seslerle sınanıyor. Kilitli başlatma, gerçek menzil, pil süresi ve konum kestirimi için saha kanıtı bekleniyor. Acil durumda bu prototipe güvenmeyin.

[Uygulama ve test planı](docs/uygulama-plani.md) · [Tasarım incelemesi](docs/design/handoff.md)

<img src="docs/media/divider.svg" width="100%" alt="">

## Repository

```
App/SesVer/            iOS app: features, App Intents, localisation
Packages/Sources/      BeaconKit, DetectorKit, DeviceServices, DesignSystem, LocalizationKit
android/               Kotlin app, playback service and signal processing
Spikes/                platform feasibility spikes (alarms, Siri offline, night watch power…)
research/              signal design and simulation
Tools/FieldRecorder/   field measurement tool
docs/                  ADRs, contracts, safety notes, field protocol
BLUEPRINT.md           the full plan (Turkish)
```

```sh
swift test --package-path Packages      # core signal and detector tests
cd android && ./gradlew test             # Android unit tests
```

<div align="center">
<br>
<a href="https://github.com/kutluhangil"><img src="docs/media/signature.svg" width="100%" alt="Built by kutluhangil"></a>
<sub>MIT licensed · built for the minutes that matter · not a substitute for a whistle or for emergency services · the beacon in the banner is an example.</sub>
</div>
