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

local function check_week(y,m,d,offset,first,last)
    local week=scene.week(y,m,d,offset)
    assert(#week==7 and week[1].key==first and week[7].key==last)
    for i,day in ipairs(week) do
        assert(scene.weekday(day.y,day.m,day.d)==i)
        assert(day.d>=1 and day.d<=scene.days(day.y,day.m))
        if i>1 then assert(week[i-1].key<day.key) end
    end
    return week
end
check_week(2026,12,4,0,'2026-11-30','2026-12-06')
check_week(2026,12,4,-1,'2026-11-23','2026-11-29')
local year=check_week(2026,12,31,0,'2026-12-28','2027-01-03')
assert(scene.week_text(year,true)=='2026 年 12 月 28 日  –  2027 年 1 月 3 日')
check_week(2027,1,3,1,'2027-01-04','2027-01-10')
local leap=check_week(2028,3,1,0,'2028-02-28','2028-03-05')
assert(leap[2].key=='2028-02-29')
local lower=check_week(2000,1,1,0,'1999-12-27','2000-01-02')
assert(not lower[5].supported and lower[6].supported)
local upper=check_week(2099,12,31,0,'2099-12-28','2100-01-03')
assert(upper[4].supported and not upper[5].supported)
print('PASS: seven days, previous/next week, calendar boundaries, and leap day')
