-- Check a list of relative ASCII file paths; never touch the listed files.
local function check(lines)
    local issues, files, dirs = {}, {}, {}
    local function add(i, reason)
        issues[i] = issues[i] or {}
        table.insert(issues[i], reason)
    end
    local function lower(s)
        return (s:gsub('[A-Z]', function(c) return string.char(c:byte()+32) end))
    end
    local function compare(i, j, reason)
        add(i, reason .. ' (line ' .. j .. ')')
        add(j, reason .. ' (line ' .. i .. ')')
    end
    for i, path in ipairs(lines) do
        local parts, usable = {}, true
        for part in (path .. '/'):gmatch('(.-)/') do
            if part == '' or part == '.' or part == '..' then
                add(i, 'Empty, dot or parent component; expected a relative file path')
                usable = false
            else
                local nonascii, forbidden = false, false
                for p = 1, #part do
                    local b = part:byte(p)
                    if b > 127 then nonascii = true end
                    if b < 32 or ('<>:"\\|?*'):find(part:sub(p,p), 1, true) then
                        forbidden = true
                    end
                end
                if nonascii then add(i, 'Non-ASCII component (outside supported scope): ' .. part); usable = false end
                if forbidden then add(i, 'Forbidden Windows character in: ' .. part) end
                if part:match('[. ]$') then add(i, 'Trailing dot or space in: ' .. part) end
                local stem = lower((part:match('^[^.]*'):gsub(' +$', '')))
                if stem == 'con' or stem == 'prn' or stem == 'aux' or stem == 'nul'
                    or stem == 'conin$' or stem == 'conout$'
                    or stem:match('^com[1-9]$') or stem:match('^lpt[1-9]$') then
                    add(i, 'Reserved Windows device name: ' .. part)
                end
                parts[#parts+1] = lower(part)
            end
        end
        if usable then
            local key = table.concat(parts, '/')
            for _, j in ipairs(files[key] or {}) do compare(i,j,'Case-insensitive file path collision') end
            for _, j in ipairs(dirs[key] or {}) do compare(i,j,'File/directory conflict') end
            files[key] = files[key] or {}; table.insert(files[key], i)
            for n = 1, #parts-1 do
                local prefix = table.concat(parts, '/', 1, n)
                for _, j in ipairs(files[prefix] or {}) do compare(i,j,'File/directory conflict') end
                dirs[prefix] = dirs[prefix] or {}; table.insert(dirs[prefix], i)
            end
        end
    end
    return issues
end

local function read_lines(path)
    local f = assert(io.open(path, 'rb'))
    local lines = {}
    for line in f:lines() do
        lines[#lines+1] = line:gsub('\r$', '')
    end
    assert(f:close())
    return lines
end

local function report(lines, issues)
    local out, bad = {'Windows portability report'}, 0
    for i, path in ipairs(lines) do
        if issues[i] then
            bad = bad + 1
            for _, reason in ipairs(issues[i]) do
                out[#out+1] = string.format('Line %d [%q]: %s', i, path, reason)
            end
        end
    end
    out[#out+1] = string.format('Total paths: %d; paths with issues: %d', #lines, bad)
    return table.concat(out, '\n') .. '\n'
end

local function tests()
    local good = read_lines('tests/valid.txt')
    assert(next(check(good)) == nil)
    local bad = read_lines('tests/invalid.txt')
    local issues = check(bad)
    local expected = {'Forbidden','Reserved','Reserved','Trailing','Trailing','collision','collision','conflict','conflict','conflict','conflict','relative','Non-ASCII'}
    assert(#bad == #expected)
    for i, reason in ipairs(expected) do
        assert(issues[i] and table.concat(issues[i],' '):find(reason,1,true), 'line '..i)
    end
    assert(check({'same','SAME'})[1])
    assert(check({'a//b'})[1])
    assert(check({'a/./b'})[1])
    for _, name in ipairs({'<','>',':','\"','\\','|','?','*',string.char(1)}) do
        assert(check({'file' .. name .. '.txt'})[1])
    end
    for _, name in ipairs({'CON','PRN.txt','NUL','lpt9.log','COM9','CONIN$','CONOUT$'}) do
        assert(check({name})[1])
    end
    assert(report(bad, issues):find('Line 13',1,true))
    assert(next(check({'COM0.txt','LPT10.txt','a/b.txt','a/c.txt'})) == nil)
    print('All Lua tests passed')
end

local function main()
    if arg[1] == '--test' then tests(); return end
    assert(#arg == 0, 'Usage: lua src/main.lua [--test]')
    io.write('Input list: '); io.flush(); local input = assert(io.read('*l'))
    io.write('Report file: '); io.flush(); local output = assert(io.read('*l'))
    assert(input ~= '' and output ~= '', 'Empty file name')
    local lines = read_lines(input)
    -- Refuse existing readable files, including aliases to the input list.
    local existing = io.open(output, 'rb')
    if existing then existing:close(); error('Report file already exists; choose a new name') end
    local result = report(lines, check(lines))
    local f = assert(io.open(output, 'wb'))
    assert(f:write(result)); assert(f:close())
    io.write(result)
end
local ok, err = pcall(main)
if not ok then io.stderr:write('Error: ', tostring(err), '\n'); os.exit(1) end
