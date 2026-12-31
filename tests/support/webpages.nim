## The pages the server may run, as `map` offers its own (made from its options): for the tests of the server's checks
## that need pages without the whole registry.

import ../../src/nimchoo/pkg/resource/web/request
import ../../src/nimchoo/pkg/view/map/params

let
  mapPage* = pageOf("map", mapSpec())
  testPages* = @[mapPage]
