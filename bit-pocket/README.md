# Bit Pocket · Chiptune Sequencer

A pocket-sized, phone-first step sequencer for writing **original 8-bit music for
student games**. It runs in any modern browser with nothing to install. Tunes save
in the browser, and finished music exports as a **WAV that loops cleanly** in Godot
or Unreal.

**Live site:** https://jamesbell2021.github.io/Animation-/bit-pocket/
(once GitHub Pages is switched on for this repo and this folder is on `main`)

## What it does

| Feature | Details |
|---|---|
| 4 chip channels | Pulse 1 (lead), Pulse 2 (harmony), Triangle (bass), Noise (drums). Each channel plays one note at a time, as real sound chips did. |
| 16-step pads | Tap to place notes. Tap a lit pad to select it, then play a key to change its note. Long-press to select without changing anything. |
| Sound knobs | VOL, TONE (pulse width or bass wave), DECAY, GATE, plus BPM and SWING. |
| SFX Workshop | 12 arcade starting sounds (Jump, Coin, Laser, Explosion, Hit, Hurt, Power Up, Pickup, Menu Blip, Game Over, Teleport, Alarm), 12 sliders, plus Mutate, Random and Undo. Exports mono 44.1 kHz WAVs. |
| Step effects | Major and minor chord arpeggios, vibrato, glide, pitch drop, octave flicker, 4x roll. |
| Drum kit | Kick, snare, clap, hats, crash, toms, plus arcade sounds: laser, coin, power-up, boom. |
| Live recording | REC + PLAY records what you tap, quantised to 16ths. REC while stopped types notes in one step at a time. |
| Patterns & song | 16 patterns, copy/paste, and a song chain of up to 128 bars. |
| Key & scale lock | Pick a key and lock the keyboard so every note fits. DICE fills a track with a random in-key idea to edit. |
| Live FX | Hold CRUSH, FILTER or REPEAT while performing. These are live only and are not exported. |
| Saving | Autosaves, keeps a named library in the browser, and backs up or opens `.bitpocket.json` files for moving between school PCs. |
| WAV export | Song or pattern, 1 to 8 repeats, 44.1 kHz/16-bit down to 22 kHz/8-bit. **Seamless loop** renders the tune twice and keeps the second pass, so echoes from the end wrap into the start. Mute tracks to export stems. |

## Using the WAV in an engine

- **Godot 4:** select the WAV, then in the Import dock set *Loop Mode* to *Forward* and click *Reimport*. Play it with an `AudioStreamPlayer`.
- **Unreal:** open the Sound Wave and tick *Looping*.

## Teaching notes

- The four-channel limit is deliberate. Students have to think in lead, harmony,
  bass and drums the way NES-era composers did, and they learn why arpeggios
  were used to fake chords.
- Ask students to export stems (mute all but one track) and evidence each
  channel's role in their audio documentation.
- Everything is original: the synth engine, the drum kit and the demo tune were
  all made for this tool. Student tunes are their own work.

## Tech

One self-contained `index.html` using the Web Audio API with no libraries.
Live playback and WAV export share one `Engine` class (the export uses an
`OfflineAudioContext`), so the exported file matches what students hear.
Notes are scheduled with a look-ahead clock so timing stays tight on phones.
