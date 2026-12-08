# porch

Porch is a program orchestration tool, inspired by expect(1) but scripted with
lua.  This utility allows scripted manipulation of programs for, e.g., testing
or automation purposes.  Orch drives spawn processes over a pts(4)
pseudo-terminal, which allows for a broader range of interactions with a program
under orchestration.

The authoritative source for this software is located at
https://git.kevans.dev/kevans/porch, but it's additionally mirrored to
[GitHub](https://github.com/kevans91/porch) for user-facing interactions.  Pull
requests and Issues are open on GitHub.

## Structure

The project is structured as such:
  - src: the porch(1) driver for orch(5) scripts
  - lib: the C side of porch functionality
  - share/lua: the Lua side of porch functionality
  - share/examples, share/man: supporting materials
  - tests: functional tests
  - tools: helpers for development

## Development

tools/porch-dev runs porch(1), porchgen(1) or rporch(1) out of a build directory
using the Lua modules in this tree, rather than any that may be installed, e.g.:

    tools/porch-dev -f script.orch -- cat

It also runs tests the same way that `make check` does, either the whole suite
or just the ones named:

    tools/porch-dev test one_basic test_basic

Either way, the build is brought up to date first.  The build directory defaults
to build/, but another may be specified with -B or `$PORCH_BUILDDIR`.

## Notes for porting

porch(1) strives to be portable.  Currently supported platforms:
 - FreeBSD
 - OpenBSD
 - NetBSD
 - macOS
 - Linux (tested on Ubuntu only)

We build on all of the above platforms.  To build and actually use porch, one
needs:

 - cmake
 - liblua + headers (porch(1) supports 5.2+)
 - a compiler
 - this source tree

CMake's built-in FindLua support will be used, but you may need to tweak the
following variables for install:

 - LUA_MODLIBDIR (default: /usr/local/lib/lua/MAJOR.MINOR) - path to install lua
    shared library modules
 - LUA_MODSHAREDIR (default: /usr/local/share/lua/MAJOR.MINOR) - path to install
    lua .lua modules
