--!strict
local TestKit = require("./TestKit")

type LuneFs = { readDir: (string) -> { string }, isDir: (string) -> boolean }
type LuneProcess = { exit: (number) -> () }

local untypedRequire = require :: any
local fs: LuneFs = untypedRequire("@lune/fs")
local process: LuneProcess = untypedRequire("@lune/process")

local SPEC_SUFFIX = ".spec.luau"

local function collectSpecPaths(directory: string, found: { string })
    for _, entry in fs.readDir(directory) do
        local path = directory .. "/" .. entry
        if fs.isDir(path) then
            collectSpecPaths(path, found)
        elseif string.sub(entry, -#SPEC_SUFFIX) == SPEC_SUFFIX then
            table.insert(found, path)
        end
    end
end

local specPaths: { string } = {}
collectSpecPaths("tests", specPaths)
table.sort(specPaths)

for _, path in specPaths do
    untypedRequire("./" .. string.sub(path, #"tests/" + 1, -#".luau" - 1))
end

local passed, failed = TestKit.summary()
print(string.format("%d passed, %d failed", passed, failed))
process.exit(if failed > 0 then 1 else 0)
