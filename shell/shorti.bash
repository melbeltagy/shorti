# shorti: the list of every command in the repo.

function shorti() {
  cat <<'LIST'
shorti: shell helpers

Run '<cmd> help' for the full command list of any tool.

  d        docker containers     (ls, info, rm, stats, top, pid, bash, ...)
  di       docker images         (ls, pull, rm, info, who, hist, ...)
  dv       docker volumes        (ls, rm, info, who, prune)
  dn       docker networks       (ls, info, rm, mk, conn, disc, ...)
  dsys     docker system         (df, info, events, prune, store [sudo])
  dc       docker compose        (ls, ps, up, down, logs, tail, ...)
  k        kubernetes (kubectl)  (get, desc, logs, ctx, ns, top, events, ...)
  mk       minikube              (up, kup, down, status, ls, ver, kver, update, ...)
  lx       LXD containers        (ls, bash, sh, cp, rm, start, stop, snap, ...)
  lxi      LXD images            (ls, info, rm, pull)
  lxv      LXD storage volumes   (ls, info, rm)
  lxn      LXD networks          (ls, info, rm, mk, leases, conn, disc)
  lxp      LXD storage pools     (ls, info, mk, rm)
  gw       gradle wrapper        (alias for ./gradlew)
  gwu      gradle update         (Gradle and the wrapper files)
  g        git                   (alias for git)
  gg       git gone branches     (delete local branches whose remote is gone)
  sn       snap                  (up, orphans, clean)
  ds       disk space            (usage, top, clean [sudo])
  pkgup    apt + snap + claude update, autoremove, clean, reboot check [sudo]

[sudo] marks commands that need root.
LIST
}
