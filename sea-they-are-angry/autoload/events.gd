extends Node

signal structure_damaged(s: Node)
signal structure_destroyed(s: Node)
signal enemy_killed(e: Node)
signal lamp_state_changed(state: int)
signal message(text: String)
## A page of the internees' notes picked up: its words, for the HUD to show.
signal lore(text: String)
signal run_ended(reason: String, night: int)
## A night has been held and it's dawn (story: the town or the rock), on the machine that decides.
signal night_held(night: int)
## A keeper did one of the things the first days' jobs teach ("gather", "repair", "eat",
## "generator", "sow", "lamp", "eggs"); see JobList.
signal did(what: String, keeper: Node)
## One of the seven has told the keepers the whole of their story (Talk), by id.
signal villager_heard_out(id: String)
## One of the twenty-four finds (Finds) taken, on the machine that decides, by whom.
signal find_taken(id: String, by: Node)
## The same, on every machine, for the person at it: `first` if they hadn't found it before.
signal find_shown(id: String, first: bool)
## A hidden place broken into or a cache opened, on every machine, by its key.
signal secret_found(key: String)
