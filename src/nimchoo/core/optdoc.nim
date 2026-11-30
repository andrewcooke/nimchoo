## What an option is, for people (the usage) and for the shell (tab completion).  It is in `core` so that a command's
## declaration (`CommandDecl.args`) can carry the descriptions of its options and `nch __complete` can read them from the
## registry; the parser that makes them (`util/args`) re-exports these types.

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
    aOptional
      ## one value that may be left out: the next word is it unless that is an option
    aList ## any number of values (words up to the next option)

  OptDoc* = object
    ## what an option is, for people (the usage) and for the shell (completion)
    names*: seq[string] ## "-n", "--newest"
    metavar*: Option[string]
      ## the value, as the usage shows it: "N", "TEXT...", "LAT,LON" (none for a flag)
    help*: Line
      ## prose (`~"..."`), wrapped by the usage by words, each keeping its style
    arity*: Arity
    completion*: Completion
    level*: int
      ## 0, or 1 for an option that goes with the one before it (`--rename` under `--edit`): indented

type
  PositionalDoc* = object
    ## What may be typed where an option is not (the subject of a view, the paths of `nch import`), for the shell.
    name*: string ## as the modes write it ("SUBJECT"); "" if the command takes none
    completion*: Completion
      ## `ckNone`: nothing is offered (nothing is known, or the command takes none)
    most*: Option[int] ## how many there may be; none: any number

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
    command*: string ## its name ("plot"), for messages
    options*: seq[OptDoc]
    positional*: PositionalDoc
    modes*: seq[Mode]
      ## none: any option goes with any (the commands not yet given modes)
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
