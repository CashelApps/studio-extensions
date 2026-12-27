# Bridge for Marvelous Designer

Send a character to your own copy of Marvelous Designer, make or drape its clothes there, and bring them back fitted to the character's bones. The bridge works on desktop with Marvelous Designer 2025 or newer. It includes Python scripts for Marvelous Designer and no copy of the program.

Start with [the setup guide](docs/index.md). [Dress in Marvelous Designer](docs/dress.md) brings the character in and sends the clothes back. [Drape clothes](docs/drape.md) and [Change fabric](docs/fabric.md) do one job on clothes you already made.

## Files and privacy

Studio sends the selected character as a self-contained GLB in a local job folder. The script keeps a Marvelous Designer project for the character in the game's work folder, with a note naming the Studio version it came from. It sends back the same model with the clothes added as skinned meshes. To change a fabric, the script looks through the Marvelous Designer folders in your Documents for fabric files. It opens the one you asked for. When none matches, its message names up to eight that are there. The scripts reject external image and buffer references and make no network requests.

Marvelous Designer cannot run a script from its command line, so the bridge opens the program and you press **Run** in its Python Editor. The bridge never moves the mouse or reads the screen.

Keep your own backup of important projects. Studio Undo changes the game asset and leaves the project alone. The first send of each session keeps a copy of the project that session opened, with `-previous-` in its name. The working project and previous copies remain on this computer.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.marvelous-designer-bridge.txt).
