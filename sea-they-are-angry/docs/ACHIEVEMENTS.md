# Achievements

Forty-eight of them, over both games, the fishing and what's lying about. They're kept with the profile on this computer (`user://profile.json`, under `achievements`, `counts`, `told` and `been`), and the last page of the logbook ("What's been done", on the title and the pause menu) shows them all: when each was earned, how far along the counted ones are, and two that aren't said until they're done.

An earned one is a small note at the bottom right of the screen for about four seconds, with a quiet pair of notes on the bell. Nothing stops for it. It waits its turn if there's another up, and it waits while something is being told (the log's pages, the kraken's rise and fall, the end). Settings, "Achievement notes", turns the notes off; they're still kept.

## How one is earned

`Achievements` (`autoload/achievements.gd`) has the list, and two ways in:

```gdscript
Achievements.earn("KIRK_BELL")     # it's been done
Achievements.count("kicks")        # one more of something: those with a "stat" come when there are enough
```

- **Whose doing.** A night held or a thousand dead is the crew's, helpers and all. A kick, a harpoon or an egg taken only counts when it's a person's (`Achievements.person(keeper)`). "Not a mark" is one keeper's own: `earn(id, slot)`.
- **On a network** the machine that decides what happens (the host) calls these and tells the others, at once for one that's earned and twice a second at most for the counts (`Net.relay_earned`, `HordeNet.send_event("earned", …)`, both ending in `Achievements.heard`). A client's own calls do nothing, but what it finds and the hidden places it hears of are its own.
- **An older save.** On the first start with a profile from before this, whatever it can show was done (the acts finished, the finds, the fish) is there already, with no notes.
- **A new one**: a row in `ALL`, a shape for it in `AchievementIcon` (`scenes/ui/achievement_icon.gd`; everything's drawn in code, in parts of the badge's width) if none of those there will do, and a call where it happens. `tests/slice_achievements.gd` fails if a badge isn't drawn, if the game earns an id that isn't in the list, or if there's one in the list nothing earns.

## Steam

