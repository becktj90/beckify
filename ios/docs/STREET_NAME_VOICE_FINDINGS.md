# Street-name voice: findings

Written after a retest in a Bolt: "the voice uses some bad sounding voice for street names."

## Why it sounded bad

Ray's recordings hold the maneuvers and distances, not street names. iOS read each name in its own voice, straight after Ray. No voice was chosen, so it was the small standard one that comes with every iPhone, reading abbreviations as written.

## What was tried first

The brief asked for a better installed voice, slower delivery, and a short pause at the joins. That was built and measured on nine prompts, including San Jose, Alafaya, Semoran, Saint Johns and 42nd Street:

- Loudness matched Ray to within 1 dB, and most joins were 80 to 150 ms.
- The names still sat at about 175 Hz and Ray at about 137 Hz: clearly a second person.
- An app cannot download a better voice, and even a Premium one is not Ray.

Trevor's decision on 2026-12-27: "Unless the street names sounds cohesive I don't want them."

## What changed

- **Ray no longer hands street names to another voice.** He says "In 500 feet, turn left", and the name shows on the screen.
- "Continue onto S Patrick Dr" is now Ray's "Continue straight". Before, the system voice read the whole prompt.
- "Take exit 42B" becomes "Take the exit". Lettered exits are not recorded, and "exit 42" could mean 42A.
- **When Ray has no recording for a direction, the system voice still reads all of it**, name included, so nothing goes unsaid. "Turn left, then turn right" is one example. The voice used is now the best American English one installed (Premium, then Enhanced), and abbreviations are spoken as words.
- Drive's settings say where to download a better system voice, only while none is installed.

Ray's recordings were not changed.

## Proposal: Ray's own voice for street names

This is the only way to have names and keep one speaker. When a route is planned, the server would make its names, usually 5 to 20, in Ray's voice, and the phone would keep them.

- **Delay:** none while driving, because the names are ready before the first turn. A reroute would drop the names until new ones arrive.
- **Offline:** routes already need a connection. Without one, Ray leaves the names out, as he does now.
- **Cost:** speech credits for every new name. Names can be kept and shared between drivers.
- **Privacy:** street names on the route would go to the server and the speech provider, so the privacy policy would have to say so.

This is not built. It needs a decision on cost and privacy.
