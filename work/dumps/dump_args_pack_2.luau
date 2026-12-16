-- arme varargs for chunk 2
local function rebuild(bytesPath, srcPath)
	local ok, fn
	if bytesPath then ok, fn = pcall(function() return loadstring(readfile(bytesPath)) end) if ok and type(fn) == "function" then return fn end end
	if srcPath then ok, fn = pcall(function() return loadstring(readfile(srcPath)) end) if ok and type(fn) == "function" then return fn end end
	return nil
end
local t = {}
t[0] = "3594944a5182082959220795dd9b3e8cf02822bcc86d37cc8d76fd3677f7d3be6ce307e35ac21e121edc2687a98b90130500c7e4725c567ee2347adae2b4b6a5a6182a74fd6508bdbab27a40e4d2bb9fa88b5b01db3b75bb9a3d5e8e22a52083b7076086e231098e76b27fa282097ed1769e5d9dd16edba16a70e67fbb162b423851aaf2be7813452e944f5814553bbc25b8409ef71195f0353714204c67f1fd35605d261ebbed6f59c1cc947142370237ac2a537268f3e2e9d27f6e42602597714e3a231d7be9df4e05c90e98a0049dbbd1bdbf8df1a13eef20b03ee61b5688b72e99c4410527c729fc3533cf0bf894d76c7f41dede357fb0c5da1714ab6f95b768efbc25b55bfa3d6ffc7adc79ad56edd60165a686780fa8134c948c645a6a76f80f6049c019bef3e2ca72986fdb15b724e1add2d2f0110e8e52471c"
t[1] = {["Mode"] = "fastload"}
t[2] = rebuild(nil, "dump_chunk2_arg2_fn.lua")
-- upvalues 2: 3480189649:nil function: 0xfd797761f8b718e6:nil 33:nil 2128:nil 222:nil function: 0x7756a0e3d31b4502:nil function: 0xe495f278c2e100ab:nil function: 0xa67cbe7158c1b93e:nil function: 0x7ee41e4f950d1d88:nil function: 0x89f1c038d83afae8:nil function: 0x891424ceed34bcf5:nil function: 0xf1af228a721d1be4:nil function: 0xe93c43d88e53a8ac:nil function: 0x43818e3236df3fec:nil function: 0x41553df97c52e3d2:nil function: 0xbeaacb9c175446e8:nil function: 0xe52a13faf5e14811:nil function: 0x044be59872185996:nil table: 0x61bd72d9f41fe92e:nil function: 0xa926a0059e4fc827:nil table: 0x5ce07efddbd2dc8d:nil table: 0xf838ecbcd3aaba49:nil table: 0x7f5ccf41905bb530:nil table: 0x119bde0f5dcb954f:nil table: 0x8d77fa03a879d4ce:nil table: 0x0d5f71cb4dfe810f:nil table: 0xbd06ef2e6f42fbe4:nil table: 0x15aca6478eb41a1a:nil table: 0xabf5aeb93876d376:nil table: 0x82545a2dcb4db6db:nil function: 0x2f5db1a5d5836ca0:nil table: 0x16cd2a820f2fddc2:nil
t[3] = {}
t[4] = {[1] = 1797400820, [2] = "3594944a5182082959220795dd9b3e8cf02822bcc86d37cc8d76fd3677f7d3be6ce307e35ac21e121edc2687a98b90130500c7e4725c567ee2347adae2b4b6a5a6182a74fd6508bdbab27a40e4d2bb9fa88b5b01db3b75bb9a3d5e8e22a52083b7076086e231098e76b27fa282097ed1769e5d9dd16edba16a70e67fbb162b423851aaf2be7813452e944f5814553bbc25b8409ef71195f0353714204c67f1fd35605d261ebbed6f59c1cc947142370237ac2a537268f3e2e9d27f6e42602597714e3a231d7be9df4e05c90e98a0049dbbd1bdbf8df1a13eef20b03ee61b5688b72e99c4410527c729fc3533cf0bf894d76c7f41dede357fb0c5da1714ab6f95b768efbc25b55bfa3d6ffc7adc79ad56edd60165a686780fa8134c948c645a6a76f80f6049c019bef3e2ca72986fdb15b724e1add2d2f0110e8e52471c"}
return t
