## What the shell is offered (core/complete.nim): the commands, the options, the values of an option, from the
## descriptions of the options alone.

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[complete, errors, globals, line, manifest, optdoc]
import nimchoo/pkg/library/args/args
import nimchoo/head
from nimchoo/registry import commands, extensions

func opt(names: openArray[string], arity = aFlag, completion = Completion()): OptDoc =
  OptDoc(names: @names, arity: arity, completion: completion)

proc userProvider(
    g: Globals, typed: string
): seq[string] {.nimcall, raises: [StoreError].} =
  ## Offers the users `bob` and `alice` that start with what is typed, and the database `g` points at, to see it is passed.
  for u in ["bob", "alice", g.user.get(""), "bob"]:
    if u.len > 0 and u.startsWith(typed):
      result.add u

proc failingProvider(
    g: Globals, typed: string
): seq[string] {.nimcall, raises: [StoreError].} =
  raiseStore("the database is not there")

proc headDocs(): seq[OptDoc] =
  ## A head of a made-up program, to test the completion itself with (each kind of option); the real one is `headSpec`,
  ## below.
  @[
    opt(["--db"], aOne, Completion(kind: ckFile)),
    opt(["--user"], aOne, completesFrom(userProvider)),
    opt(["--no-network"]),
    opt(["--shell"], aOptional, Completion(kind: ckWords, words: @["bash", "zsh"])),
    opt(["-h", "--help"]),
  ]

func sizeOptions(): seq[OptDoc] =
  @[
    opt(["-n", "--newest"], aOne),
    opt(["--kind"], aOne, Completion(kind: ckWords, words: @["big", "small", "bigger"])),
    opt(["--delete"], aList, Completion(kind: ckWords, words: @["all", "some"])),
    opt(["--profile"], aOne, Completion(kind: ckFile)),
    opt(["--force"]),
  ]

proc sizeDocs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ArgsDoc(options: sizeOptions())

proc viewDocs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## a command with one positional, from a list (as a view's subject)
  ArgsDoc(
    options: sizeOptions(),
    positional: PositionalDoc(
      completion: Completion(kind: ckWords, words: @["apples", "apricots", "pears"])
    ),
  )

proc pathDocs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## a command with any number of positionals, files (as `import`)
  ArgsDoc(
    options: sizeOptions(),
    positional: PositionalDoc(completion: Completion(kind: ckFile)),
  )

proc sizeCommands(): seq[CommandDecl] =
  @[
    CommandDecl(name: "size", args: sizeDocs),
    CommandDecl(name: "sort", args: sizeDocs),
    CommandDecl(name: "map", args: sizeDocs),
    CommandDecl(name: "view", args: viewDocs),
    CommandDecl(name: "load", args: pathDocs),
    CommandDecl(name: "undeclared"),
  ]

proc offered(line: varargs[string]): seq[string] =
  let o = complete(headDocs(), sizeCommands(), Globals(), @line)
  doAssert o.kind == okWords, "expected words"
  o.words

proc filesOffered(line: varargs[string]): bool =
  complete(headDocs(), sizeCommands(), Globals(), @line).kind == okFiles

suite "tab completion: commands and the options before them":
  test "nothing typed offers the commands, in order":
    check offered("") == @["load", "map", "size", "sort", "undeclared", "view"]

  test "the start of a command offers the commands that start so":
    check offered("s") == @["size", "sort"]
    check offered("x") == newSeq[string]()

  test "an option before the command offers the head options; the short ones only when asked for":
    check offered("--") == @["--db", "--user", "--no-network", "--shell", "--help"]
    check offered("-") == @["--db", "--user", "--no-network", "--shell", "-h", "--help"]
    check offered("--no-n") == @["--no-network"]

  test "after head options the commands are offered again":
    check offered("--no-network", "") ==
      @["load", "map", "size", "sort", "undeclared", "view"]
    check offered("--user", "bob", "s") == @["size", "sort"]

  test "the value of a head option is not a command, and a file option offers files":
    check offered("--user", "") == @["bob", "alice"] # (what its provider says)
    check filesOffered("--db", "")
    check filesOffered("--no-network", "--db", "x", "--db", "")

  test "an unknown option before the command, or an unknown command, offers nothing":
    check offered("--nope", "") == newSeq[string]()
    check offered("nope", "") == newSeq[string]()
    check offered("undeclared", "") == newSeq[string]()

