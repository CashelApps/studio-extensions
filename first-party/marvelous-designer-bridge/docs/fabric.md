# Change fabric in Marvelous Designer

Choose **Change fabric in Marvelous Designer** on a character you already dressed, or ask the assistant to set a fabric. Marvelous Designer opens the saved project. Press **Run** once: the bridge changes the fabric, settles the clothes and sends them back as one change you can undo. Undo in Studio leaves the Marvelous Designer project as it is; the project from before is kept with `-previous-` in its name.

- `fabric` names a fabric in Marvelous Designer's own fabric library, such as `Denim` or `Silk`. The bridge picks the shortest fabric name that contains that word. The bridge finds them in the Marvelous Designer folders in your Documents. If none matches, the message lists some it found.
- `colour` is a colour such as `#7a2f2f`. With a fabric, it colours the new fabric. On its own, it colours the fabric the pieces already have; when pieces you didn't name share that fabric, the named pieces get their own copy first, so only they change.
- `pieces` names the pattern pieces to change, as Marvelous Designer names them. Leave it out to change every piece.
- `steps` is how many simulation steps settle the new fabric, from 0 to 3,000. The default is 60.

Give a fabric, a colour or both.

A character with no saved project needs [Dress in Marvelous Designer](dress.md) first.

```cashel-call
{
  "tool": "set_fabric",
  "arguments": { "asset": "hero", "fabric": "Denim", "colour": "#2f4a7a" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
