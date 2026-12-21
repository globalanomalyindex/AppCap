# AppCap makes no network connections

AppCap reads other apps' screens and text, so users have to be able to trust that nothing leaves their machine through it. We decided that AppCap itself never sends or receives data over a network: no accounts, no sync, no telemetry, no crash reporting, and no in-app update checks. Updates arrive through whatever the user installed AppCap with.

The cost is slower feedback on crashes and no way to announce a new version from inside the app. We accept that in exchange for a promise anyone can check by reading the code.

Two things this does not cover. Talking to other programs on the same machine is not a network connection in this sense. And a delivered capture still goes wherever the agent sends its input; that is the agent's behaviour, not AppCap's.
