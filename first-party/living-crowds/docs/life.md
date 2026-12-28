# Town life

Town life is for 3D games. In a 2D one, fill the place with a crowd instead:
it keeps daily hours too.

A crowd fills a place. Town life gives a town people of its own: each one
has a home, a job, a name, somebody they live with and a day to get
through. They leave the house in the morning, work, eat, go out and come
home at night, and you can walk behind any of them to see it.

## Give a town its people

1. Build some houses, and somewhere to work. Call them what they are, such
   as House 1, Bakery and Mill.
2. Open **Town life**. It lists the homes, workplaces, places to go and
   places to eat it found by their names.
3. Say how many people live there and how the town lives: a working town, a
   market town, a quiet village, a city that stays up or a holiday
   resort.
4. The view below shows them living there. Homes have a blue ring,
   workplaces yellow, places to go green and places to eat pink. Slide
   through the hours to follow their day.
5. Press **Bring the town to life** to keep them.

Press the same button again after building more. The town settles again,
and everybody new gets a home.

## Say what a place is

The page goes by names. When it misses a place, or counts something that
isn't one, right-click the object in the scene and choose **Give it a part
in the town**. You can also change the words under **Where they go**, or press
**Leave out** beside a place in the list.

Somewhere to eat serves meals. People go there when they are hungry and
queue when it is full.

## A day

The chart shows where everybody is at each hour. **A day takes** sets how
many minutes of play a whole day lasts. At 24 minutes, an hour passes each
minute. The time is kept on the game's World object, so the sun moves with
it.

## Meet somebody

Press **Meet somebody** to read about one person: their name, where they
live and work, who they live with and what they are doing. Press it again
for the next.

Townspeople are drawn, not real characters. You can't talk to them or bump
into them.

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
      "object": "sky",
      "name": "Sky",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "sky",
        "key": "world"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "sky",
        "key": "clock_time"
      },
      "value": {
        "number": 7.5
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
        "key": "scale"
      },
      "value": {
        "vector3": [
          120.0,
          1.0,
          120.0
        ]
      }
    },
    {
      "edit": "create_object",
      "object": "houses",
      "name": "Houses",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "create_object",
      "object": "house-1",
      "name": "House 1",
      "parent": {
        "object": "houses"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "house-1",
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
        "object": "house-1",
        "key": "position"
      },
      "value": {
        "vector3": [
          -18.0,
          2.0,
          -20.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "house-1",
        "key": "scale"
      },
      "value": {
        "vector3": [
          6.0,
          4.0,
          6.0
        ]
      }
    },
    {
      "edit": "create_object",
      "object": "house-2",
      "name": "House 2",
      "parent": {
        "object": "houses"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "house-2",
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
        "object": "house-2",
        "key": "position"
      },
      "value": {
        "vector3": [
          -6.0,
          2.0,
          -20.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "house-2",
        "key": "scale"
      },
      "value": {
        "vector3": [
          6.0,
          4.0,
          6.0
        ]
      }
    },
    {
      "edit": "create_object",
      "object": "mill",
      "name": "Mill",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "mill",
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
        "object": "mill",
        "key": "position"
      },
      "value": {
        "vector3": [
          -20.0,
          3.0,
          20.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "mill",
        "key": "scale"
      },
      "value": {
        "vector3": [
          8.0,
          6.0,
          8.0
        ]
      }
    }
  ],
  "tool": "make_town",
  "arguments": {
    "people": 12,
    "rhythm": "village"
  },
  "expect": {
    "changes": true,
    "says": "12 people live in 2 homes and work at 1 place."
  }
}
```
