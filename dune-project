(lang dune 3.14)

(name cs-3110-project)

(generate_opam_files true)

(source
 (github frxyoz/super-complicated-card-game))

(authors "Olric Zeng" "Isabella Wu" "Tran Tran" "Ethan Nan" "Talus Leong")

(package
 (name cs-3110-project)
 (synopsis "A multiplayer card game where every card does something different")
 (description
  "The game engine, a web server and browser client, and the original desktop client.")
 (depends
  (ocaml
   (>= 4.14))
  lwt
  lwt_ppx
  (cohttp-lwt-unix
   (and
    (>= 5.3)
    (< 6.0)))
  yojson
  (ounit2 :with-test))
 (depopts raylib))
