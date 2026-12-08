--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local core = require('porch.core')

-- A pattern that fails to compile leaves nothing behind to free once it's
-- collected.
assert(not core.regcomp("("), "Bad pattern should not have compiled")
collectgarbage()
collectgarbage()

local regex = assert(core.regcomp("a+"))
local mt = getmetatable(regex)

assert(regex:find("baa") == 2, "Unexpected match")

-- A closed regex can't be used anymore, and closing it again, e.g., from __gc,
-- should be harmless.
mt.__close(regex)

local ok, err = pcall(regex.find, regex, "baa")
assert(not ok and err:match("regex is closed"),
    "find() on a closed regex should have failed: " .. tostring(err))

mt.__gc(regex)
