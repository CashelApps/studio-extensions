# Every number

These are the numbers a weapon has and a part can change. Write a stat's id in
a part's `changes`. A weapon that leaves one out has the usual.

## Power

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Damage | `damage` | 20 | Health each shot or pellet takes. |
| Pellets | `pellets` | 1 | How many pellets one shot fires. |
| Blast | `blast` | 0 m | How far round where it lands is hurt; 0 is no blast. |
| Pierce | `pierce` | 0 | How many bodies a shot goes through. |
| Knockback | `knockback` | 0 m/s | How hard a hit pushes. |

## Firing

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Fire rate | `fire_rate` | 600 /min | Shots a minute with the trigger held. |
| Fires | `fires` | `trigger` | What one pull does: a shot, a burst, or a charge let go. |
| Automatic | `automatic` | on | Keeps firing while the trigger is held. |
| Burst | `burst_shots` | 3 shots | Shots in one burst. |
| Charge time | `charge_time` | 1 s | How long a full charge takes. |

## Reach

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Range | `range` | 150 m | How far a shot goes at all. |
| Full-damage distance | `full_damage_to` | 40 m | How far a shot keeps all of its damage. |
| Fade-out distance | `fades_by` | 120 m | Where its damage has fallen to its least. |
| Far damage | `least_damage` | 60% | The share of its damage it keeps far away. |
| Shot speed | `shot_speed` | 60 m/s | How fast a flying shot travels: a dart, a rocket, a bolt. |

## Accuracy

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Hip spread | `spread_hip` | 2.5° | How far shots stray from the hip. |
| Aimed spread | `spread_aim` | 0.4° | How far shots stray when aiming. |
| Moving spread | `spread_move` | 0.3° | Spread added for each metre a second of walking. |
| Spread growth | `spread_grow` | 0.15° | Spread each shot of a spray adds. |
| Most growth | `spread_most` | 3° | The most a spray adds. |
| Spread settling | `spread_settle` | 10 °/s | How fast that settles again. |

## Recoil

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Kick | `kick_up` | 0.6° | How far each shot throws the aim up. |
| Side kick | `kick_side` | 0.2° | How far each shot throws the aim sideways. |
| Side run | `kick_run` | 4 shots | Shots that kick one way before it swings to the other. |
| Kick settling | `kick_settle` | 5 °/s | How fast the aim comes back down. |

## Handling

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Aim time | `aim_time` | 0.25 s | How long bringing the sights up takes. |
| Zoom | `zoom` | 1.25x | How much closer aiming brings the view. |
| Sway | `sway` | 0.3° | How far the aim drifts while aiming. |
| Walking speed | `move_speed` | 100% | Walking speed with it in hand, as a share of the usual. |
| Aimed walking | `aim_move_speed` | 60% | Walking speed while aiming. |

## Ammunition

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Magazine | `magazine` | 30 | Rounds it holds; 0 needs none. |
| Spare rounds | `spare` | 120 | Rounds carried to reload from. |
| Reload | `reload_time` | 1.8 s | How long a reload takes. |

## Stealth

| Name | Id | Usual | What it does |
| --- | --- | --- | --- |
| Loudness | `loudness` | 200 m | How far a shot is heard. |

## The ratings

The bars at the bench are worked out from these, from 0 to 100. Damage, range,
accuracy, control and handling always show. Fire rate, mobility, capacity and
stealth join them while a player rests on a part that changes them. A kit can
give its own list in `ratings`.
