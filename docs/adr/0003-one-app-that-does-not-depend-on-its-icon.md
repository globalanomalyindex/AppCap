# AppCap is one desktop app that does not depend on its icon

People who use desktop coding agents may never open a terminal, so AppCap has to be installable, set up and used without one. We decided that AppCap is a single app running in the background, with a menu bar or tray icon where the desktop offers one, rather than a system service driven by a command-line tool.

An icon cannot be relied on: stock GNOME has no tray, and macOS can hide a menu bar icon without the app knowing. So nothing is reachable only through the icon, and opening AppCap again shows its settings. The `appcap` command is optional and talks to the running app. On macOS, AppCap is an app bundle, so that permissions are granted to AppCap itself and not to a terminal.
