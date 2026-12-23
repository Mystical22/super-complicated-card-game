# Installation

## Play in the browser

```bash
opam install . --deps-only --with-test
dune build ./web/web_server.exe
dune exec ./web/web_server.exe
```

Open http://localhost:8080. To try it alone, open a second tab: each tab is a
separate player. Run it from the project folder, since it reads `web/static`
and `assets` from there. Set `PORT` to use another port.

Friends on the same Wi-Fi can join at `http://<your computer's IP>:8080`.

## Put it online

The repo includes a `Dockerfile` and a `render.yaml` for Render's free plan.

1. Push the repo to GitHub.
2. In Render, choose **New > Blueprint** and pick the repo.
3. When the deploy finishes, open the `onrender.com` link and share it.

The free plan sleeps after 15 minutes without traffic and takes about a minute
to wake. Games are kept in memory, so a restart or redeploy ends any game in
progress. Any other host that runs a Docker container works too; it needs to
stay at one instance.

## Tests

```bash
dune build @test/runtest
```

## Original desktop client

Needs raylib: `opam install raylib`, then

```bash
dune exec bin/main.exe server
dune exec bin/main.exe client
```

It only lets you pick a target for basic attacks, so use the web version for the
full game.
