## What a package says about itself.  `package.nim` in a package's directory holds one constant of this
## type; the name of the package is the name of its directory, so it is not in the value (dev/PACKAGES.md).
## This module imports no package: `core` is below all of them.

import std/options
import ./[extension, fragment, globals, kinds, line, optdoc]
export optdoc, kinds
export fragment

{.push raises: [].}

type
  ContributeProc* = proc(): seq[Contribution] {.nimcall, raises: [].}

  CommandProc* = proc(g: Globals, args: seq[string]): int {.nimcall, raises: [].}
    ## A command: given the options before its name and its own arguments, it returns the exit status.

  ArgsProc* = proc(g: Globals): ArgsDoc {.nimcall, raises: [].}
    ## The arguments a command takes, described: its options and its positionals.  It is given `g` because some options
    ## are offered by other packages (`nch activities` takes the criteria that `g.extensions` holds), and some
    ## positionals are names from the registry (the subjects of a view).

  CommandDecl* = object ## a command that a package provides
    name*: string ## what the user types after `nch`
    summary*: string ## one line, for the usage text
    run*: CommandProc
    args*: ArgsProc
      ## its arguments, for tab completion (`nch __complete`); they come from the same specification that parses them
    settings*: bool
      ## it is an import: it says that it runs (`db/importing`) before anything else, and the script of what was given
      ## by hand (`db/given`) is run before it and after it
    head*: HeadOptions
      ## which of `--db` and `--user`, before its name, it reads (`headOptions` of its command module); `nch` refuses
      ## the others

  AloneDecl* = object
    ## what `nch` runs with no command: one package provides it (the summary), and it has no name, nor arguments
    run*: proc(g: Globals): int {.nimcall, raises: [].} ## it returns the exit status
    intro*: seq[Line]
      ## what the usage of `nch` says of it, a paragraph a line, unwrapped
    tables*: seq[
      tuple[
        name: string,
        lines: proc(g: Globals, room: Room): seq[Line] {.nimcall, raises: [].},
      ]
    ]
      ## the tables of the usage of `nch` (its keys, and from the registry what it shows), each with its heading, laid
      ## out for the room

  PointDecl* = object
    ## An extension point a package defines (`core/extension.nim`), so that it can be listed even with no contributor.
    kind*: PtKind
    name*: string
      ## the point's name: `point.name`, which starts with the package's: "importer/after"
    module*: string ## where the point is declared: "importer/after.nim"
    summary*: string ## one line: what packages may add through it

  Package* = object
    depends*: seq[string] ## the packages whose code and tables it uses, by name
    fragments*: seq[Fragment] ## its DDL, in order
    commands*: seq[CommandDecl]
      ## the commands it provides (only command packages have any)
    alone*: Option[AloneDecl]
      ## what `nch` runs with no command, if this package provides it
    defines*: seq[PointDecl]
      ## the extension points it defines, which other packages contribute to (the registry refuses a contribution
      ## to a point nobody defines)
    contributes*: ContributeProc
      ## what it offers to the extension points of packages below it; nil: nothing.  A proc, because the
      ## values (a step with procs in it) are made at run time, while `package` is a constant

  Registered* = object ## a package with its name, as the generated registry lists them
    name*: string
    package*: Package
    summary*: string ## the first line of the `##` comment of its package.nim
    doc*: string ## the whole `##` comment: what the package is for (`packagedoc`)
    path*: string
      ## its directory, from the top of the project: "src/nimchoo/pkg/library/args/"
    kind*: PgKind ## its pgkind: the directory it sits in (the generator reads it)

func pointDecl*[T](point: ExtensionPoint[T], kind: PtKind, summary: string): PointDecl =
  ## The declaration of `point`, of ptkind `kind`, for its package's `defines`.
  PointDecl(kind: kind, name: point.name, module: point.module, summary: summary)

func unread*(c: CommandDecl, db, user: bool): Option[string] =
  ## The option before the command that was given (`db`: `--db`, `user`: `--user`) and that the command does not read,
  ## if one was: `nch` refuses it, as it would be ignored without a word.
  if user and c.head < hoDbAndUser:
    some("--user")
  elif db and c.head < hoDb:
    some("--db")
  else:
    none(string)
