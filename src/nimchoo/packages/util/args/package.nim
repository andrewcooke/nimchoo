## One command-line parser for all the commands, and the usage text made from the same descriptions.
##
## A command describes its options as a list (`Opt`s made with `flag()`, `text()`, `number()`, `whole()`, `custom()` and
## `listOption()`).  Each option carries its description, which the compiler requires: its names, the placeholder for its
## value, its help, whether it is indented under the option before it (`level`: `--rename` under `--edit`), and what could
## complete it (`OptDoc`).  The option list of a command's usage is made from the descriptions (`usage.nim`), wrapped to the
## width of the terminal (`ui/live.helpWidth`), so it cannot differ from what the parser accepts; only the introduction and
## the notes are written by hand.  A package that offers an option to another command (the criteria of `activities`) hands
## over just the description.
##
## A command declares its **modes** (dev/parser.md): what may be given together, as the lines of its synopsis
## (`--edit NAME (--rename NEW | --auto)`, read by `core/modes`), and the synopsis is made from them (`usage.modeSynopsis`).
## `parseModes()` reads the options into a builder, finds the mode they fit (or says, in words made from the modes, what does
## not go together), and the command's own `finish()` turns the builder into the answer, knowing the mode: a `Parsed[T]`,
## which is valid parameters (a variant on the action, so that a combination of options that means nothing cannot be
## represented), a request for help, or a problem (a sentence that does not name the option).  An option's `apply` returns
## `fine` or `refuse("...")`; an option is given at most once (a list given twice is one list).  A command not yet given
## modes uses `parseCommand()`, its `finish()` checking the combinations by hand.  What the page of a command may be given in
## its address is its hidden mode's options (its worker's), each with a check of its value (`valid`).

import ../../../core/manifest

const package* = Package(depends: @["ui"], fragments: @[])
