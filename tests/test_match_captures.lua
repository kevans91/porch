--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')

local cat = assert(porch.spawn("cat"))
cat.timeout = 3

assert(cat:write("count: 15 files\r"))

local m = cat:match("(%d+) (%a+)")
assert(m, "Match should have succeeded")
assert(m.text == "15 files", "Unexpected text: " .. tostring(m.text))
assert(m.before == "count: ", "Unexpected before: " .. tostring(m.before))
assert(m[1] == "15" and m[2] == "files", "Unexpected captures")
assert(getmetatable(m) == porch.matchers.Match, "Not a Match object")
assert(tostring(m) == "15 files", "Unexpected tostring: " .. tostring(m))

local count, what = m:captures()
assert(count == "15" and what == "files", "Unexpected captures()")

-- Scripts may hang on to match objects, so they shouldn't keep anything else
-- alive, e.g., the buffer that they were matched against.
for k in pairs(m) do
	assert(k == "text" or k == "before" or k == "pattern" or
	    math.type(k) == "integer", "Unexpected field: " .. tostring(k))
end

-- With a table of patterns, both the return value and the callback should
-- reflect the pattern that won.
assert(cat:write("PANIC: oops\r"))
assert(cat:write("login: \r"))

local cbm
m = cat:match({
	["login:"] = {
		callback = function(arg)
			cbm = arg
		end,
	},
	-- As in a script, a pattern may map to just its callback.
	["PANIC: (%a+)"] = function(arg)
		cbm = arg
	end,
})

assert(m and m == cbm, "Callback should get the returned match object")
assert(m.pattern == "PANIC: (%a+)", "Unexpected pattern: " .. m.pattern)
assert(m[1] == "oops", "Unexpected capture: " .. tostring(m[1]))

-- Patterns may only have the properties that they would in a script.
local ok, err = pcall(cat.match, cat, { ["login:"] = { timeout = 1 } })
assert(not ok and err:match("not a valid pattern cfg field"),
    "Bad pattern property should have been rejected: " .. tostring(err))
ok, err = pcall(cat.match, cat, { ["login:"] = true })
assert(not ok and err:match("must map to a callback or a table"),
    "Bad pattern value should have been rejected: " .. tostring(err))

m = cat:match("login:( [a-z]+)?", porch.matchers.available.posix)
assert(m, "Match should have succeeded")
assert(m.text == "login:", "Unexpected text: " .. tostring(m.text))
assert(m[1] == false, "Non-participating capture should be false")

-- Pattern tables belong to the caller, so they shouldn't be modified, and they
-- may be used again.
local patterns = { ["[0-9]+"] = {} }
for _ = 1, 2 do
	assert(cat:write("42\r"))
	m = cat:match(patterns, porch.matchers.available.posix)
	assert(m and m.text == "42", "Pattern table should match again")
end
assert(next(patterns["[0-9]+"]) == nil, "Pattern table was modified")

-- If more than one pattern results in the same match, the one that wins should
-- not depend on the order that we happen to walk the table in, nor on the order
-- that the patterns are written in.
assert(cat:write("Hello\r"))
m = cat:match({
	["Hello"] = {},
	["H.llo"] = {},
	["He.lo"] = {},
	["Hel.o"] = {},
	-- This one sorts first, so it should win.
	["%u%l+"] = {},
	["Hell."] = {},
	["Hel+o"] = {},
	["H%a+o"] = {},
})
assert(m and m.text == "Hello", "Match should have succeeded")
assert(m.pattern == "%u%l+", "Unexpected pattern: " .. m.pattern)

assert(cat:close())
