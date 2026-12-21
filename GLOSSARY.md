# AppCap

AppCap takes what is in front of the user on their desktop and hands it to their coding agent as one unit. This glossary fixes the words used for the parts of that handover.

## Language

### What is captured

**Capture**:
Everything produced by one trigger: a screenshot, window text and app context for a single target window, kept together as one unit.
_Avoid_: Appshot, snapshot, shot, grab

**Target window**:
The window a capture is taken of: the one that has focus at the moment of the trigger.
_Avoid_: Foreground window, frontmost window, active window

**Screenshot**:
The image of the target window as it appears on screen.
_Avoid_: Image, picture, visual

**Window text**:
Text read from the target window, both on-screen and off-screen.
_Avoid_: Content, accessibility text, page text

**Off-screen text**:
The part of the window text that is scrolled out of view when the capture is taken.
_Avoid_: Hidden text, overflow text

**App context**:
Where a capture came from: the app name, the window title, and the document path or URL when the app exposes one.
_Avoid_: Metadata, source info

### Where it goes

**Agent**:
The coding agent that receives a capture.
_Avoid_: Assistant, AI, destination app

**Delivery**:
Placing a capture into the agent's input, unsent, so the user can add their request and send it themselves.
_Avoid_: Paste, send, attach, share
