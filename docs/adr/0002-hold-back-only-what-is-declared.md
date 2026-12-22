# AppCap holds back only what is declared

AppCap keeps something out of a capture only when an app or the operating system states the fact it rests on: a secure field, an excluded app, a capture-protected window. It does not guess. It does not pattern-match for keys or tokens, alter screenshots, recognise private browser windows from their titles, or exclude by website or window title. A rule that sometimes fails silently looks like a guarantee and gets relied on, so everything else in a deliberately taken capture goes through whole, including secrets in ordinary text and in off-screen text.

Other tools do filter and redact, for example Windows Recall and Screenpipe. They capture without being asked each time. AppCap captures only on a trigger.

## Consequences

A password revealed with "show password" can appear in the screenshot and the window text. A password manager's web page or browser extension can be captured. The documentation has to say both.
