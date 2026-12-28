# Import Yarn

Paste a Yarn Spinner story (Yarn 1, 2 or 3, or the Yarn editor's JSON)
and press **Import**. The kit makes it one of the game's stories, renames
titles Cashel can't read and the jumps to them, declares variables when
it can infer their type, and says what it changed.

The box holds 4,000 characters. The assistant's import tool accepts up
to 400,000. For editor JSON, supply a list of nodes, each with a
single-line `title` and a string `body`. Import each source file from
a Yarn project separately.

An existing story can be replaced by entering its exact file id in
**Story name**. Keep the original text if you want to undo custom
changes later. Read custom commands before choosing **Who tells it**.
They are added to that character's commands and can trigger game events.
Check the result in Overview and play a conversation after importing.

```cashel-call
{
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    },
    {
      "edit": "create_object",
      "object": "mara",
      "name": "Mara",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "create_object",
      "object": "keeper",
      "name": "Lighthouse Keeper",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "create_object",
      "object": "dock",
      "name": "Dock",
      "parent": {
        "scene": "main"
      }
    }
  ],
  "tool": "import_yarn",
  "arguments": {
    "yarn_text": "title: Harbour\n---\nMara: The lamp went out again.\n===\n",
    "yarn_name": "harbour"
  },
  "expect": {
    "says": "Imported the story harbour",
    "changes": true
  }
}
```
