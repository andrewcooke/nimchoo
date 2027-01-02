## The impulses and the models given by hand, kept in the script of settings (`db/given`): a line for each that the user
## made or changed, which says every value, so that it needs no other of its kind; and one for each of those that every
## user starts with and this one deleted.  While the script is run, `--add` of a name that is there changes it, so the
## line of one that a user starts with is no different from another's.

import std/[sequtils, strutils]
import ../../../core/globals
import ../../resource/db/given
import ../../spine/importer/keep as importerKeep
import ../../spine/user/session
import ../tags/tag
import ./[calc, curve, models]

{.push raises: [].}

func commandOf*(T: typedesc[Named]): string =
  ## What the user types after `nch` for them.
  when T is Impulse: "impulses" else: "models"

func exactNumber(x: float): string =
  ## As it can be read back, the same: "42", "0.1".
  result = $x
  result.removeSuffix(".0")

func valuesOf(i: Impulse): Setting =
  @[
    "--gamma",
    exactNumber(i.gamma),
    "--zero",
    exactNumber(i.zero),
    "--one",
    exactNumber(i.one),
  ]

func valuesOf(m: Model): Setting =
  @["--impulse", m.impulse, "--decay", exactNumber(m.decayD) & "d", "--tags"] &
    m.patterns.mapIt($it)

func isStarting(T: typedesc[Named], name: string): bool =
  ## Whether it is the name of one that every user starts with.
  when T is Impulse:
    name == startingImpulse().name
  else:
    name in startingModels().mapIt(it.name)

func madeLine(st: Session, T: typedesc[Named], name: string): Setting =
  st.ofUser(@[commandOf(T), "--add", name])

func deletedLine(st: Session, T: typedesc[Named], name: string): Setting =
  st.ofUser(@[commandOf(T), "--names", name, "--delete", "-y"])

proc keep*[T: Named](g: Globals, st: Session, t: T) =
  ## It was made, or changed.  Its line goes last: after that of the impulse a model is made from.
  g.forget(st.path, deletedLine(st, T, t.name))
  g.forget(st.path, madeLine(st, T, t.name))
  g.keep(st.path, madeLine(st, T, t.name), valuesOf(t))

proc forget*(g: Globals, st: Session, T: typedesc[Named], name: string) =
  ## There is none of that name now.
  g.forget(st.path, madeLine(st, T, name))
  if isStarting(T, name):
    g.keep(st.path, deletedLine(st, T, name))
