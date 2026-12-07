## One command-line parser for all the commands, and the usage text made from the same descriptions.
##
## A command describes its options as a list (`Opt`s made with `flag()`, `text()`, `number()`, `whole()`, `custom()`, `customFlag()`,
## `optionalValue()` and `listOption()`; an option of two values, `aPair`, as `--climb-time CLIMB RANGE`, is an `Opt` with
## `applyPair`).  Each option carries its description, which the compiler requires: its names, the placeholder for its
## value, its help, and what could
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
## `fine` or `refuse("...")`.  What every option is spared, as the parser does it: an option is given at most once (a list
## given twice is one list, handed to its option once, and has a value unless its arity is `aListOrNone`); an empty value
## (`--x ""`, `--x=`) is refused; and a value its check refuses (`valid`, a `Check`: `--frames` and `isWord`) is refused in
## the check's words, on the command line and in a page's address (the hidden mode's options, the worker's).  The words are
## read once, by `core/modes.readWords`, which the server's matching of an address and tab completion also use.

import ../../../core/manifest

const package* = Package(depends: @["ui"], fragments: @[])
