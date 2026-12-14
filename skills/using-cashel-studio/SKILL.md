---
name: using-cashel-studio
description: Help a builder find, edit and playtest a game in Cashel Studio, then explain how to try the changes. Use when Studio tools are available and the builder asks to make or change a game.
---

# Using Cashel Studio

Work on the builder’s own game. Use the tools and guides provided by their installed version of Studio. Check which tools are available before promising an edit, test or export.

## Find the game and agree on the change

1. Use `list_games` to identify a matching project. If several games match, ask which one to change. Use `create_game` only when the builder wants a new game.
2. Read the relevant scene, player controls and existing checks. Preserve work the builder has already done.
3. Before editing, describe the intended outcome and the short plan with `start_game_request`. If Studio asks the builder to approve a plan or a held change, wait for their answer in Studio.

## Make the smallest playable change

Use the Studio edit tools. Keep existing controls and saved progress intact unless the builder requested a change to them. If a necessary plugin is missing or switched off, explain what it adds and let the builder decide whether to enable it for this game.

For example, if the builder asks for a second jump, find how the first jump works. Give the player one extra jump while airborne and reset it on landing. Leave the first jump’s height alone unless the request includes it.

## Play it and report what happened

1. Run `playtest_game` with a check for the requested behaviour and one for a nearby failure case. For the second jump, verify that a second press in midair works, a third press has no effect, and landing restores both jumps.
2. Inspect the result, pictures and frame timings when available. Repair failures you can reproduce and rerun the same checks. If a test or picture is unavailable, state what remains unverified.
3. Tell the builder what changed, the input to try, where to try it and what to expect. Use their words for the game. Offer technical detail when it helps them diagnose a problem.

## Keep the builder in control

If Studio tools are missing, have the builder open their installed Studio and check the connection. Do not fetch or run a replacement tool on their behalf. Keep game files, account information and credentials local unless the builder has chosen a specific sharing action.

Leave approval, permission changes and publishing to the builder. Prepare a Marketplace draft only when requested. Explain where the builder can review and submit it. Respect the Cashel Studio and engine licence.
