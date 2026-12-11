# Portal previews

Keep Matte projects, source recordings, and exported previews in this directory.
Preview media and `assets/thumbnail/` are local working files, ignored by Git.
This README stays tracked so the recording workflow is available in other checkouts.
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

Keep the original recordings and export the final clips as MP4. Upload finished MP4s
and short looping GIFs separately to GitHub, then use their attachment URLs in the README.
For each demo, show one GIF linked to the full-quality video rather than embedding both.
If two clips demonstrate different examples, show two labeled GIFs side by side.
The existing tracked `assets/preview.gif` remains in use until uploaded replacements
are ready.
