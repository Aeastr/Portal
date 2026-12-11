# Portal preview app

Open [PortalPreview.xcodeproj](PortalPreview.xcodeproj), choose the **PortalPreview** scheme,
and run it on the device you want to record. This is a separate app with bundle identifier
`com.example.PortalPreview`.

Choose a scene before starting a take. The recording scenes use light mode and have no
tabs, navigation titles, hints, status bar, home indicator, or added device frames.
Press and hold the bottom-left corner for a second to return to the scene chooser.

| Scene | Recording |
| --- | --- |
| Vertical wheel | Tap the single wheel, scroll vertically, then tap outside to close. |
| Horizontal wheel | Tap the single wheel, scroll horizontally, then tap outside to close. |
| Date · iPhone | Use a normal iPhone. Open the toolbar date, browse dates, and close it. |
| Date · iPhone Duo closed | Close the Duo before recording. The real toolbar traits select the vertical date control. |
| Album · navigation | Open the cover, pause, then use the back arrow to close it. |
| Album · sheet | Open the cover, pause, then dismiss the sheet with a drag or the close button. |

Both date choices use the same adaptive control; the device controls the layout. The
Duo's vertical toolbar requires iOS 27.1+. The date starts on 11 December 2026 for repeatable takes.
Use one simulator at a time. Capture only the display; add device frames in Matte later.

The wheels, date control, and album artwork come from the shared example components;
the simplified scenes live in this app's `Sources` directory. The normal example app
keeps its existing interface.

To open a scene directly, add the launch arguments `--preview-scene` followed by one of:
`vertical-wheel`, `horizontal-wheel`, `date-iphone`, `date-duo`, `album-navigation`, `album-sheet`.

Save the Matte projects and recordings under [assets/previews](../../assets/previews/README.md).
