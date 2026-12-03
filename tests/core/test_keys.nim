import std/unittest
import nimchoo/core/keys

proc keysOf(text: string, interrupted = false): seq[Key] =
  ## The keys the bytes of `text` make (then the end of the input, or an interruption).
  var i = 0
  let b = Bytes(
    read: proc(): Byte =
      if i < text.len:
        inc i
        (true, text[i - 1], false)
      else:
        (false, '\0', interrupted),
    ready: proc(): bool =
      i < text.len,
  )
  while true:
    let k = keyOf(b)
    result.add k
    if k.kind in {kkEnded, kkInterrupted}:
      break

suite "keys: from bytes":
  test "characters, the arrows as their sequences, then the end":
    let ks = keysOf("q\e[C\e[D\eOA\e[B\r")
    check ks.len == 7
    check ks[0].kind == kkChar and ks[0].c == 'q'
    check ks[1].kind == kkRight and ks[2].kind == kkLeft
    check ks[3].kind == kkUp and ks[4].kind == kkDown
    check ks[5].kind == kkChar and ks[5].c == '\r'
    check ks[6].kind == kkEnded
  test "Escape alone is Escape; an unknown sequence is Escape":
    let ks = keysOf("\e")
    check ks[0].kind == kkChar and ks[0].c == '\e' and ks[1].kind == kkEnded
    check keysOf("\e[Z")[0].c == '\e'
  test "an interrupted wait is a key of its own":
    check keysOf("", interrupted = true)[0].kind == kkInterrupted
