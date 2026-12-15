import std/[options, unittest]
import nimchoo/pkg/activity/segments/display

func s(id: int64, name: string, n: int): Shown =
  Shown(id: id, name: some(name), n: n)

suite "segments display: names with a kept number as a subscript":
  test "a name used once is shown plain, whatever its number":
    check displayNames([s(1, "Cerro Calán", 1)]) == @["Cerro Calán"]
    check displayNames([s(1, "Cerro Calán", 4)]) == @["Cerro Calán"]
  test "nothing at all":
    check displayNames(newSeq[Shown]()).len == 0
  test "shared names show their own kept number, in the order given":
    check displayNames(
      [s(1, "La Dehesa", 1), s(2, "La Dehesa", 3), s(3, "La Dehesa", 2)]
    ) == @["La Dehesa₁", "La Dehesa₃", "La Dehesa₂"]
  test "the number is the climb's own: a gap stays a gap":
    check displayNames([s(1, "A", 1), s(3, "A", 3)]) == @["A₁", "A₃"]
  test "case does not matter for the group, each keeps its own spelling":
    check displayNames([s(1, "la dehesa", 1), s(2, "La Dehesa", 2)]) ==
      @["la dehesa₁", "La Dehesa₂"]
  test "different names are separate groups":
    check displayNames([s(1, "A", 1), s(2, "B", 1), s(3, "A", 2)]) ==
      @["A₁", "B", "A₂"]
  test "a segment not yet named is said to be so, with no number, and is in no group":
    let waiting = Shown(id: 1, n: 0)
    check displayNames([waiting]) == @["not yet named"]
    check displayNames([waiting, Shown(id: 2, n: 0), s(3, "Not yet named", 1)]) ==
      @["not yet named", "not yet named", "Not yet named"]
  test "a number of several digits":
    check subscriptNumber(0) == "₀" and subscriptNumber(12) == "₁₂" and
      subscriptNumber(907) == "₉₀₇"

suite "segments display: reading what a person types":
  test "a typed text is anywhere in a name, but a number it ends in is the whole number":
    check holdsTyped("farellones₁", "farellones₁") and
      holdsTyped("farellones₁", "farell")
    check holdsTyped("farellones₁₂", "farellones") and
      holdsTyped("farellones₁₂", "ones₁₂")
    check not holdsTyped("farellones₁₂", "farellones₁")
    check not holdsTyped("ruta 60", "ruta 6") and holdsTyped("ruta 60 norte", "ruta 60")
    check holdsTyped("ruta 6 y ruta 60", "ruta 6") # (the first is in it whole)
    check holdsTyped("curva 14₅", "curva 14") and
      not holdsTyped("curva 14₅", "curva 1")
      # (a subscript after a number is another number: the climb's)
    check not holdsTyped("farellones", "cuesta")

  test "a number at the end is also read as a subscript; the text as typed is kept too":
    check ordinalForms("Farellones 3") == @["Farellones 3", "Farellones₃"]
    check ordinalForms("farellones3") == @["farellones3", "farellones₃"]
    check ordinalForms("  Farellones   12 ") == @["Farellones   12", "Farellones₁₂"]
    check ordinalForms("Farellones₃") == @["Farellones₃"]
    check ordinalForms("Farellones") == @["Farellones"]
    check ordinalForms("3") ==
      @["3"] # (a number on its own is not a number of something)
    check ordinalForms("Ruta 60") ==
      @["Ruta 60", "Ruta₆₀"] # (a name can really end in a number: both are tried)
  test "the subscript at the end of a name, and without it":
    check endsWithSubscript("Farellones₃") and endsWithSubscript("A₁₂")
    check not endsWithSubscript("Farellones") and not endsWithSubscript("Farellones 3") and
      not endsWithSubscript("")
    check withoutSubscript("Morro La Cabra₁₂") == "Morro La Cabra" and
      withoutSubscript("Plain") == "Plain"
