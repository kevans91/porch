--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local core = require('porch.core')

-- Our own references, held in a table so that we can drop them explicitly, and
-- a weak reference to the process so that we can tell if it's been collected.
-- A full collection also runs any pending finalizers before it returns, so a
-- single one is enough for each step below.
local refs = {}
local procs = setmetatable({}, {__mode = "v"})

-- The term works through its process, so the process needs to stay around for
-- as long as the term does.
refs.proc = assert(core.spawn("cat"))
refs.term = assert(refs.proc:term())
procs[1] = refs.proc

refs.proc = nil
collectgarbage()

assert(procs[1], "process was collected while its term was still around")
assert(refs.term:fetch("lflag"))

-- The process shouldn't keep pointing to a term that's been collected, either;
-- it should be able to hand out a new one.
refs.proc = procs[1]
refs.term = nil
collectgarbage()

refs.term = assert(refs.proc:term(),
    "process still refers to its collected term")

-- Nothing refers back to the term, so once both are dropped, neither should be
-- keeping the other alive.
refs.proc = nil
refs.term = nil
collectgarbage()

assert(not procs[1], "process outlived its term")
