# Stability

Lean the boat with the slider and watch where its weight and the water's
lift go. While the lift is on the low side it turns the boat back up.
Once it passes the weight, the boat goes on over.

The chart draws that turning force at every lean. Under zero, the boat
capsizes. **Gust** sets the wind that hits the sails square on, with all
of them up, and says how far that lays the boat over.

To make a boat stand up better:

- More beam holds it level in small waves.
- Weight low in the keel brings it back from big leans.
- Shorter masts and lower cabins stop it being top-heavy.

```cashel-call
{
  "tool": "read_stability",
  "arguments": {"design": "sloop", "gust_force": 7},
  "expect": {"says": "Leaned 25°", "changes": false}
}
```