suite "tab completion: values from the program's data":
  test "the provider is asked, with what is typed, and what it says is offered, once each":
    check offered("--user", "") == @["bob", "alice"]
    check offered("--user", "a") == @["alice"]
    check offered("--user", "z") == newSeq[string]()

  test "the provider gets the Globals the caller made":
    let o = complete(
      headDocs(), sizeCommands(), Globals(user: some("carol")), @["--user", "c"]
    )
    check o.words == @["carol"]

  test "a provider that fails offers nothing, and nothing is raised":
    let docs = @[opt(["--name"], aOne, completesFrom(failingProvider))]
    let cmds = @[
      CommandDecl(
        name: "x",
        args: (
          proc(g: Globals): ArgsDoc {.nimcall, raises: [].} =
            ArgsDoc(options: @[opt(["--name"], aOne, completesFrom(failingProvider))])
        ),
      )
    ]
    check complete(docs, cmds, Globals(), @["x", "--name", ""]).words.len == 0

  test "a dynamic completion cannot be made without its provider":
    expect AssertionDefect:
      discard completesFrom(nil)

suite "tab completion: an option whose value may be left out":
  test "its value is offered, until an option or a command is typed":
    check offered("--shell", "") == @["bash", "zsh"]
    check offered("--shell", "z") == @["zsh"]
    check offered("--shell", "-") ==
      @["--db", "--user", "--no-network", "--shell", "-h", "--help"]

  test "the word after it is its value if it is not an option, so the command is not offered":
    check offered("--shell", "bash", "s") == @["size", "sort"]
    check offered("--shell", "--no-network", "s") == @["size", "sort"]

suite "tab completion: the options of a command":
  test "an empty word after the command offers the long names, in the order they are declared":
    check offered("size", "") ==
      @["--newest", "--kind", "--delete", "--profile", "--force"]

  test "a single dash also offers the short names":
    check offered("size", "-") ==
      @["-n", "--newest", "--kind", "--delete", "--profile", "--force"]
    check offered("size", "--k") == @["--kind"]

  test "head options may come before the command":
    check offered("--db", "x.db", "--user", "bob", "size", "--f") == @["--force"]

  test "the value of an option is offered, by what the option says":
    check offered("size", "--kind", "") == @["big", "small", "bigger"]
    check offered("size", "--kind", "big") == @["big", "bigger"]
    check filesOffered("size", "--profile", "")
    check offered("size", "--newest", "") == newSeq[string]()

  test "a value that looks like an option is still the value":
    check offered("size", "--newest", "-5", "--f") == @["--force"]
    check offered("size", "--newest", "-") == newSeq[string]()

  test "a flag takes no value: the next word is an option or a positional":
    check offered("size", "--force", "--k") == @["--kind"]

  test "a list option offers its values until the next option, which ends it":
    check offered("size", "--delete", "") == @["all", "some"]
    check offered("size", "--delete", "all", "") == @["all", "some"]
    check offered("size", "--delete", "all", "-") ==
      @["-n", "--newest", "--kind", "--delete", "--profile", "--force"]
    check offered("size", "--delete", "all", "--force", "") ==
      @["--newest", "--kind", "--delete", "--profile", "--force"]

  test "bash breaks words at '=': `--kind=b` is `--kind`, `=`, `b`, and the `=` is not a word":
    check offered("size", "--kind", "=", "b") == @["big", "bigger"]
    check offered("size", "--kind", "=") == @["big", "small", "bigger"]
    check filesOffered("size", "--profile", "=")

  test "a command that declares no options offers nothing":
    check offered("undeclared", "--") == newSeq[string]()

  test "a positional is offered what its command says, with the options when nothing is typed":
    check offered("view", "ap") == @["apples", "apricots"]
    check offered("view", "") ==
      @[
        "apples", "apricots", "pears", "--newest", "--kind", "--delete", "--profile",
        "--force",
      ]
    check offered("view", "--force", "p") == @["pears"]
    check offered("view", "--newest", "3", "a") ==
      @["apples", "apricots"] # (the value of an option is no positional)
    check offered("view", "--delete", "all", "") ==
      @["all", "some"] # (after a list option, its values)
    check offered("size", "x") == newSeq[string]()
      # (a command that says nothing of its positionals)

  test "positionals that are files are the shell's, any number of them":
    check filesOffered("load", "")
    check filesOffered("load", "a.fit", "b")
    check offered("load", "a.fit", "-") ==
      @["-n", "--newest", "--kind", "--delete", "--profile", "--force"]

  test "no words offers nothing":
    check complete(headDocs(), sizeCommands(), Globals(), @[]).words.len == 0

