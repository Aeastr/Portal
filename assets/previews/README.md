# Portal previews

Keep Matte projects, source recordings, and exported previews in this directory.
Keep finished README GIFs directly in this directory and commit them to Git.
Video exports, recordings, Matte projects, and untracked thumbnail sources stay local,
ignored by Git. This README stays tracked alongside the finished GIFs.
Open the [preview app](../../Examples/PortalPreview/README.md) to record the simplified scenes.

| Project save location | Source recordings | Exports |
| --- | --- | --- |
| `wheels/Wheels.matte` | `wheels/recordings/vertical.mov`, `horizontal.mov` | `wheels/exports/` |
| `date/Date.matte` | `date/recordings/iphone.mov`, `iphone-duo-closed.mov` | `date/exports/` |
| `albums/Albums.matte` | `albums/recordings/navigation.mov`, `sheet.mov` | `albums/exports/` |

The table above is a suggested organization as more clips are added. The first wheel
project and export currently live directly in this directory. Keep each Matte project's
media together locally, and back up these ignored files separately when needed.

Record in light mode, without device frames. Each wheel gets its own take. Record the
date on a normal iPhone and on a closed iPhone Duo. Each album take should include opening,
a brief hold, and closing. Add frames during the Matte edit.

Keep the original recordings and export the final clips as MP4 locally. Convert finished
clips into short looping GIFs, save them here (for example, `wheel.gif`), and reference
their repository paths in the README. The README has two equal-width preview columns;
use an image width of 420 with automatic height for each GIF.
Upload full-quality videos separately to GitHub only when a video link is needed.
