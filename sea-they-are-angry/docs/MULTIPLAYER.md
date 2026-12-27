# Playing with others

| | how many | where |
|---|---|---|
| Hold the Town, one machine | 1 or 2 | two: the window split down the middle, a half each |
| Hold the Town, on a network | up to 4 | a machine each |
| The Story, one machine | 1 to 3 | one screen (it splits when they part) |
| The Story, on the LAN | up to 3 | a machine each; the rock only |

## Two on one machine

Title, Hold the Town, and set the line under it to "Two players, split screen". With
one gamepad plugged in, the first keeper has the keyboard and mouse and the second the
pad; with two pads, a pad each. Each half of the window follows its own keeper.

## Up to four on a network

Title, Play on a network. One person hosts; the others see the game listed (or type the
host's address) and join; the host starts. The machines must be on the same network.
Across the internet, use a VPN that puts you on one network (Tailscale, ZeroTier,
Hamachi), or forward UDP port 24686 on the host's router and give the others the
public address.

The first wave waits until everybody's computer has the town ready, or a minute and a half: the
first time ever on a computer takes longer (`Rehearsal`, `docs/ARCHITECTURE.md`).

The host's choice of pace (the slow tide or the frenzy, the line under Hold the Town on the
title) is everybody's, and everybody has to have the same version of the game.

How it's carried (`autoload/horde_net.gd`):
- each machine moves its own keeper and tells the host where it is, where it aims and
  whether the trigger is held, 30 times a second, so walking and aiming never wait on
  the network;
- the host runs the horde and decides what every shot hits; it sends the creatures
  (ten bytes each), the keepers and the run's state 15 times a second, what's built
  twice a second, and one-off things (a crate, a bomb, a level, the end) reliably;
- a hundred and fifty creatures are about 20 kB a second to each player.

In the story the host has the creatures' minds too, and sends for each one where it is, which
way it faces and **what it's doing**: the state, the clip and the clip's speed
(`Enemy.net_snap`). So a Bloated swelling and a crab's claw going up are seen on every screen
in time to be dodged. What's sent changes from version to version, which is why every machine
must have the same one.

## Steam

Not in yet, and it cannot be finished without things only the game's owner has:
a Steamworks account and an **app id** for the game, and the **GodotSteam** add-on
(a compiled extension, built per platform) in the project.

What is ready: nothing in the game talks to ENet directly. The lobby and both games
use Godot's multiplayer API over whatever `MultiplayerPeer` is set, and
`Net.use_peer(peer, as_host, name)` takes any peer. With GodotSteam in, the work is:

1. `Steam.steamInitEx(app_id)` at start; a "Play on Steam" screen that makes a Steam
   lobby (`Steam.createLobby`) or shows friends' lobbies to join.
2. On lobby made or joined, make a `SteamMultiplayerPeer` (host or client to the
   lobby owner's Steam id) and hand it to `Net.use_peer`.
3. Invites through the Steam overlay; the lobby's member limit set to 4.

Until then, Steam's own **Remote Play Together** works with the two-player split
screen as it is: one person owns and runs the game, the other joins as the second pad.
