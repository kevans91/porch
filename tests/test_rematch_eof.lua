--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')
local ok, err

ok, err = porch.run_script("test_rematch_eof.script")
assert(ok == nil, "rematch() at EOF should have failed")
assert(err:match("rematch%(%) may not be used at EOF"),
    "rematch() at EOF did not return a proper error: " .. tostring(err))

ok, err = porch.run_script("test_rematch_eof_spawn.script")
assert(ok == true, "rematch() after spawning a new process failed: " ..
    tostring(err))
