
# nimchoo

* is a small, fast, local, **cli for training data**

* it stores fits data (from sports watches, bike computers, etc) in a
**local database** (no data shared; nothing in the cloud; you can open
it up with standard tools and see what is inside)

* **analysis** of routes, performance, records, etc

* **display** of results at the terminal and in a web browser

* automatic **detection of climbs and segments** in activities

* **automatic naming** of activities, climbs and segments

* heart rate based **fitness / fatigue** models: make as many as you
  like, with your own decay times and measure of effort

* open source, hackable, extensible

## tab completion

`nch` completes its commands, options and the names in your database
(tags, models, landmarks, ...) when you press tab in bash.  to install
it, run once

    nch --install-completion

and start a new shell.  the script goes in
`~/.local/share/bash-completion/completions/` (or
`$BASH_COMPLETION_USER_DIR`), where the bash-completion package finds
it, so that package must be installed.

## technical background

nimchoo is a rewrite of my choochoo project, which was an
over-ambitious kinda-strava.  unlike choochoo, nimchoo:

* stays focussed on the **command line** (no sneaking off trying to be
  strava, or repairing fits files, or...)

* uses an **embedded database** (no more worrying about postgresql)

* will automatically **migrate database schema** (after the first
  release; thanks to claude)

* is written in a single, **fast** language (nim - no more python or
  pandas; there is now a lightning fast fit import)

* should be **easy to install** (like, we might even have executables)

* is unlikely to care about power meters

but it does keep:

* some **smart ideas** about fit parsing, auto-detection of climbs and
  segments

* **gis** in the database (inbuilt support for gegraphic operations).

* the ability to **display complex data in your web browser**.

those decisions (particularly command line and no power) make it
pretty boutique.  that's ok.  i am also trying hard to make it extensible. 
so if someone else does come along, they can contribute more easily.

finally, one significant difference - nimchoo is firmly developed with
ai (claude code).  this simplifies hugely the amount of work that goes
into extracting snippets from choochoo and rewriting them in nim.  i'm
on the fence about ai in general, but as a software engineering tool
it blows my mind.

if i had to choose one thing that makes nimchoo stand out it's the cli
user interface.  you would not believe the time i have spent obsessing
over command parameters.

## testing

    nimble test

builds the program and runs all the tests (about a minute, most of it
the build).  besides what the program itself needs, the tests want:

* **node** (`nodejs`, 20 or later), which runs the tests of the web
  page's javascript.  no packages are needed (nothing from npm), and
  the program itself doesn't use it.

* the fit files that come with
  [choochoo](https://github.com/andrewcooke/choochoo), in `choochoo`
  beside this directory (they are read from `../choochoo/data/test`).

`nimble pages` runs the map in a real browser, which `nimble test`
doesn't.  it needs **firefox** and node, and the network the first time.
`nimble pages times` says how fast the map is with all your rides (on a
copy of the database, for which it needs **sqlite3**).

## eye candy

i'll try get some screenshots here soon.

## licence

nimchoo is free software under the GNU Affero General Public License,
version 3 or later (see LICENSE).  a commercial licence is also
available, for use that does not meet the terms of the AGPL: contact
andrew@acooke.org.  the data it downloads keep their own licences (see
NOTICE).
