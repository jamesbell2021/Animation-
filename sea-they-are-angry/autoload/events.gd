extends Node

signal structure_damaged(s: Node)
signal structure_destroyed(s: Node)
signal enemy_killed(e: Node)
signal lamp_state_changed(state: int)
signal message(text: String)
## A page of the internees' notes picked up: its words, for the HUD to show.
signal lore(text: String)
signal run_ended(reason: String, night: int)
## A keeper did one of the things the first days' jobs teach ("gather", "repair", "eat",
## "generator", "sow", "lamp", "eggs"); see JobList.
signal did(what: String, keeper: Node)
## One of the seven has told the keepers the whole of their story (Talk), by id.
signal villager_heard_out(id: String)
