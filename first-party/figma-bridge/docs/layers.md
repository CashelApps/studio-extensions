# Layer names

A layer's name in Figma can end with words in square brackets that the screen keeps. They are the screen's own words (see the Screens guide), so a design can say what each part does without anyone editing the screen afterwards. Each update keeps them, since they live in Figma.

| In the layer's name | What the screen does |
| --- | --- |
| `Play [@click=start]` | Pressing the layer sends the game the action `start`. |
| `Lives [v-if="lives > 0"]` | The layer shows only while the game's `lives` is above 0. Also `v-else-if`, `v-else` and `v-show`. |
| `Row [v-for="item in shop"]` | The layer repeats once for each item of the game's `shop`. |
| `Score [:title=score]` | Binds `class`, `id`, `title`, `role`, `disabled` or an `aria-` attribute to a game value with `:`. |
| `Logo [asset=logo]` | The layer draws the game's picture asset `logo` instead of a copy from Figma. |
| `Start [tag=button]` | The layer is a `button` (also `span`, `p`, `h1` to `h3`, `section`, `header`, `footer`, `nav`, `ul`, `li` or `label`) rather than a plain box. |
| `Panel [class=glass id=shop]` | Adds a class or id, to style the layer from `screens/theme.css`. |

Several can go in one pair of brackets, separated by spaces, with quotes around a value that has spaces: `Buy [@click=buy v-if="coins >= 10"]`.

- Text can hold the screen's joining words too: a text layer reading `Score: {{ score }}` shows the game's score. Joining words with a `<` in them are shown as written, so turn a comparison round: `{{ coins > 9 }}`.
- A hidden layer is left out, unless its name has `v-if`, `v-else-if`, `v-else` or `v-show`, so a "Game over" layer can be hidden in Figma and still shown by the game when its condition is true.
- Event handlers written as HTML (`onclick`), links, `style`, `src` and raw markup are refused, bound with `:` or not, and the answer says so: a screen sends the game named actions with `@click`, and its look comes from the design.
