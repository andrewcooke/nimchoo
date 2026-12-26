## What the window's search (`matches.Search`) needs of text and keys: the text being typed after `/` (`edited`), and where it
## is on a line as drawn (`matchesIn`).  Case and accents do not count (`fold.foldText`).  Pure.

import std/[sequtils, strutils, unicode]
import ../../../core/[columns, keys, line]
import ../fold/fold
import ./laidout

{.push raises: [].}

type Typing* = enum ## what a key does while the text of a search is typed
  tyText ## it changes the text
  tyKeep ## the search is as wanted (Enter)
  tyCancel ## back to where it began (Esc; Backspace with nothing typed)
  tyStay ## nothing (a resize, a key not known)
  tyOther
    ## a key of the window's (an arrow): the search is as wanted, and the key does what it does

func edited*(text: string, k: Key): tuple[what: Typing, text: string] =
  ## The text after the key.  A letter with an accent comes as several keys, a byte each.
  case k.kind
  of kkChar:
    case k.c
    of '\r', '\n':
      (tyKeep, text)
    of '\e':
      (tyCancel, text)
    of '\x7f', '\b':
      if text.len == 0:
        (tyCancel, text)
      else:
        var runes = text.toRunes
        runes.setLen(runes.len - 1)
        (tyText, $runes)
    of ' ' .. '~', '\x80' .. '\xff':
      (tyText, text & k.c)
    else:
      (tyOther, text)
  of kkOther, kkInterrupted:
    (tyStay, text)
  of kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd, kkBackTab,
      kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight, kkEnded:
    (tyOther, text)

func searchable*(text: string): string =
  ## The text as it is looked for (`matchesIn`): "" (nothing) while it is empty or its last letter has not all come.
  if text.validateUtf8 == -1: text.foldText else: ""

func matchesIn*(d: Drawn, place: Place, wanted: string): seq[Place] =
  ## Where `wanted` (`searchable`) is on a place of the cursor on a line as drawn: the columns of each match.
  if wanted.len == 0:
    return
  let text = d.sliced(place.first, place.last).spans.mapIt(it.text).join.foldText
  var at = text.find(wanted)
  while at >= 0:
    let first = place.first + text[0 ..< at].columns
    result.add Place(first: first, last: first + wanted.columns)
    at = text.find(wanted, at + wanted.len)
