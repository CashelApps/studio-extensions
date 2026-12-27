# Bring back from Maya

Choose **Bring back from Maya** to send the model in your kept Maya file to Studio, when you saved it in Maya while Studio wasn't watching, for example after reopening the file yourself. The bridge opens the file in the background and sends its linked group back as the same model. Once Studio takes it, **Edit in Maya** opens that same file again.

It refuses when there is no kept file for the model, or when the model changed in Studio since the file was made. Use **Edit in Maya** then: it keeps your older file beside the new one.

```cashel-call
{
  "tool": "update_from_maya",
  "arguments": { "asset": "knight" },
  "socket": "assistant.commands",
  "expect": { "says": "Sent" }
}
```
