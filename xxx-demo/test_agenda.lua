local scene=require 'memo_scene'
local rows={{at='09:00',end_at='09:30'},{at='09:15'},{at='10:00',end_at='10:30'},{at=''}}
local function check(clock,counts,defaults)
    local groups=scene.groups(rows,clock)
    local open=scene.expanded(groups,{})
    for i=1,3 do
        assert(#groups[i]==counts[i],clock..': wrong count in group '..i)
        assert(open[i]==defaults[i],clock..': wrong default in group '..i)
    end
end
check('08:59',{0,4,0},{false,true,false})
check('09:00',{1,3,0},{true,false,false})
check('09:15',{1,2,1},{true,false,false})
check('09:30',{0,2,2},{false,true,false})
check('10:00',{1,1,2},{true,false,false})
check('10:30',{0,1,3},{false,true,false})
check('--:--',{0,4,0},{false,true,false})
local manual={false,true,true}
local active=scene.expanded(scene.groups(rows,'09:15'),manual)
assert(not active[1] and active[2] and active[3])
local empty=scene.expanded(scene.groups({},'09:15'),manual)
assert(not empty[1] and not empty[2] and not empty[3] and next(manual)==nil)
print('PASS: start/end boundaries, point events, unscheduled arrivals, and all expansion states')
