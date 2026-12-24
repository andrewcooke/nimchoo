import std/unittest
import nimchoo/pkg/reference/names/passroad

suite "names: a road named after a pass":
  test "by its first word, or its last, whatever their case, and only with a name":
    for name in [
      "Cuesta Barriga", "cuesta de Chacabuco", "Col du Galibier",
      "Colle delle Finestre", "Passo dello Stelvio", "Kirkstone Pass",
    ]:
      check name.isPassRoad
    for name in [
      "", "Cuesta", "Pass", "Camino a Farellones", "Pasaje La Cuesta",
      "Bombero Guido Cuesta M.", "Puerto Montt", "Paso Hondo", "Alto Jahuel",
      "Portezuelo", "Kendal Bypass", "Colón", "College Road",
    ]:
      check not name.isPassRoad
