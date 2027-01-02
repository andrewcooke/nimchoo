## Completing the names of models (src/nimchoo/pkg/activity/models/completion.nim).

import std/unittest
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/models/completion
import ../../support/completiondb

suite "completing models":
  test "the models and the impulse every user starts with, their own, and only what starts with what is typed":
    let s = freshDb("models")
    let g = s.completing()
    s.close()
    check completeModels(g, "") == @["fatigue", "fitness"]
    check completeModels(g, "FIT") == @["fitness"]
    check completeImpulses(g, "") == @["default"]
    check completeModels(g, "x") == newSeq[string]()
