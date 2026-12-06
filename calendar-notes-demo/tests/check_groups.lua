local scene=require 'memo_scene'

local function expect(event,now,want)
    local groups=scene.groups({event},now)
    for i,group in ipairs(groups) do
        assert(#group==(i==want and 1 or 0),now..': expected group '..want)
    end
    assert(groups[want][1]==event)
end

local no_end={at='22:00'}
expect(no_end,'21:59',2)
expect(no_end,'22:00',1)
expect(no_end,'22:04',1)
expect(no_end,'22:05',3)
assert(no_end.end_at==nil)

local short={at='22:00',end_at='22:02'}
expect(short,'22:01',1)
expect(short,'22:02',3)
local long={at='22:00',end_at='22:30'}
expect(long,'22:05',1)
expect(long,'22:30',3)

expect({at='00:00'},'00:00',1)
expect({at='23:55'},'23:59',1)
expect({at='23:58'},'23:59',1)
expect(no_end,'--:--',2)
expect({},'22:00',2)

return true
