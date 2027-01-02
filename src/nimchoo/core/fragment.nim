## A fragment of the database schema: a file of DDL that belongs to a package.  A package keeps its
## fragments, DDL files, in its own directory and lists them in its `package.nim`:
##
##     const package* = Package(fragments: @[fragment("001-schema.sql"), fragment("002-more.sql")])
##
## `fragment` reads `<file>` next to the file that calls it, when the program is compiled, and names the
## fragment `package/file` after the directory.  The database as a whole is made by applying the
## fragments of all packages in dependency order (see pkg/resource/db/store.nim).  The checksum of a fragment is in
## pkg/resource/db/fragment.nim (it needs `hashing`, which is a package and so may not be imported here).

import std/os

{.push raises: [].}

type Fragment* = object
  name*: string ## "package/file", unique
  sql*: string ## DDL only (data is inserted from Nim)

template fragment*(file: static string): Fragment =
  ## The fragment in `<file>` next to the calling source file.
  const dir = instantiationInfo(-1, true).filename.parentDir
  Fragment(name: lastPathPart(dir) & "/" & file, sql: staticRead(dir / file))
