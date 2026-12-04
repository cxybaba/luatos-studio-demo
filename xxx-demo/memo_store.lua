-- Local SQLite repository. The screen calls list(), not the write methods.
local scene=require 'memo_scene'
local M={}
local Store={}
Store.__index=Store
local categories={home=true,learn=true,life=true}
local schema=[[
CREATE TABLE agenda_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  day TEXT NOT NULL CHECK(day GLOB '20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(day,'+0 days') IS day),
  start_at TEXT NOT NULL CHECK(start_at GLOB '[0-2][0-9]:[0-5][0-9]' AND start_at<'24:00'),
  end_at TEXT CHECK(end_at IS NULL OR (end_at GLOB '[0-2][0-9]:[0-5][0-9]' AND end_at<'24:00' AND end_at>start_at)),
  title TEXT NOT NULL CHECK(length(trim(title)) BETWEEN 1 AND 40),
  category TEXT NOT NULL CHECK(category IN ('home','learn','life')),
  repeat_label TEXT NOT NULL DEFAULT '' CHECK(length(repeat_label)<=40),
  title_en TEXT,
  repeat_en TEXT
);
CREATE INDEX agenda_by_day_time ON agenda_events(day,start_at,id);
]]
local function date_key(value)
    if type(value)~='string' then return false end
    local y,m,d=value:match('^(20%d%d)%-(%d%d)%-(%d%d)$')
    y,m,d=tonumber(y),tonumber(m),tonumber(d)
    return y and m>=1 and m<=12 and d>=1 and d<=scene.days(y,m)
end
local function time_key(value)
    if type(value)~='string' then return false end
    local h,m=value:match('^(%d%d):(%d%d)$')
    return h and tonumber(h)<24 and tonumber(m)<60
end
local function id_key(id) return type(id)=='number' and math.type(id)=='integer' and id>0 end
local function text_key(s,min)
    if type(s)~='string' or #s>160 or s:find('[%z\1-\31\127]') then return false end
    local n=utf8.len(s)
    return n and n<=40 and #s:match('^%s*(.-)%s*$')>=min
