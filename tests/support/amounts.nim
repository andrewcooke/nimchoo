## An amount compared with its text, as the tests of the writers of units say what they write (`km(5549.0) == "5.5km"`);
## where it is shown, its units in `unit`, is tested in `core/test_markup`.
import nimchoo/core/line

{.push raises: [].}

func `==`*(a: Amount, text: string): bool =
  ## Whether the amount is written as `text`.
  $a == text
