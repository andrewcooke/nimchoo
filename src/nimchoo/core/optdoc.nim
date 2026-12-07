## What an option is, for people (the usage) and for the shell (tab completion).  It is in `core` so that a command's
## declaration (`CommandDecl.args`) can carry the descriptions of its options and `nch __complete` can read them from the
## registry; the parser that makes them (`args`) re-exports these types.

import std/options
import ./[errors, globals, line]

{.push raises: [].}

type
  Provider* =
    proc(g: Globals, typed: string): seq[string] {.nimcall, raises: [StoreError].}
    ## The values an option may have, from the program's data: the ones that start with what is typed (whatever the case and
    ## accents, if the option is; each provider says).  It opens the database as `g` says (`openStore(g)`), which is
    ## read-only when completing; if it raises `StoreError` (no database, another version) nothing is offered.

  CompletionKind* = enum
    ckNone ## nothing is offered
    ckFile ## a file or a directory
    ckWords ## one of `Completion.words`
    ckDynamic ## whatever `Completion.provide` says, from the program's data

  Completion* = object ## what a shell may offer for the value of an option
    case kind*: CompletionKind
    of ckNone, ckFile:
      discard
    of ckWords:
      words*: seq[string]
    of ckDynamic:
      provide*: Provider

  Arity* = enum
    aFlag ## no value
    aOne ## one value
    aPair
      ## two values, the next two words whatever they are (`--climb-time CLIMB RANGE`): its placeholder is two words
    aOptional
      ## one value that may be left out: the next word is it unless that is an option
    aList ## one value or more (the words up to the next option)
    aListOrNone
      ## any number of values, none among them (`ff --edit m --tags` alone clears the tags): written `[TAG...]`

  OptDoc* = object
    ## what an option is, for people (the usage) and for the shell (completion)
    names*: seq[string] ## "-n", "--first"
    metavar*: Option[string]
      ## the value, as the usage shows it: "N", "TEXT...", "LAT,LON" (none for a flag)
    help*: Line
      ## prose (`~"..."`), wrapped by the usage by words, each keeping its style
    arity*: Arity
    completion*: Completion
    unit*: Option[string]
      ## the unit a bare number is taken to have (`km`), if its value wants one: a guard checks that every distance and
      ## duration does

type HeadOptions* = enum
  ## which of the options before the command (`--db`, `--user`) a command reads: `nch` refuses the others, and its
  ## synopsis shows these
  hoNone ## neither: it reads no database
  hoDb ## `--db`: it reads the database, as no one user (the users, the landmarks)
  hoDbAndUser ## both: it reads one user's data

func headText*(h: HeadOptions): string =
  ## The options as a synopsis writes them before the command.
  case h
  of hoNone: ""
  of hoDb: "[--db PATH]"
  of hoDbAndUser: "[--db PATH] [--user NAME]"

func valueText*(d: OptDoc): string =
  ## The option's value as the usage and the modes write it, after its name: `""`, `" N"`, `" [SHELL]"`, `" [TAG...]"`.
  case d.arity
  of aFlag:
    ""
  of aOne, aPair, aList:
    " " & d.metavar.get
  of aOptional, aListOrNone:
    " [" & d.metavar.get & "]"

type
  PositionalDoc* = object
    ## What may be typed where an option is not (the subject of a view, the paths of `nch import`), for the shell.
    name*: string ## as the modes write it ("SUBJECT"); "" if the command takes none
    completion*: Completion
      ## `ckNone`: nothing is offered (nothing is known, or the command takes none)

  Mode* = object
    ## A mode of a command, as its synopsis shows it: what may be given together (read by `core/modes`, dev/parser.md).
    line*: string ## after `nch COMMAND`: `--edit NAME (--rename NEW | --auto)`
    summary*: Line ## what it does, beside the line in the synopsis
    hidden*: bool
      ## for programs (the page's worker): not in the synopsis, nor offered by completion

  Piece* = object ## a named part of a command's mode lines (`CRITERIA`), written once
    name*: string ## upper case, as the lines write it
    line*: string ## what it stands for, in the same grammar
    words*: Line
      ## what a message calls it: "criteria", "a filter (`--names`, `--tags` ...)"

  ArgsDoc* = object
    ## what a command's arguments are: its options, what is not an option, and the modes they go together in
    options*: seq[OptDoc]
    positional*: PositionalDoc
    modes*: seq[Mode]
      ## none: any option goes with any (the options before the command, `nch`'s own; every command has modes)
    pieces*: seq[Piece]

func mode*(line: string, summary: Line, hidden = false): Mode =
  ## A mode: its line and what it does.
  Mode(line: line, summary: summary, hidden: hidden)

func piece*(name, line: string, words: Line): Piece =
  ## A named part of mode lines.
  Piece(name: name, line: line, words: words)

func completesFrom*(provide: Provider): Completion =
  ## A completion from the program's data.
  doAssert not provide.isNil, "a dynamic completion needs its provider"
  Completion(kind: ckDynamic, provide: provide)
