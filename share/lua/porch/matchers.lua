--
-- Copyright (c) 2024 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

local core = require('porch.core')
local matchers = {}

-- The result of a successful match.  Captures are stored in the sequence part
-- of the table, in order.  The matched text and the text that preceded it are
-- extracted up front, so that a match object that's kept around doesn't keep
-- the whole buffer it was matched against alive.
local Match = {}
function Match:new(buffer, first, last, pattern, captures)
	local obj = setmetatable({}, self)
	self.__index = self

	obj.text = buffer:sub(first, last)
	obj.before = buffer:sub(1, first - 1)
	obj.pattern = pattern

	for i, capture in ipairs(captures or {}) do
		obj[i] = capture
	end

	return obj
end
function Match:captures()
	return table.unpack(self, 1, #self)
end
function Match:__tostring()
	return self.text
end

local PatternMatcher = {}
function PatternMatcher:new()
	local obj = setmetatable({}, self)
	self.__index = self
	return obj
end
function PatternMatcher.match()
	-- All matchers should return start, last of match, and optionally a
	-- table of captures as a sequence.
	return false
end

-- Collects the captures from string.find(), if there were any.  Position
-- captures are rebased to be relative to the match itself, since the start of
-- the buffer depends on what we've consumed so far.
local function lua_captures(first, last, ...)
	if not first or select("#", ...) == 0 then
		return first, last
	end

	local captures = { ... }
	for i, capture in ipairs(captures) do
		if type(capture) == "number" then
			captures[i] = capture - first + 1
		end
	end

	return first, last, captures
end

local LuaMatcher = PatternMatcher:new()
function LuaMatcher.match(pattern, buffer)
	return lua_captures(buffer:find(pattern))
end

local PlainMatcher = PatternMatcher:new()
function PlainMatcher.match(pattern, buffer)
	return buffer:find(pattern, nil, true)
end

local PosixMatcher = PatternMatcher:new()
function PosixMatcher.compile(pattern)
	return assert(core.regcomp(pattern))
end
function PosixMatcher.match(pattern, buffer)
	return pattern:find(buffer)
end

-- Exported: the base for making new matchers, the result of a match, as well
-- as a table of available matchers.
matchers.Match = Match
matchers.PatternMatcher = PatternMatcher

-- default will be configurable via `matcher()`
matchers.available = {
	default = LuaMatcher,
	lua = LuaMatcher,
	plain = PlainMatcher,
	posix = PosixMatcher,
}

return matchers
