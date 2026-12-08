--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')
local ok, err

-- stop() of a process that has already exited will reap it, and close() must
-- not go after its pid afterwards; it may belong to something else by now.
local proc = assert(porch.spawn("sh", "-c", "exit 0"))
proc.timeout = 3
assert(proc:release())
porch.sleep(1)

ok = pcall(proc.stop, proc)
assert(not ok, "stop() of an exited process should have failed")
assert(proc:close())

-- Likewise, once eof() has reaped it, there's nothing left to signal.
proc = assert(porch.spawn("sh", "-c", "exit 0"))
proc.timeout = 3
assert(proc:eof())

ok, err = pcall(proc.stop, proc)
assert(not ok, "stop() of a reaped process should have failed")
assert(tostring(err):match("already terminated"),
    "Unexpected error from stop(): " .. tostring(err))

ok, err = proc._process._process:signal(porch.signals.SIGINT)
assert(not ok, "signal() of a reaped process should have failed")
assert(tostring(err):match("already terminated"),
    "Unexpected error from signal(): " .. tostring(err))

assert(proc:close())