end
-- LuatOS sqlite3.exec has no bind API. Quote text as SQL literals after validation.
local function quote(s) if s==nil then return 'NULL' end; return "'"..s:gsub("'","''").."'" end
local function sample_day(y,m,d)
    local w=scene.weekday(y,m,d)
    local rows={}
    local function add(at,cn,en,category,rule,eng,finish)
        rows[#rows+1]={quote(at),quote(finish),quote(cn),quote(category),quote(rule),quote(en),quote(eng)}
    end
    if w<=5 then add('07:35','检查书袋和餐盒','Check school bag','home','工作日','Weekdays') end
    if w==2 or w==4 then add('18:40','游泳练习','Swim practice','learn','每周 二、四','Tue / Thu','19:30') end
    if w==5 then add('19:30','桌游时间','Board game night','home','每周 五','Every Fri','20:30') end
    if w==6 then add('09:30','图书馆还书','Return books','learn','每周 六','Every Sat') end
    local a=y-1
    local ordinal=365*a+math.floor(a/4)-math.floor(a/100)+math.floor(a/400)+d
    for i=1,m-1 do ordinal=ordinal+scene.days(y,i) end
    if w==7 and math.floor((ordinal-1)/7)%2==0 then add('16:00','整理绿植','Tend to plants','life','每 2 周 日','Every other Sun') end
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
    return rows
end
local function step_day(y,m,d,offset)
    d=d+offset
    while d<1 do y,m=scene.month(y,m,-1); d=d+scene.days(y,m) end
    while d>scene.days(y,m) do d=d-scene.days(y,m); y,m=scene.month(y,m,1) end
    return y,m,d
end
-- Run only on an uninitialized database. The UI never calls the fixture builder.
local function seed_database(db,anchor)
    local y,m,d=anchor:match('^(%d+)%-(%d+)%-(%d+)$')
    y,m,d=step_day(tonumber(y),tonumber(m),tonumber(d),-35)
    local sql='INSERT INTO agenda_events(day,start_at,end_at,title,category,repeat_label,title_en,repeat_en) VALUES '
    for _=1,161 do
        if y>=2000 and y<=2099 then
            local rows=sample_day(y,m,d)
            local day=quote(scene.key(y,m,d))
            local values={}
            for i,r in ipairs(rows) do values[i]='('..day..','..table.concat(r,',')..')' end
            if #values>0 then
                local ok,err=sqlite3.exec(db,sql..table.concat(values,','))
                if not ok then return nil,err end
            end
        end
        y,m,d=step_day(y,m,d,1)
    end
    return true
end
local function event_values(e)
    if type(e)~='table' or not date_key(e.day) or not time_key(e.start_at) then return nil,'invalid date or start time' end
    if e.end_at~=nil and (not time_key(e.end_at) or e.end_at<=e.start_at) then return nil,'invalid end time' end
    if not text_key(e.title,1) or not categories[e.category] or not text_key(e.repeat_label or '',0) then
        return nil,'invalid title, category or repeat label'
    end
    return {quote(e.day),quote(e.start_at),quote(e.end_at),quote(e.title),quote(e.category),quote(e.repeat_label or '')}
end
local columns='day,start_at,end_at,title,category,repeat_label'

function M.open(path,anchor)
    if not sqlite3 or type(sqlite3.open)~='function' or type(sqlite3.exec)~='function' then
        return nil,'firmware does not expose sqlite3'
    end
    if not date_key(anchor) then return nil,'invalid seed date' end
    local db=sqlite3.open(path)
    if not db then return nil,'cannot open database' end
    local ok,rows=sqlite3.exec(db,"CREATE TABLE IF NOT EXISTS agenda_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);")
    if ok then ok,rows=sqlite3.exec(db,"SELECT value FROM agenda_meta WHERE key='schema_version';") end
    if not ok then sqlite3.close(db); return nil,rows end
    local version=rows[1] and tonumber(rows[1].value) or 0
    local seeded=false
    if version==0 then
        ok,rows=sqlite3.exec(db,'BEGIN IMMEDIATE;\n'..schema)
        if ok then ok,rows=seed_database(db,anchor) end
        if ok then ok,rows=sqlite3.exec(db,"INSERT INTO agenda_meta VALUES ('schema_version','1'); COMMIT;") end
        if not ok then
            sqlite3.exec(db,'ROLLBACK')
            sqlite3.close(db)
            return nil,rows
        end
        seeded=true
    elseif version~=1 then
        sqlite3.close(db)
        return nil,'unsupported SQLite schema version: '..tostring(version)
    end
    return setmetatable({db=db},Store),seeded
end
function Store:close()
    if self.db then sqlite3.close(self.db); self.db=nil end
end
function Store:list(first,last)
    if not date_key(first) or not date_key(last) or first>last then return nil,'invalid date range' end
    local ok,rows=sqlite3.exec(self.db,'SELECT id,'..columns..',title_en,repeat_en FROM agenda_events WHERE day BETWEEN '..
        quote(first)..' AND '..quote(last)..' ORDER BY day,start_at,id')
    if not ok then return nil,rows end
    for _,row in ipairs(rows) do row.id=tonumber(row.id) end
    return rows
end
function Store:create(event)
    local v,err=event_values(event)
    if not v then return nil,err end
    local ok,rows=sqlite3.exec(self.db,'INSERT INTO agenda_events('..columns..') VALUES ('..table.concat(v,',')..'); SELECT last_insert_rowid() AS id;')
    if not ok then return nil,rows end
    return tonumber(rows[1].id)
end
function Store:update(id,event)
    if not id_key(id) then return nil,'invalid id' end
    local v,err=event_values(event)
    if not v then return nil,err end
    local parts,j={},0
    for k in columns:gmatch('[^,]+') do j=j+1; parts[j]=k..'='..v[j] end
    local ok,rows=sqlite3.exec(self.db,'UPDATE agenda_events SET '..table.concat(parts,',')..
        ',title_en=NULL,repeat_en=NULL WHERE id='..id..'; SELECT changes() AS n;')
    if not ok then return nil,rows end
    return tonumber(rows[1].n)==1
end
function Store:delete(id)
    if not id_key(id) then return nil,'invalid id' end
    local ok,rows=sqlite3.exec(self.db,'DELETE FROM agenda_events WHERE id='..id..'; SELECT changes() AS n;')
    if not ok then return nil,rows end
    return tonumber(rows[1].n)==1
end
return M
