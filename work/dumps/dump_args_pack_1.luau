-- arme varargs for chunk 1
local function rebuild(bytesPath, srcPath)
	local ok, fn
	if bytesPath then ok, fn = pcall(function() return loadstring(readfile(bytesPath)) end) if ok and type(fn) == "function" then return fn end end
	if srcPath then ok, fn = pcall(function() return loadstring(readfile(srcPath)) end) if ok and type(fn) == "function" then return fn end end
	return nil
end
local t = {}
t[1] = "81d0bef710f-novend"
return t
