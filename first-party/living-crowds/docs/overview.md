# Overview

In a game with no crowds, Overview shows eight pictures: busy streets, a
market, a stand of fans, a concert, a parade, a town square, a queue and a
park. Press one to start it.

After that it shows how many people the game has, how many are about when
the game starts, and a chart of the whole day. Your crowds are listed below
with a button for each one's people and hours.

A yellow or red line means a crowd won't look as you expect: nobody to be
made of, no room to stand, no road to walk beside, or nobody about when the
game begins. **Take me there** opens the page that fixes it. The number
beside Overview in the list is how many of these there are.

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "world",
      "name": "World",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "world",
        "key": "world"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "create_object",
      "object": "ground",
      "name": "Ground",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "shape"
      },
      "value": {
        "text": "box"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "scale"
      },
      "value": {
        "vector3": [
          400.0,
          1.0,
          400.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          -0.5,
          0.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "body"
      },
      "value": {
        "text": "static"
      }
    },
    {
      "edit": "create_object",
      "object": "ann",
      "name": "Ann",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "template"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "shape"
      },
      "value": {
        "text": "capsule"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "scale"
      },
      "value": {
        "vector3": [
          0.5,
          0.9,
          0.5
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          -20.0,
          0.0
        ]
      }
    }
  ],
  "tool": "read_crowds",
  "arguments": {},
  "expect": {
    "changes": false
  }
}
```
