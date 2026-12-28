# What to fix

The popup shows up to 60 findings, worst first. Look for Fix first,
then Worth fixing, then Tips. Each
row names its area, what is wrong and how to fix it. Notes come last:
things worth knowing, such as work still finishing or a parked test,
that need nothing changed in the game. The count
beside What to fix in the sidebar is how many there are, leaving out
notes.
If there are more than 60, ask the assistant to check one area at a
time. Review any proposed changes before removing assets or tests.
When the grade is **Not checked**, see Overview for the reasons.

A new game with nothing in it is told what to make first:

```cashel-call
{
  "space": "2d",
  "tool": "check_health",
  "arguments": {},
  "socket": "assistant.commands",
  "expect": {
    "says": "Needs work, 74 out of 100",
    "changes": false
  }
}
```
