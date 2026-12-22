# PROTOTYPE: which delivery path works?

Throwaway code for [Which delivery path works with Claude Code and Codex CLI on macOS?](https://github.com/globalanomalyindex/AppCap/issues/10). It is not AppCap code and is never merged. The results are in that issue.

It delivers a made-up capture (screenshot, 325 lines of window text, app context) into a Claude Code or Codex CLI window in Terminal by 16 different routes, checks what arrived by reading the window through the Accessibility API, and times each step. The routes are listed at the top of `harness.swift`.

## Run it

```sh
./run.sh        # build and start
./run.sh stop
```

macOS asks for the Accessibility permission for **AppCapProto**, a small app built in `~/Library/Caches/appcap-delivery-prototype`. The harness posts only Ctrl+V, Cmd+V, Ctrl+C and typed text, never Return, and only into Terminal windows it opened itself.

Commands go into a file and results come out in a log:

```sh
R=~/Library/Caches/appcap-delivery-prototype/run
echo "open claude $(which claude)" > $R/cmd
echo "deliver h claude" > $R/cmd
echo "repeat o claude 10" > $R/cmd
tail -f $R/results.log
```

Hotkeys deliver to the test window you used last: Ctrl+Option+1 (route a), 2 (o), 3 (h), 4 (c), and 0 clears the input.

`raw-reader.py` stands in for an agent and reports how fast the terminal itself hands over a paste.

## Remove it

Run `./run.sh stop`, delete `~/Library/Caches/appcap-delivery-prototype`, and remove AppCapProto under System Settings > Privacy & Security > Accessibility.
