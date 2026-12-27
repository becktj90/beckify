# Street-name voice: findings

Written after a retest in a Bolt: "the voice uses some bad sounding voice for street names."

## Why it sounded bad

1. **No voice was chosen.** iOS used its default, the small standard voice that comes with every iPhone.
2. **No join.** The name started the instant Ray's recording ended, at full reading speed.
3. **Abbreviations were left to the voice.** "Pineda Cswy" and "S Patrick Dr" were sent as written.

## What changed

- **Voice:** the best installed American English voice is used: Premium, then Enhanced. Within a level, a male voice is preferred, starting with Evan, Nathan and Tom. Novelty and Personal Voices are never used. The choice is kept until iOS reports that the installed voices changed.
- **Delivery:** names are read 8% slower and slightly lower, with an 80 ms breath where they meet a recording.
- **Words:** "S Patrick Dr" is spoken as "South Patrick Drive", "St Johns St" as "Saint Johns Street", "SR-520" as "State Road 520".

## Honest fallback

With only standard voices installed, iOS still uses its own default voice. The joins, speed and words are better, but **it is still clearly a different speaker from Ray**. An app cannot download a voice. Drive's settings now say where to get one, and only while none is installed.

## Listen test

`-BeckifyDriveMapPreview YES -BeckifyStreetNameTest YES` in the Drive app writes nine joined prompts to `Documents/streetnames.wav`. Run on an iOS 26.5 simulator, which has standard voices only:

| Name as spoken | Seconds | Loudness against Ray |
|---|---|---|
| San Jose Boulevard | 1.4 | -0.2 dB |
| North Alafaya Trail | 1.4 | -0.5 dB |
| Semoran Boulevard | 1.3 | -0.1 dB |
| Saint Johns Street | 1.2 | -0.8 dB |
| 42nd Street North | 1.6 | -0.3 dB |
| State Road 520 East | 2.0 | -0.2 dB |
| toward Saint Augustine | 1.5 | -0.2 dB |
| Pineda Causeway | 1.1 | -0.3 dB |
| Doctor Martin Luther King Junior Boulevard | 2.5 | +0.5 dB |

- The silence at the joins into a name measured 80 to 150 ms, except "toward Saint Augustine" at 260 ms.
- The names sit at about 175 Hz and Ray at about 137 Hz, so the voices do not match on a phone with standard voices.
- The slower delivery adds about 0.2 s to the longest name, plus the pause. A test holds the added time under 0.75 s, inside the gap between the 150 m notice and the turn at 80 mph.

**Not confirmed:** that the prompts sound like one speaker. These are measurements, not a person listening. No Enhanced or Premium voice was available to test, and the file leaves out any delay iOS adds when it starts speaking live.

## Proposal: Ray's own voice for street names

Having every name in Ray's voice is the only real fix for "one speaker". When a route is planned, the app could ask the server to make its names, usually 5 to 20, and keep them on the phone.

- **Delay:** none while driving, because the names are ready before the first turn. A reroute would need new names, so the system voice stays as the fallback.
- **Offline:** routes already need a connection. Without one, the system voice is used.
- **Cost:** speech credits for every new name. Names can be kept and shared between drivers.
- **Privacy:** street names on the route would go to the server and the speech provider, so the privacy policy would have to say so.

This is not built here. It needs a decision on cost and privacy.
