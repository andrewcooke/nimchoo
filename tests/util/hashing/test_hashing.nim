import std/unittest
import nimchoo/packages/util/hashing/hashing

suite "hashing: SHA-256":
  test "the hex of the hash, lower case; the same for the text and its bytes":
    check sha256Hex("") ==
      "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    check sha256Hex("abc") ==
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    check sha256Hex([byte('a'), byte('b'), byte('c')]) == sha256Hex("abc")
