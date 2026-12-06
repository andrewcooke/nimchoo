## What a package says about itself.  `package.nim` in a package's directory holds one constant of this
## type; the name of the package is the name of its directory, so it is not in the value (dev/PACKAGES.md).
## This module imports no package: `core` is below all of them.

import std/options
import ./[extension, fragment, globals, optdoc]
export optdoc
export fragment

{.push raises: [].}

type
  ContributeProc* = proc(): seq[Contribution] {.nimcall, raises: [].}

  CommandProc* = proc(g: Globals, args: seq[string]): int {.nimcall, raises: [].}
    ## A command: given the options before its name and its own arguments, it returns the exit status.

  ArgsProc* = proc(g: Globals): ArgsDoc {.nimcall, raises: [].}
    ## The arguments a command takes, described: its options and its positionals.  It is given `g` because some options
    ## are offered by other packages (`nch activities` takes the criteria that `g.extensions` holds), and some positionals
    ## are names from the registry (the subjects of a view).

  CommandDecl* = object ## a command that a package provides
    name*: string ## what the user types after `nch`
    summary*: string ## one line, for the usage text
    run*: CommandProc
    args*: ArgsProc
      ## its arguments, for tab completion (`nch __complete`); they come from the same specification that parses them
    head*: HeadOptions
      ## which of `--db` and `--user`, before its name, it reads (`headOptions` of its command module); `nch` refuses the
      ## others

  PtKind* = enum
    ## The kind of an extension point (its ptkind): what it is for, between the package that defines it and those that
    ## contribute.  In the order `nch packages --points` lists them: the reach-ups, the exceptions, last.
    ptkPresentation
    ptkPipeline
    ptkVariant
    ptkReachUp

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
    doc*: string
      ## the whole `##` comment: what the package is for (the generator reads it from the file)
    path*: string
      ## its directory, from the top of the project: "src/nimchoo/packages/util/args/"

const ptKinds*: array[PtKind, tuple[name, what: string]] = [
  ptkPresentation: (
    "presentation",
    "data pushed up to a view, which draws it without knowing who made it",
  ),
  ptkPipeline: ("pipeline", "work done by other packages while the import writes"),
  ptkVariant: (
    "variant",
    "an open list, which the package that defines it goes through without knowing its members",
  ),
  ptkReachUp: (
    "reach-up",
    "a command low down needs something of a package above it: the point exists only because no command may hide a cycle",
  ),
] ## the name of each ptkind, and what it is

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
