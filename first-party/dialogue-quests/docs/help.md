# How it works

A story is a set of nodes. Each node has a title, the lines characters
say (`Mara: The lamp went out.`), choices the player picks
(`[[Ask about the keeper|Keeper_Talk]]`) and commands such as
`<<jump Keeper_Talk>>` and `<<set $asked to true>>`. A character talks by
starting at one node. The [Overview](overview.md) flags nodes with no
obvious route in. Check dynamic jumps in play before editing them.

A quest is handed out in conversation: the character who gives it starts
it with `<<quest_start>>`, the tracker shows each step as the player
does it, and the giver thanks them at the end. See [Quests](quests.md)
for the steps a quest can have.
