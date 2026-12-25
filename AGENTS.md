# fanime: notes for agents

This is the iOS app of fanime. **It also has a website and an Android version. When you change something here, do not forget to make the same change there.**

| Folder | What it is | Repo |
|---|---|---|
| `../fanime-web` | website (the fanime web page and server) | https://github.com/hifebriansyah/fanime-web |
| `../fanime-android` | Android app (plain Java) | https://github.com/hifebriansyah/fanime-android |

- Nothing is shared by code: each project has its own copy, so every change has to be made by hand in each one.
- Keep the same in all three: the server API (`main.go` in the website project), the lists, the player (skipping, next episode, speeds), the texts, and the colours.
- A change that only concerns this platform (a build setting, a platform bug) stays here. Say so when you finish.
- If you cannot change or test another version now, tell the user which one is behind and what is missing.
- Each project is its own git repo: commit in each one, and keep each `README.md` current.
