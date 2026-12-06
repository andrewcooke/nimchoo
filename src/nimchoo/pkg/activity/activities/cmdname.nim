## The name of the command, for the files of this package that log (command.nim imports them, so it cannot
## be defined there).

import ../../../core/optdoc

{.push raises: [].}

const commandName* = "activities" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads
