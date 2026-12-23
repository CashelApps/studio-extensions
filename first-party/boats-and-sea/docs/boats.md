# Boats

Sixteen kinds of boat, drawn side by side at their usual size. Press one
to open it on [Design](design.md). Nothing goes into the game until you
press **Put it in the game** there.

Below them are the designs you saved for this game. **Open** puts one
back on the Design page and **Forget** drops it. A saved design is only
words, so forgetting one leaves the boats already in the game alone.

Open a kind to change it:

```cashel-call
{
  "tool": "load_design",
  "arguments": {"start": "cutter"},
  "expect": {"says": "Gaff cutter is on the Design page", "changes": false}
}
```

Save a design under a name. Saving never changes the game:

```cashel-call
{
  "tool": "save_design",
  "arguments": {"design": "cutter, paint #7a1f1f", "name": "Ruby"},
  "expect": {"says": "Ruby is saved", "changes": false}
}
```

List what is saved:

```cashel-call
{
  "tool": "read_saved",
  "expect": {"changes": false}
}
```