suite "tab completion: the real commands":
  test "every command of every package says what its options are":
    for c in commands:
      check not c.args.isNil

  test "every option the commands describe has a name, and a value placeholder when it takes one":
    for c in commands:
      for d in c.args(Globals()).options:
        check d.names.len > 0
        check (d.arity == aFlag) == d.metavar.isNone

  test "a list option has a plural name and an item with an ellipsis for its placeholder":
    const actions = [
      ("cache", "--delete"),
      ("tags", "--add"),
      ("activities", "--sort"),
      ("climbs", "--sort"),
      ("segments", "--sort"),
    ] # (an action keeps its name: `--delete KIND...`, `--add TAG...`, `--sort KEY...`)
    for c in commands:
      for d in c.args(Globals()).options:
        if d.arity in {aList, aListOrNone}:
          checkpoint c.name & " " & d.names.join(", ")
          check d.names.anyIt(it.startsWith("--") and it.endsWith("s")) or
            d.names.anyIt((c.name, it) in actions)
          check d.metavar.get.endsWith("...")

  test "the head is nch's own: its options, and their values":
    let g = Globals(extensions: extensions)
    check complete(headSpec().docs, commands, g, @["--"]).words ==
      headSpec().docs.mapIt(it.names).concat.filterIt(it.startsWith("--"))
    check complete(headSpec().docs, commands, g, @["--install-completion", ""]).words ==
      @["bash"]

  test "every distance, duration and category in input carries its unit, and only those ask for one":
    for c in commands:
      for d in c.args(Globals()).options:
        checkpoint c.name & " " & d.names.join(", ")
        let wantsUnit =
          d.metavar.isSome and
          d.metavar.get in ["DISTANCE", "DURATION", "RANGE", "CAT..."]
        check d.unit.isSome == wantsUnit

  test "the commands offered are those of the registry":
    let o = complete(headSpec().docs, commands, Globals(), @[""])
    check o.kind == okWords
    check commands.mapIt(it.name).allIt(it in o.words)

  test "a view's SUBJECT is offered the subjects that have frames for it":
    let g = Globals(extensions: extensions)
    check complete(headSpec().docs, commands, g, @["plot", "act"]).words ==
      @["activities", "activity"]
    check complete(headSpec().docs, commands, g, @["map", "act"]).words ==
      @["activities"] # (the inside of an activity is no map)
    check complete(headSpec().docs, commands, g, @["calendar", "c"]).words == @[
      "climbs"
    ]
    check complete(headSpec().docs, commands, g, @["plot", "activity", "act"]).words.len ==
      0
    check complete(headSpec().docs, commands, g, @["import", ""]).kind == okFiles

suite "tab completion: by the modes":
  proc modeDocs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
    ## a command with modes: list (a subject, `--kind`), and `--stop` alone
    ArgsDoc(
      options: @[
        OptDoc(names: @["--kind"], arity: aOne, metavar: some("K")),
        opt(["--stop"]),
        OptDoc(names: @["--names"], arity: aList, metavar: some("N...")),
      ],
      positional: PositionalDoc(
        name: "SUBJECT",
        completion: Completion(kind: ckWords, words: @["apples", "pears"]),
      ),
      modes:
        @[mode("[SUBJECT] [--kind K] [--names N...]", ~"list"), mode("--stop", ~"stop")],
    )

  proc modeOffered(line: varargs[string]): seq[string] =
    complete(
      headDocs(), @[CommandDecl(name: "shown", args: modeDocs)], Globals(), @line
    ).words

  test "only what can still fit a mode, and not an option given already (but a list)":
    check modeOffered("shown", "--") == @["--kind", "--stop", "--names"]
    check modeOffered("shown", "--kind", "big", "--") == @["--names"]
    check modeOffered("shown", "--names", "a", "--") == @["--kind", "--names"]
    check modeOffered("shown", "--stop", "--") == newSeq[string]()
    check modeOffered("shown", "--stop", "") == newSeq[string]() # (no subject)
    check modeOffered("shown", "apples", "--") == @["--kind", "--names"]
    check modeOffered("shown", "apples", "") ==
      @["--kind", "--names"] # (one subject at most: the options that still fit)

proc timeDocs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## a command with an option of two values (as `--climb-time CLIMB RANGE`)
  ArgsDoc(
    options: @[
      opt(
        ["--time"], aPair, Completion(kind: ckWords, words: @["farellones", "fuente"])
      ),
      opt(["--force"]),
    ]
  )

suite "tab completion: an option of two values":
  test "the first is offered as the option says; the second, nothing; then the options again":
    let cmds = @[CommandDecl(name: "time", args: timeDocs)]
    proc offer(line: varargs[string]): Offer =
      complete(headDocs(), cmds, Globals(), @line)

    check offer("time", "--time", "f").words == @["farellones", "fuente"]
    check offer("time", "--time", "farellones", "").words.len == 0
    check offer("time", "--time", "farellones", "-").words.len == 0
      # (a range may start with a dash: it is not an option)
    check offer("time", "--time", "farellones", "-1h", "--f").words == @["--force"]
