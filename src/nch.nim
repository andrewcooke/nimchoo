## nch: the nimchoo command line tool.  What it does with its command line is `nimchoo/head.nim`.

import std/os
import nimchoo/head

{.push raises: [].}

when isMainModule:
  quit runNch(commandLineParams())
