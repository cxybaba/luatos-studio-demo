local M={}
local floor=math.floor
local DEFAULT_DURATION_MIN=5
local weeks={'周一','周二','周三','周四','周五','周六','周日'}
local short={'Mon','Tue','Wed','Thu','Fri','Sat','Sun'}
local function leap(y) return y%4==0 and (y%100~=0 or y%400==0) end
function M.days(y,m) return ({31,leap(y) and 29 or 28,31,30,31,30,31,31,30,31,30,31})[m] end
function M.month(y,m,d)
    local n=y*12+m-1+d
    return floor(n/12),n%12+1
end
function M.key(y,m,d)
    if d then return string.format('%04d-%02d-%02d',y,m,d) end
    return string.format('%04d-%02d',y,m)
end
function M.weekday(y,m,d)
    local t={0,3,2,5,0,3,5,1,4,6,2,4}
    if m<3 then y=y-1 end
    return (y+floor(y/4)-floor(y/100)+floor(y/400)+t[m]+d+6)%7+1
end
function M.weekname(y,m,d,zh) return (zh and weeks or short)[M.weekday(y,m,d)] end
function M.now()
    local dt=os.date('!*t',os.time()+8*3600)
    if not dt or dt.year<2000 or dt.year>2099 then return 2026,12,4,'--:--','--' end
    return dt.year,dt.month,dt.day,string.format('%02d:%02d',dt.hour,dt.min),string.format('%02d',dt.sec)
end
local function shift(y,m,d,delta)
    d=d+delta
    while d<1 do y,m=M.month(y,m,-1); d=d+M.days(y,m) end
    while d>M.days(y,m) do d=d-M.days(y,m); y,m=M.month(y,m,1) end
    return y,m,d
end
function M.week(y,m,d,offset)
    y,m,d=shift(y,m,d,1-M.weekday(y,m,d)+7*(offset or 0))
    local days={}
    for i=1,7 do
        days[i]={y=y,m=m,d=d,key=M.key(y,m,d),supported=y>=2000 and y<=2099}
        y,m,d=shift(y,m,d,1)
    end
    return days
end
function M.week_text(days,zh)
    local a,b=days[1],days[7]
    if not zh then return a.key..' – '..b.key end
    local last=b.y==a.y and string.format('%d 月 %d 日',b.m,b.d)
        or string.format('%d 年 %d 月 %d 日',b.y,b.m,b.d)
    return string.format('%d 年 %d 月 %d 日  –  %s',a.y,a.m,a.d,last)
end
local function hm(v)
    if type(v)~='string' then return nil end
    local h,m=v:match('^(%d%d):(%d%d)$')
    h,m=tonumber(h),tonumber(m)
    if h and h<24 and m<60 then return h*60+m end
end
function M.groups(rows,clock)
    local groups={{},{},{}}
    local now=hm(clock)
    for _,e in ipairs(rows) do
        local start=hm(e.at)
        local k=2
        if now and start and now>=start then
            local finish=hm(e.end_at) or start+DEFAULT_DURATION_MIN
            k=now<finish and 1 or 3
        end
        groups[k][#groups[k]+1]=e
    end
    return groups
end
function M.expanded(groups,manual)
    local defaults={true,#groups[1]==0,false}
    local open={}
    for i=1,3 do
        if #groups[i]==0 then manual[i]=nil end
        local choice=manual[i]
        if choice==nil then choice=defaults[i] end
        open[i]=#groups[i]>0 and choice
    end
    return open
end
return M
