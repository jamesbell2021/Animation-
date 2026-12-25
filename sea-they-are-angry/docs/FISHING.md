# Fishing

Two ways to it: **An Evening's Fishing**, on the title page, and the rods left standing in the story. Both are the same fishing (`scenes/fishing/`).

## An Evening's Fishing

Kirkhaven, August 1987, the summer before the harbour light was put on a clock. One of the keepers (they take it in turns) is at the end of the pier with a rod, Peter Main is mending a net on a fish box beside them, and the sun goes over and down in five and a half minutes. There is nothing to do but fish.

And then the gulls go, all at once, and the fog comes in, and something takes the line that isn't a fish. It lets go when the light comes round, or when the line's cut. The card at the end says what the evening came to.

## How it goes

1. **Cast.** Hold to draw back and let go: a ring on the water shows where it will land, 6 to 30 metres out.
2. **Wait.** The float trembles when something has its nose to it, and goes under when it's taken. Striking early loses the bait's chance; striking late loses the fish. Feathers can be wound in slowly, and things chase them.
3. **Play it.** Hold to wind. The gauge is how hard the line's being pulled: over the end of it for most of a second, and it breaks; no pull at all for a second and a half, and it throws the hook. When it runs, let it have line, and lean the rod against the way it's going to tire it.
4. **Keep it or put it back.** Put one back and the next comes sooner.

**Bait.** Feathers bring what hunts near the top, lugworm what feeds off the bottom, a strip of mackerel the big ones.

**Shoals.** Now and then mackerel or herring drive to the top, the water boils and the gulls dive on it. A line in among them is taken almost at once.

**The seal.** One fish in ten, a seal comes for what's on the line. Get it in before the seal gets there.

**The thirteen.** Mackerel, herring, haddock, plaice, ballan wrasse, dogfish, saithe, pollack, sea trout, cod, ling, conger and skate (`FishData.ALL`). Each has a size it grows to, baits it takes, how far out it lies, and its own way of fighting. The logbook's second page keeps the best of each, how many have been landed, and what's said of it; one that's never been landed is a shape with a hint. Three things that aren't fish come up too.

## In the story

`FishingSpot`: Peter Main's rod at the end of the pier in Kirkhaven, and one he's stood on the edge by the garden on the rock. By day, with one person playing on the machine (not split screen, not a network game) and the sea not too rough, [Use] takes it up.

- What's kept goes in the store: 1 food up to 1.5 kg, 2 up to 5, 3 up to 12, 5 over that. Kelp is kelp, and a crab is a meal.
- The day goes on at half its pace, and the helpers get on with their work.
- [Use] again puts it down. So does a blow, or dusk (a fish that's on is played out first, but not into the night).
- Peter tells whoever asks him how things stand that it's there, until it's been used.

## The code

| | |
|---|---|
| `angler.gd` | The rod, the line, the float, the fish and the seal: what happens and what's seen of it. Read by `ctl`, stepped by whoever owns it |
| `fishing.gd` | A spell of fishing: the controls, the camera, the shoals, the box |
| `fishing_hud.gd` | The gauge, the baits, the help, the fish on its card |
| `fish_data.gd` | The thirteen, the baits, what takes what where, the records (profile keys `fish`, `fish_day`) |
| `fishing_day.gd` | The evening: the sun, Peter, and what comes at the end of it |
| `fishing_spot.gd` | The rods in the story |
| `fish_picture.gd` | A fish in the logbook |
| `scenes/fx/boil.gd` | Fish at the top (used by the wildlife off the town and the rock too) |

Tests: `slice_fishing` (the evening, stepped by hand) and `slice_fishspot` (the story's).
