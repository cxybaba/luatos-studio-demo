local M={}
local floor=math.floor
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
    if not dt or dt.year<2000 or dt.year>2099 then return 2026,12,4,'--:--' end
    return dt.year,dt.month,dt.day,string.format('%02d:%02d',dt.hour,dt.min)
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
function M.demo(y,m,d,zh)
    local w=M.weekday(y,m,d)
    local rows={}
    local function add(at,cn,en,category,rule,eng,finish)
        rows[#rows+1]={at=at,end_at=finish,text=zh and cn or en,category=category,rule=zh and rule or (eng or '')}
    end
    if w<=5 then add('07:35','检查书袋和餐盒','Check school bag','home','工作日','Weekdays') end
    if w==2 or w==4 then add('18:40','游泳练习','Swim practice','learn','每周 二、四','Tue / Thu','19:30') end
    if w==5 then add('19:30','桌游时间','Board game night','home','每周 五','Every Fri','20:30') end
    if w==6 then add('09:30','图书馆还书','Return books','learn','每周 六','Every Sat') end
    local a=y-1
    local ordinal=365*a+floor(a/4)-floor(a/100)+floor(a/400)+d
    for i=1,m-1 do ordinal=ordinal+M.days(y,i) end
    if w==7 and floor((ordinal-1)/7)%2==0 then add('16:00','整理绿植','Tend to plants','life','每 2 周 日','Every other Sun') end
    if d==4 then add('12:20','午间散步','Lunch walk','life','','','12:50') end
    if d==9 then add('20:00','社区观星活动','Stargazing','life','','','21:15') end
    if d==13 then add('10:00','烘焙体验课','Baking workshop','learn','','') end
    if d==16 then add('19:00','家庭相册整理','Sort family albums','home','','') end
    if d==21 then add('17:45','补充厨房用品','Restock kitchen','home','每月 21 日','Monthly on 21') end
    if d==27 then add('15:00','公园骑行','Park cycling','life','','') end
    if d==4 or d==9 then
        add('11:45','取包裹','Pick up parcel','life','','')
        add('12:10','洗衣机清洗餐布','Wash kitchen cloths','home','','','12:45')
        add('11:00','听英语绘本','Listen to a story','learn','','','11:20')
        add('10:40','整理书桌','Tidy the desk','home','','','10:55')
        add('10:22','给绿植补水','Water the plants','life','','')
        add('19:00','记录阅读笔记','Write a reading note','learn','','','19:20')
        add('18:10','采购晚餐食材','Shop for dinner','home','','')
    end
    table.sort(rows,function(a,b) return a.at<b.at end)
    return rows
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
        local finish=hm(e.end_at)
        local k=not (now and start) and 2 or now<start and 2 or finish and now<finish and 1 or 3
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
function M.valid(data,month,maxdays)
    if type(data)~='table' or data.month~=month or type(data.days)~='table' then return false end
    local function txt(s,n) return type(s)=='string' and #s<=n and not s:find('[%z\1-\31\127]') end
    local count=0
    for key,rows in pairs(data.days) do
        count=count+1
        if count>maxdays or type(key)~='string' or key:sub(1,8)~=month..'-'
            or not key:sub(9):match('^%d%d$') or tonumber(key:sub(9))<1
            or tonumber(key:sub(9))>maxdays or type(rows)~='table' or #rows>144 then return false end
        for _,r in ipairs(rows) do
            if type(r)~='table' or not txt(r.text,160) or not txt(r.rule,128)
                or (r.at~='' and not hm(r.at))
                or (r.end_at~=nil and r.end_at~='' and (not hm(r.end_at) or not hm(r.at) or r.end_at<=r.at))
                or (r.category~='home' and r.category~='learn' and r.category~='life') then return false end
        end
    end
    return count==maxdays
end
return M