The ids below are the API names to give them in Steamworks (they're valid as they stand). When the build has the Steam singleton (GodotSteam), `Achievements` calls `setAchievement(id)` and `storeStats()` as each is earned; without it nothing happens. The badges at Steam's size, one earned and one not:

```
godot --path sea-they-are-angry --script res://tools/achievement_icons.gd -- some/folder
```

That writes `KIRK_BELL.png` and `KIRK_BELL_locked.png` and so on, 256 x 256 (it needs a display; `xvfb-run` will do). With no folder they go to `build/steam/achievements`.

## The list


### Kirkhaven

| Steam API name | Name | What it takes |
|---|---|---|
| `FIRST_NIGHT` | The first of them | Hold Kirkhaven through a night. |
| `EVERY_LAMP` | Lit end to end | Have every street lamp in Kirkhaven burning at once. |
| `KIRK_BELL` | Ring it in the dark | Splice the kirk's bell rope, and ring it at night. |
| `ALL_TOLD` | All the time in the world | Hear all seven of them out, to the end of what they have to tell. |
| `AWAY` | Let go fore and aft | Get away from Kirkhaven on the Mary Ann. |
| `ALL_ABOARD` | All seven | Bring every one of them away from Kirkhaven. |

### The crossing

| Steam API name | Name | What it takes |
|---|---|---|
| `CROSSING` | Into the light | Bring the Mary Ann to the rock. |
| `SOUND_HULL` | Hardly a mark on her | Bring her in with three quarters of her hull left. |
| `NOT_THIS_BOAT` | Not on this boat | Knock fifty of them off the Mary Ann, back into the sea. |

### The rock

| Steam API name | Name | What it takes |
|---|---|---|
| `ROCK_NIGHT` | Keeper of the rock | Hold the rock through a night. |
| `NOTHING_TO_REPORT` | Nothing to report | On the rock, hold a night with the light never out, nobody lost, and nothing through. |
| `OFF_THE_TOWER` | Come down out of that | Bring something off the tower with a thrown boathook. |
| `EEL` | It does have an end | Make the eel let go of the lighthouse. |
| `EGGS` | They'll not forget it | Take the gulls' eggs on Gull Rock. |
| `TEN_NIGHTS` | A steady hand | Keep a light through ten nights, here or in the town. |
| `KRAKEN` | The sea goes quiet | Kill what comes up on the last night. *Hidden until it is earned.* |
| `ALL_HOME` | A light kept is a promise | End the story with all seven still alive. |
| `RAGING` | Thirty years of this | End the story on a raging sea. |

### Hold the Town

| Steam API name | Name | What it takes |
|---|---|---|
| `WAVE_4` | They keep coming | Hold four waves in Hold the Town. |
| `WAVE_8` | And coming | Hold eight waves. |
| `LAST_NIGHT` | The last night | Still be standing when the last night comes. |
| `NOBODY_TAKEN` | Nobody taken | Come to the last night with all seven in the kirk. |
| `LAST_BOAT` | Nothing left to hold | Get down the pier to the Mary Ann when the town falls. |
| `PUT_DOWN` | Put them down | Free ten people from whatever's carrying them off. |
| `CORN_IN_A_PAN` | Like corn in a pan | Burst twenty of them with one turn at the harbour light. |
| `DONT_STOP` | Don't stop | Kill fifty of them without a break. |
| `NOT_A_MARK` | Not a mark | Hold a wave, from the fourth on, and never be touched. |
| `OLD_HANDS` | Old hands | Bring the crew to level twelve. |
| `BESIDE_YOU` | Somebody beside you | Hold a wave with somebody playing beside you. |

### With whatever's to hand

| Steam API name | Name | What it takes |
|---|---|---|
| `THE_BOOT` | The boot | Kick a hundred of them. |
| `WHERE_YOU_CAME_FROM` | Back where you came from | Kick twenty-five of them into the sea. |
| `SKITTLES` | Skittles | In Hold the Town, knock over five with one you've kicked. |
| `LIGHT_WORK` | Light work | Burn two hundred and fifty of them with a light. |
| `MIND_YOUR_STEP` | Mind your step | Kill fifty with what you've built or set. |
| `WARM_FOR_THE_TIME` | Warm for the time of year | Set fire to a hundred of them, and leave them to it. |
| `A_THOUSAND` | A thousand of them | Kill a thousand. |
| `FIVE_THOUSAND` | There can't be many left | Kill five thousand. |

### What's lying about

| Steam API name | Name | What it takes |
|---|---|---|
| `FIRST_FIND` | What's this? | Find something the sea left. |
| `FULL_SET` | A full set | Find all six of a set. |
| `ALL_FOUND` | Nobody had read the one before | Find all twenty-four. |
| `BOARDED_UP` | Boarded up for a reason | Get into somewhere hidden. |
| `EVERY_DOOR` | No door left shut | Find every hidden place there is. |

### Off the pier

| Steam API name | Name | What it takes |
|---|---|---|
| `FOR_THE_PAN` | Something for the pan | Land a fish. |
| `FISH_SUPPER` | Fish supper | Land ten in one evening on the pier. |
| `THIS_BIG` | It was this big | Land one of ten kilos or more. |
| `GO_ON_THEN` | Go on, then | Put ten of them back. |
| `WHOLE_COAST` | The whole coast | Land all thirteen kinds. |
| `NO_FISH` | That's no fish | Stay out on the pier until the fog comes in. *Hidden until it is earned.* |

The numbers were set from the waves' own tables (about 1,100 creatures in a run of twelve, for one person) and a bot playing Hold the Town (sixteen and eighteen to a turn of the harbour light). Level twelve is about where a crew that picks up most of the sea-glass stands when the last night comes.
