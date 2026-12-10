## The cache directory: the files commands make, the files built into the program, and their names.
##
## A command with a graphical result makes its file here (a GeoJSON file and a page for the map, the series of a plot),
## named by the command and its options spelt out (`map-activities-routes.geojson`) and made again on every request: a
## file is never "current", it is what the last request made.  The server (`web`) serves these files.  `nch cache` says
## what is there, by kind, and how big; `nch cache KIND...` lists the files; `nch cache --delete KIND...` deletes what
## can be made again (it asks first, as every delete does), and the author's own files too with `--everything`.
##
## **The files built into the program** (`unpack.nim`: the FIT profile, the licence notice, the page templates, the
## themes) are unpacked to the `system/` part, for the author to edit, and never overwritten once changed; delete one to
## get the built-in version again.  A manifest at the top of the directory records the hash of each file unpacked, which
## tells the program's files from the author's.

import ../../../core/manifest
import ./command

const package* = Package(
  depends: @["args", "atomic", "hashing", "ui"],
  fragments: @[],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary:
        "the files outside the database (downloads, generated files): show them, delete them",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
)
