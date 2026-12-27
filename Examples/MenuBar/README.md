# Menu bar examples

One standalone AppKit and SwiftUI app runs all three examples from a single status item. Requires macOS 27 and Xcode 27. The examples share one NSStatusItem and one visible menu bar button. All three examples use the same Portal shared element modifiers as iOS. See the [menu bar guide](../../Sources/Portal/Documentation.docc/MenuBar.md) and the optional [selection helper](../../Sources/Portal/Mac/StatusItemSelection.swift).

Run `./run.sh` to build and open the app. Use `./run.sh --build` to compile only or `./run.sh --check` for a self-closing interaction check. Quit the existing copy before relaunching a new build.

## Switch examples

Click the status item. In Now Playing, click the waveform at the upper right to switch examples. In Assistant and Focus Timer, use the grid at the upper left. You can also press ⌘1, ⌘2 or ⌘3 while the panel has focus. The app remembers the last example across launches. The timer, player and local conversation stay in memory while you switch.

| Example | Menu bar transition | Expanded view |
| --- | --- | --- |
| ⌘1 Assistant | An outlined speech bubble fills with a teal gradient around a waveform. | Click the Assistant label or pull down to reveal the conversation. Scroll farther to read earlier messages. |
| ⌘2 Now Playing | The current album cover grows from the menu bar. | Click the track title or pull down for the queue and lyrics. The playhead, seek bar and track controls simulate playback silently. |
| ⌘3 Focus Timer | The small progress ring expands into a live dial. | Choose a duration and start the timer. Open Session history to see recent completions and total minutes. The countdown continues with the panel closed or another example selected. |

Pull down with two fingers to expand. Reverse direction to collapse and dismiss. Click outside, press Escape or click the status item again to dismiss. Quit from the example menu or Option-click the closed status item.

The player cycles through three fictional tracks with original illustrations and sample lyrics. The star toggles a local favorite, the progress bar supports dragging, and the output button changes the simulated device. No system audio settings change.

Assistant's composer accepts local text only. The call, attachment and microphone controls are visual references. This app registers no global shortcut, makes no network requests and includes no audio.

## Checks

The checks drive pull distances directly and exercise anchored resizing, history handoff, interrupted dismissal, selection timing, queue advancement, timer completion and switching while retaining the same status button. Hardware trackpad behavior, multiple displays, Spaces and menu bar auto-hide need manual testing.

## Interactive selection

The selection capsule follows the same progress as the panel. A half-dismissed panel gives the capsule half opacity. Reversing the gesture restores it immediately. Pulling down to expand keeps selection at full strength. The chevron has its own 125 ms fade on dismissal.

macOS applies pressed feedback before delivering native status-item clicks. The glyph lives inside the native status button so macOS can show it on every menu bar. A transparent nonactivating panel forwards presses on the active display to the native button, which owns the action and accessibility label. Holding Command yields the slot to the system for repositioning. The custom capsule is click-through and adapts to the status window, menu bar thickness, backing scale, appearance and increased contrast setting. Native fallback clicks may show immediate system feedback.

A menu bar press can reach both the global outside-click monitor and the local button action. The monitor ignores clicks in the status slot so the button toggles exactly once. The app handles dismissal itself and does not participate in the expanded interface session’s automatic keyboard navigation and menu tracking.

## Overlay motion

[App.swift](App.swift) connects the status item and panel using Portal’s shared element modifiers.

The status glyph and panel content share a namespace and use the active example as their element ID. Each example drives `.sharedElementTransition(progress:in:)` from the panel motion. Portal temporarily hosts the live destination in a click-through window and returns it to the panel at full progress. The demo keeps the destination fixed while the glass expands behind it.
