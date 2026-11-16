# Chat Heights

A World of Warcraft Forever addon that switches the main chat window between a short and a tall height. The bottom edge stays where it is, so the window grows upward. It's for reading back through chat without dragging the window or scrolling.

## Requirements

- The WoW Forever client (Interface 16001).
- EllesmereUI with its Chat module. Chat Heights resizes the chat through EllesmereUI's saved chat size, so it does nothing without it.

## Install

Put this folder in `World of Warcraft/_forever_/Interface/AddOns/` and name it exactly `ChatHeights`. GitHub's "Download ZIP" unpacks to `ChatHeights-main`; rename it, because WoW only loads a folder whose name matches the `.toc` file inside it.

## Use

- Click the arrow on EllesmereUI's chat sidebar, above the scroll-to-bottom button.
- Or bind a key under Keybindings > ChatHeights > Toggle tall chat.
- Or type `/chatheights` (short form `/cht`).

`/cht status` shows both heights. `/cht short 300` and `/cht tall 900` set them, and `/cht tall fill` makes the tall height reach the top of the screen, which is the default.

The short height starts as the chat's height the first time you toggle. If you resize the chat with EllesmereUI's grip, the new size becomes the height for whichever state the chat is in.

Chat Heights does nothing in combat or while Edit Mode or EllesmereUI's unlock mode is open. EllesmereUI hides its own resize grip in combat too.

## How it works

EllesmereUI's Chat module owns the main chat window's size. Its resize grip saves `chatSize` and `chatPosition` in its settings and re-anchors `ChatFrame1` from them. It never calls `SetSize` on the frame, because that runs Blizzard's chat dock code from addon code and breaks whisper windows.

Chat Heights writes the same two settings the grip saves when you release it, with the bottom-left corner fixed. It then calls the grip's mouse-over handler, which wakes EllesmereUI's chat watcher for a few seconds. The watcher sees that the saved size differs from the window and applies it with EllesmereUI's own code. Chat Heights never moves, resizes or hooks a Blizzard frame.

This depends on two EllesmereUI internals, `_ECHAT_DB` and `EllesmereUI._chatCFD`. If an EllesmereUI update renames them, Chat Heights turns itself off and says so in chat once per session.
