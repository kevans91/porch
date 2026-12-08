--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')

local cat = assert(porch.spawn("cat"))
cat.timeout = 1

assert(cat:write("Hello\r"))

local m, why = cat:match("Goodbye")
assert(not m, "Match should have failed")
assert(why == "timeout", "Unexpected reason: " .. tostring(why))

assert(cat:close())

local echo = assert(porch.spawn("echo", "Hello"))
echo.timeout = 3

-- The process' fail handler is given the reason as well.
local seen, handler_why
echo.ctx.fail_handler = function(contents, _, reason)
	seen, handler_why = contents, reason
end

m, why = echo:match("Goodbye")
assert(not m, "Match should have failed")
assert(why == "eof", "Unexpected reason: " .. tostring(why))
assert(handler_why == "eof" and seen:match("Hello"),
    "Unexpected fail handler reason: " .. tostring(handler_why))

assert(echo:close())
