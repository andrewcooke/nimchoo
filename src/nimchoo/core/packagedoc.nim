## The documentation of a package: the `##` comment at the top of its `package.nim`, written once.  `nim doc` makes its
## page; the registry reads it from the source when the program is compiled (`registered`), for `nch packages`; and the
## generator of the registry checks it and puts its first line on the front page (`tools/genregistry.nim`).

import std/strutils
import ./[kinds, manifest]

{.push raises: [].}

func docOf*(text: string): string =
  ## The `##` comment at the top of a source file, without the marks (and the one space after them): "" if there is
  ## none.  Blank lines before it are skipped; it ends at the first line that does not start with `##`.
  var started = false
  var lines: seq[string]
  for line in text.splitLines:
    if line.startsWith("##"):
      started = true
      let rest = line[2 .. ^1]
      lines.add (if rest.startsWith(" "): rest[1 .. ^1] else: rest)
    elif started or line.strip.len > 0:
      break
  result = lines.join("\n").strip(chars = {'\n', ' '})

func summaryOf*(doc: string): string =
  ## The first line of the documentation.
  doc.splitLines[0].strip

func registered*(
    name: string, package: Package, kind: PgKind, path, source: string
): Registered =
  ## The package as the registry lists it: `path` is its directory, `source` the text of its package.nim.
  let doc = docOf(source)
  Registered(
    name: name,
    package: package,
    summary: summaryOf(doc),
    doc: doc,
    path: path,
    kind: kind,
  )
