# World map and battle playtest

The experience shares public pirate presence per sea via MemoryStore sorted maps. A record contains a name, coordinates, availability and a bounded fleet snapshot, not wallet or settings data. Presence expires after 50 seconds and refreshes periodically. The map retrieves up to 100 recent remote records per sea plus local players and four deterministic NPCs. API errors degrade to local fleets and NPCs; Studio intentionally does not publish to the live directory.

- Click a pirate to sail to its tile. Safe water never triggers combat.
- The original battle confirmation opens on an eligible encounter. The battle icon begins a server-owned snapshot fight. Bots and remote fleets use the same rules; damage to your fleet persists, while the other player's actual profile is never modified by a snapshot.
- For a real player, the **Live fight** or **Join server** control sends a live invitation. If the opponent is in a different server, the requester transfers to the opponent's public server with a 90-second server-issued ticket. After logging in, the invitation is delivered if both pirates remain eligible and on the same tile. The recipient may decline. This is a transfer-based live battle, not a distributed combat simulation.
- Studio can test local players and bots. To test presence and transfers, publish the experience and use two public Roblox clients in different servers. Teleportation cannot be tested in Studio. Full/private servers and expired tickets fail without awarding loot.
- NPC names and fleets, construction times, random pack distributions, and new quest goals are reconstructed gameplay additions rather than recovered server data.

The old 30 sequential filler quests were replaced with 20 concurrent objectives following the ten original tutorial tasks. Completed tutorials and previously credited balances are retained. New quest IDs start at 1101.
