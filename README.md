# cs-3110-project

This is the repository for the final project of CS 3110, Spring 2025, a very complicated card game. This project will be built in Ocaml.

Team Members:

- Olric Zeng (yz3437)
- Isabella Wu (ikw5)
- Tran Tran (tnt54)
- Ethan Nan (emn64)
- Talus Leong (tl952)

## Layout

- `lib/`: the game engine. `game/rules.ml` resolves cards, `game/state.ml` holds the game, and `game/session.ml` runs turns and rounds.
- `web/`: the web version. `web_server.ml` handles HTTP, `room.ml` handles rooms and players, and `static/` is the browser client.
- `bin/`: the original raylib desktop client and its server.
- `practice/`: the same game compiled to JavaScript, for playing against bots with no server. Run `sh practice/build.sh`.
- `art/`: draws the card art into `web/static/art/`.
- `test/`: unit tests, plus 3,000 simulated random games.

See [INSTALL.md](INSTALL.md) to run or deploy it and [RULES.md](RULES.md) for the rules.

GENAI USAGE:

- Isabella: used copilot to brainstorm debugging in structural errors. (ex. fixing the segment that consults all players when an interception is valid before moving onto the next turn)
- Olric: used claude code to help implement the equipment cards, which are the most complex part of the game. I had to explain the intended behavior of each card and how they interact with each other, and claude was able to generate code that correctly implemented these mechanics. I also used claude to help write unit tests for the new equipment card logic. Additionally, Claude helped me write out RULES.md, however, all rules and interactions were designed by the team, and I just used claude to write them out in a clear and organized way.
- Isabella (December 2026): used Claude to finish the unfinished cards, fix rule bugs, and build the web server and browser client.

Card art: redrawn in one style from Isabella Wu's original sketches. The drawings are code: edit `art/draw_cards.py` and run `python3 art/draw_cards.py` to change one.

Fonts: Mali and Alegreya Sans, both under the SIL Open Font License 1.1.
