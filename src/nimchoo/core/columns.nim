## How many columns of a terminal a text takes: most characters one; the wide ones (CJK, Hangul, the fullwidth forms,
## most emoji) two; the marks that combine with the character before them, the invisible ones (joiners, the variation
## selectors) and the control characters none.  What every layout measures (`line.width`, `line.drawnWidth`), so that
## a table with a Chinese or Korean place name in it still lines up, and a line is cut at a column.
##
## The ranges are an abridgement of Unicode's East Asian Width (W and F) and of the general categories Mn, Me and Cf (the
## standard library has neither), enough for the names the program shows.  An emoji drawn from several (a flag, a family
## joined by ZWJ) is counted as its parts, which a terminal may draw narrower; the characters of ambiguous width
## (`·`, `…`, `│`, `█`) are one, as a terminal of a western locale draws them.  Pure.

from std/unicode import Rune, runes, toUTF8

{.push raises: [].}

type Range = tuple[first, last: int32]

const
  zeroRanges: seq[Range] = @[
    (0x0300'i32, 0x036F'i32), # combining diacritical marks
    (0x0483'i32, 0x0489'i32),
    (0x0591'i32, 0x05BD'i32), # Hebrew points
    (0x05BF'i32, 0x05BF'i32),
    (0x05C1'i32, 0x05C2'i32),
    (0x05C4'i32, 0x05C5'i32),
    (0x05C7'i32, 0x05C7'i32),
    (0x0610'i32, 0x061A'i32), # Arabic marks
    (0x064B'i32, 0x065F'i32),
    (0x0670'i32, 0x0670'i32),
    (0x06D6'i32, 0x06DC'i32),
    (0x06DF'i32, 0x06E4'i32),
    (0x06E7'i32, 0x06E8'i32),
    (0x06EA'i32, 0x06ED'i32),
    (0x0E31'i32, 0x0E31'i32), # Thai vowels and tones
    (0x0E34'i32, 0x0E3A'i32),
    (0x0E47'i32, 0x0E4E'i32),
    (0x1AB0'i32, 0x1AFF'i32), # combining marks, extended
    (0x1DC0'i32, 0x1DFF'i32), # combining marks, supplement
    (0x200B'i32, 0x200F'i32), # zero-width space, joiners, direction marks
    (0x202A'i32, 0x202E'i32),
    (0x2060'i32, 0x2064'i32),
    (0x20D0'i32, 0x20FF'i32), # combining marks for symbols
    (0x302A'i32, 0x302D'i32),
    (0x3099'i32, 0x309A'i32),
    (0xFE00'i32, 0xFE0F'i32), # variation selectors
    (0xFE20'i32, 0xFE2F'i32), # combining half marks
    (0xFEFF'i32, 0xFEFF'i32), # zero-width no-break space
    (0x1F3FB'i32, 0x1F3FF'i32), # skin tones (they join the emoji before them)
    (0xE0000'i32, 0xE007F'i32), # tags
    (0xE0100'i32, 0xE01EF'i32), # variation selectors, supplement
  ]
  wideRanges: seq[Range] = @[
    (0x1100'i32, 0x115F'i32), # Hangul jamo
    (0x231A'i32, 0x231B'i32),
    (0x2329'i32, 0x232A'i32),
    (0x23E9'i32, 0x23EC'i32),
    (0x23F0'i32, 0x23F0'i32),
    (0x23F3'i32, 0x23F3'i32),
    (0x25FD'i32, 0x25FE'i32),
    (0x2614'i32, 0x2615'i32),
    (0x2648'i32, 0x2653'i32),
    (0x267F'i32, 0x267F'i32),
    (0x2693'i32, 0x2693'i32),
    (0x26A1'i32, 0x26A1'i32),
    (0x26AA'i32, 0x26AB'i32),
    (0x26BD'i32, 0x26BE'i32),
    (0x26C4'i32, 0x26C5'i32),
    (0x26CE'i32, 0x26CE'i32),
    (0x26D4'i32, 0x26D4'i32),
    (0x26EA'i32, 0x26EA'i32),
    (0x26F2'i32, 0x26F3'i32),
    (0x26F5'i32, 0x26F5'i32),
    (0x26FA'i32, 0x26FA'i32),
    (0x26FD'i32, 0x26FD'i32),
    (0x2705'i32, 0x2705'i32),
    (0x270A'i32, 0x270B'i32),
    (0x2728'i32, 0x2728'i32),
    (0x274C'i32, 0x274C'i32),
    (0x274E'i32, 0x274E'i32),
    (0x2753'i32, 0x2755'i32),
    (0x2757'i32, 0x2757'i32),
    (0x2795'i32, 0x2797'i32),
    (0x27B0'i32, 0x27B0'i32),
    (0x27BF'i32, 0x27BF'i32),
    (0x2B1B'i32, 0x2B1C'i32),
    (0x2B50'i32, 0x2B50'i32),
    (0x2B55'i32, 0x2B55'i32),
    (0x2E80'i32, 0x3029'i32), # CJK radicals, symbols and punctuation
    (0x302E'i32, 0x303E'i32),
    (0x3041'i32, 0x3098'i32), # kana
    (0x309B'i32, 0x33FF'i32),
    (0x3400'i32, 0x4DBF'i32), # CJK ideographs, extension A
    (0x4E00'i32, 0x9FFF'i32), # CJK ideographs
    (0xA000'i32, 0xA4CF'i32), # Yi
    (0xA960'i32, 0xA97F'i32),
    (0xAC00'i32, 0xD7A3'i32), # Hangul syllables
    (0xF900'i32, 0xFAFF'i32), # CJK compatibility ideographs
    (0xFE10'i32, 0xFE19'i32),
    (0xFE30'i32, 0xFE6F'i32),
    (0xFF00'i32, 0xFF60'i32), # fullwidth forms
    (0xFFE0'i32, 0xFFE6'i32),
    (0x16FE0'i32, 0x18CFF'i32), # Tangut, Khitan
    (0x1B000'i32, 0x1B2FF'i32), # kana supplements
    (0x1F004'i32, 0x1F004'i32),
    (0x1F0CF'i32, 0x1F0CF'i32),
    (0x1F18E'i32, 0x1F18E'i32),
    (0x1F191'i32, 0x1F19A'i32),
    (0x1F200'i32, 0x1F2FF'i32),
    (0x1F300'i32, 0x1F320'i32), # emoji
    (0x1F32D'i32, 0x1F335'i32),
    (0x1F337'i32, 0x1F37C'i32),
    (0x1F37E'i32, 0x1F393'i32),
    (0x1F3A0'i32, 0x1F3CA'i32),
    (0x1F3CF'i32, 0x1F3D3'i32),
    (0x1F3E0'i32, 0x1F3F0'i32),
    (0x1F3F4'i32, 0x1F3F4'i32),
    (0x1F3F8'i32, 0x1F3FA'i32),
    (0x1F400'i32, 0x1F43E'i32),
    (0x1F440'i32, 0x1F440'i32),
    (0x1F442'i32, 0x1F4FC'i32),
    (0x1F4FF'i32, 0x1F53D'i32),
    (0x1F54B'i32, 0x1F54E'i32),
    (0x1F550'i32, 0x1F567'i32),
    (0x1F57A'i32, 0x1F57A'i32),
    (0x1F595'i32, 0x1F596'i32),
    (0x1F5A4'i32, 0x1F5A4'i32),
    (0x1F5FB'i32, 0x1F64F'i32),
    (0x1F680'i32, 0x1F6C5'i32),
    (0x1F6CC'i32, 0x1F6CC'i32),
    (0x1F6D0'i32, 0x1F6D2'i32),
    (0x1F6D5'i32, 0x1F6D7'i32),
    (0x1F6DC'i32, 0x1F6DF'i32),
    (0x1F6EB'i32, 0x1F6EC'i32),
    (0x1F6F4'i32, 0x1F6FC'i32),
    (0x1F7E0'i32, 0x1F7EB'i32),
    (0x1F7F0'i32, 0x1F7F0'i32),
    (0x1F90C'i32, 0x1F93A'i32),
    (0x1F93C'i32, 0x1F945'i32),
    (0x1F947'i32, 0x1F9FF'i32),
    (0x1FA70'i32, 0x1FAFF'i32),
    (0x20000'i32, 0x2FFFD'i32), # CJK ideographs, extensions B and on
    (0x30000'i32, 0x3FFFD'i32),
  ]

func within(ranges: seq[Range], c: int32): bool =
  ## Whether `c` is in one of the ranges (sorted, apart).
  var lo = 0
  var hi = ranges.high
  while lo <= hi:
    let mid = (lo + hi) div 2
    if c < ranges[mid].first:
      hi = mid - 1
    elif c > ranges[mid].last:
      lo = mid + 1
    else:
      return true

func columns*(r: Rune): int =
  ## The columns a character takes: 0, 1 or 2.
  let c = int32(r)
  if c < 0x20 or (c >= 0x7F and c < 0xA0):
    0
  elif c < 0x300:
    1
  elif zeroRanges.within(c):
    0
  elif wideRanges.within(c):
    2
  else:
    1

func columns*(text: string): int =
  ## The columns a text takes (`columns` of each of its characters).
  for r in text.runes:
    result += columns(r)

func firstColumns*(text: string, n: int): string =
  ## The longest start of `text` that takes at most `n` columns (a wide character that would cross the edge is left out;
  ## the marks after the last character kept stay with it).
  var used = 0
  for r in text.runes:
    let w = columns(r)
    if used + w > n:
      break
    used += w
    result.add r.toUTF8
