# Changes

## 1.1.0

- Renamed to Bridge for Aseprite.
- Animation frames come in and out: a picture cut into frames opens as its frames, with their times, tags and slices, and a save sends the whole sheet with its frame data, so tags become the game's animations.
- Added Draw in Aseprite, which draws pixels, frames, frame times and tags from words, in the open window when there is one.
- Make bigger in Aseprite enlarges a sheet's frame data with it.

## 1.0.1

- Require exactly one picture per tool call to protect linked documents.
- Preserve the previous layered file when Studio has a newer picture.
- Keep Save As copies separate and export the first frame of animated documents as a single PNG.
- Check job paths, scale factors, pixel limits and saved dimensions. Report incomplete saves without disclosing local paths.

## 1.0.0

- Added linked painting and whole-number pixel scaling.
