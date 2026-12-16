import std/[options, os, strutils, unittest]
import nimchoo/core/errors
import nimchoo/pkg/resource/download/[fetch, handle, sources]
import ../../support/shims

proc failing(): Env =
  ## A network that answers every request with a 404.
  result.fetcher.head = proc(url: string): Option[int64] {.closure, raises: [].} =
    none(int64)
  result.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
    FetchResult(ok: false, status: 404, message: "the server said 404")
  result.freeBytes = proc(dir: string): Option[int64] {.closure, raises: [].} =
    none(int64)

proc fresh(name: string): string =
  result = getTempDir() / "nch-test-handle" / name
  removeDir(result)

suite "download handle":
  test "offline, a file in the cache is used and a missing one is an OfflineError":
    let dir = fresh("offline")
    var d = newDownloads(dir, failing(), silent())
    d.offline = true
    check d.fetched(geonamesCountryInfo).isNone
    check d.couldNot("the countries") of OfflineError
    createDir(sourceDir(dir, geonamesCountryInfo))
    let path = sourceDir(dir, geonamesCountryInfo) / fileFor(geonamesCountryInfo)
    writeFile(path, "CL\tChile")
    check d.fetched(geonamesCountryInfo) == some(path)

  test "offline, a source that is not kept is not had":
    var d = newDownloads(fresh("offline-notkept"), failing(), silent())
    d.offline = true
    check d.fetchedBytes(mapTiles).isNone
    check d.couldNot("the map's tiles") of OfflineError

  test "what could not be had says why: the last failure told":
    let d = newDownloads(fresh("failed"), failing(), silent())
    check d.fetched(geonamesCountryInfo).isNone
    let e = d.couldNot("the countries")
    check not (e of OfflineError)
    check "cannot get the countries" in e.msg
    check "404" in e.msg

  test "a file refused is deleted, so that it is fetched again":
    let dir = fresh("refused")
    let d = newDownloads(dir, failing(), silent())
    createDir(sourceDir(dir, geonamesCountryInfo))
    let path = sourceDir(dir, geonamesCountryInfo) / fileFor(geonamesCountryInfo)
    writeFile(path, "junk")
    d.refuse(geonamesCountryInfo, "cannot be read", path)
    check not fileExists(path)

  test "an address that failed is not asked for again in the run, and says why again; a new handle asks again":
    var asked = 0
    var env = failing()
    env.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
      inc asked
      FetchResult(ok: false, status: 0, message: "the connection was closed")
    let d = newDownloads(fresh("remembered"), env, silent())
    check d.fetchedBytes(mapTile, "b1/14/1/1").isNone
    check d.fetchedBytes(mapTiles).isNone
    check asked == 2
    check d.fetchedBytes(mapTile, "b1/14/1/1").isNone
    check asked == 2 # (remembered)
    let e = d.couldNot("the roads of tile 14/1/1")
    check "b1/14/1/1" in e.msg and "the connection was closed" in e.msg
      # (the failure of that address, not the last one told)
    check d.fetched(geonamesCountryInfo).isNone and asked == 3
    check d.fetched(geonamesCountryInfo).isNone and asked == 3
    check newDownloads(fresh("remembered"), env, silent())
      .fetchedBytes(mapTile, "b1/14/1/1").isNone
    check asked == 4
