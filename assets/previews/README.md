# Portal previews

Keep Matte projects, source recordings, and video exports in `raw/`, which is ignored
by Git. Keep finished README GIFs outside `raw/` and commit them to Git.
Other assets, including thumbnail sources, can be committed normally.
The [example app](../../Examples/PortalExample/README.md) includes the wheels, toolbar date picker and album transitions shown in the recordings.

| Project save location | Source recordings | Exports |
| --- | --- | --- |
| `raw/wheels/Wheels.matte` | `raw/wheels/recordings/vertical.mov`, `horizontal.mov` | `raw/wheels/exports/` |
| `raw/date/Date.matte` | `raw/date/recordings/iphone.mov`, `iphone-duo-closed.mov` | `raw/date/exports/` |
| `raw/albums/Albums.matte` | `raw/albums/recordings/navigation.mov`, `sheet.mov` | `raw/albums/exports/` |

The table above is a suggested organization as more clips are added. The first wheel
project and export currently live directly in `raw/`. Keep each Matte project's
media together locally, and back up these ignored files separately when needed.

Record in light mode, without device frames. Each wheel gets its own take. Record the
date on a normal iPhone and on a closed iPhone Duo. Each album take should include opening,
a brief hold, and closing. Add frames during the Matte edit.

Keep the original recordings and export the final clips as MP4 locally. Convert finished
clips into short looping GIFs, save them here (for example, `wheel.gif`), and reference
their repository paths in the README. Put `wheel.gif` in the Lift section and `morph.gif`
in the Shared elements section, each centered with an image width of 600 and automatic height.
Upload full-quality videos separately to GitHub only when a video link is needed.
