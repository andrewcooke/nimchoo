## The pages the server may run, as `map` and `plot` offer them (made from their own options): for the tests of the server's
## checks that need pages without the whole registry.

import ../../src/nimchoo/pkg/view/map/params as mapParams
import ../../src/nimchoo/pkg/view/plot/params as plotParams
import ../../src/nimchoo/pkg/registry/subject/subjects
import ../../src/nimchoo/pkg/resource/web/request

let
  mapPage* = pageOf("map", mapSpec(), isWord)
  plotPage* = pageOf("plot", plotSpec(), isWord)
  testPages* = @[mapPage, plotPage]
