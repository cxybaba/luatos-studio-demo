PROJECT='living_room_memo'
VERSION='3.0.0'
local sys=require 'sys'
local scene=require 'memo_scene'
local ui=require 'memo_ui'
local feed=require 'memo_feed'
local REFRESH='AGENDA_REFRESH'
local POLL_MS=15000
local TAG='home_calendar_demo'
local function need(stage,value)
    if not value then log.error(TAG,stage); error(TAG..' '..stage,0) end
    return value
end
sys.taskInit(function()
    need('missing airui',airui)
    local fmt=need('missing RGB565',airui.COLOR_FORMAT_RGB565)
    need('airui.init',airui.init(1024,600,fmt))
    local zh=false
    if type(airui.font_load)=='function' then
        local ok,font=pcall(airui.font_load,{type='hzfont',size=20,cache_size=1024,antialias=1})
        zh=ok and not not font
    end
    if not zh then log.warn(TAG,'Chinese font unavailable') end
    local y,m,d=scene.now()
    local week=scene.week(y,m,d)
    local follow=true
    local guide,modal=false,nil
    local groups,open,manual={},{},{}
    local paint
    local shown_day,shown_clock
    local cache,order={},{}
    local offline=false
    local function key_now()
        local y,m,d=scene.now()
        return scene.key(y,m,d)
    end
    local function remember(result)
        for day,rows in pairs(result) do
            for i,key in ipairs(order) do
                if day==key then table.remove(order,i); break end
            end
            cache[day]=rows
            order[#order+1]=day
        end
        while #order>56 do cache[table.remove(order,1)]=nil end
    end
    local function render()
        local ay,am,ad,clock=scene.now()
        local today=scene.key(ay,am,ad)
        if today~=shown_day then
            manual={}
            if follow then
                local current=scene.week(ay,am,ad)
                if current[1].key~=week[1].key then week=current end
            end
        end
        shown_day,shown_clock=today,clock
        for _,day in ipairs(week) do
            day.loaded=cache[day.key]~=nil
            day.rows=cache[day.key] or {}
        end
        local rows=cache[today] or {}
        groups=scene.groups(rows,clock)
        open=scene.expanded(groups,manual)
        local panel
        if modal then
            panel={day=modal.key,week=scene.weekname(modal.y,modal.m,modal.d,zh),
                entries=cache[modal.key] or {},loaded=cache[modal.key]~=nil,offline=offline}
        end
        paint{range=scene.week_text(week,zh),clock=clock,week=week,groups=groups,open=open,count=#rows,guide=guide,
            today=today,today_loaded=cache[today]~=nil,offline=offline,today_week=scene.weekname(ay,am,ad,zh),modal=panel}
    end
    local actions={}
    local function log_week()
        log.info(TAG,'week',week[1].key,week[7].key,'today',shown_day)
    end
    function actions.week(delta)
        local start=week[1]
        local next_week=scene.week(start.y,start.m,start.d,delta)
        if not (next_week[1].supported or next_week[7].supported) then return end
        week,follow,modal=next_week,false,nil
        render(); log_week(); sys.publish(REFRESH)
    end
    function actions.day(o)
        if not o.supported then return end
        modal=o; render()
        log.info(TAG,'popup',o.key,#o.rows,'today',shown_day)
    end
    function actions.close() modal=nil; render(); log.info(TAG,'closed',week[1].key) end
    function actions.today()
        local ay,am,ad=scene.now()
        week,follow,modal=scene.week(ay,am,ad),true,nil
        render(); log_week(); sys.publish(REFRESH)
    end
    function actions.guide() guide=not guide; render(); log.info(TAG,'guide',guide) end
    function actions.toggle(i)
        if #groups[i]==0 then return end
        manual[i]=not open[i]; render()
        log.info(TAG,'group',i,open[i])
    end
    log.info(TAG,'first frame build')
    paint=ui.build(actions,zh)
    render(); need('first frame refresh',airui.full_refresh())
    log.info(TAG,'READY home_calendar 1024 600',shown_day); log_week()
    sys.timerLoopStart(function()
        local a,b,c,clock=scene.now()
        if scene.key(a,b,c)~=shown_day or clock~=shown_clock then
            local old_day=shown_day
            render()
            if old_day~=shown_day then sys.publish(REFRESH) end
        end
    end,1000)
    local function fetch(days)
        local first,last=days[1],days[#days]
        local ok,result,err=pcall(feed.fetch,first,last,days,zh)
        if not ok or not result then return false,ok and err or 'request failed' end
        remember(result)
        log.info(TAG,'synced',first,last,#result[first],#result[last])
        return true
    end
    while true do
        local target=week[1].key
        local today=key_now()
        local days={}
        for _,day in ipairs(week) do if day.supported then days[#days+1]=day.key end end
        -- Pin today's data by refreshing it separately when browsing another week.
        local ok,err=true,nil
        if today<days[1] or today>days[#days] then ok,err=fetch({today}) end
        if target==week[1].key then
            local week_ok,week_err=fetch(days)
            ok,err=ok and week_ok,err or week_err
        end
        if not ok and not offline then log.warn(TAG,'feed unavailable',err) end
        if ok and offline then log.info(TAG,'feed recovered') end
        offline=not ok
        render()
        if target==week[1].key and today==key_now() then
            sys.waitUntil(REFRESH,ok and POLL_MS or 3000)
        end
    end
end)
sys.run()
