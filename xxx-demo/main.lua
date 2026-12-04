PROJECT='living_room_memo'
VERSION='2.5.0'
local sys=require 'sys'
local scene=require 'memo_scene'
local ui=require 'memo_ui'
local store=require 'memo_store'
local DB_PATH='/calendar_demo.db'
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
    local repo,seeded=store.open(DB_PATH,scene.key(y,m,d))
    need('SQLite open/init: '..tostring(seeded),repo)
    log.info(TAG,'sqlite',DB_PATH,seeded and 'seeded' or 'existing')
    local week=scene.week(y,m,d)
    local follow=true
    local guide,modal=false,nil
    local groups,open,manual={},{},{}
    local paint
    local shown_day,shown_clock
    local function load(by_day,first,last)
        local rows,err=repo:list(first,last)
        need('SQLite list: '..tostring(err),rows)
        for _,e in ipairs(rows) do
            local items=by_day[e.day] or {}
            items[#items+1]={at=e.start_at,end_at=e.end_at,category=e.category,
                text=(not zh and e.title_en) or e.title,rule=(not zh and e.repeat_en) or e.repeat_label}
            by_day[e.day]=items
        end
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
        local by_day={}
        local first=week[1].supported and week[1].key or '2000-01-01'
        local last=week[7].supported and week[7].key or '2099-12-31'
        load(by_day,first,last)
        if today<first or today>last then load(by_day,today,today) end
        if modal and modal.key~=today and (modal.key<first or modal.key>last) then
            load(by_day,modal.key,modal.key)
        end
        for _,day in ipairs(week) do day.rows=by_day[day.key] or {} end
        local rows=by_day[today] or {}
        groups=scene.groups(rows,clock)
        open=scene.expanded(groups,manual)
        local panel
        if modal then
            panel={day=modal.key,week=scene.weekname(modal.y,modal.m,modal.d,zh),
                entries=by_day[modal.key] or {}}
        end
        paint{range=scene.week_text(week,zh),clock=clock,week=week,groups=groups,open=open,count=#rows,guide=guide,
            today=today,today_week=scene.weekname(ay,am,ad,zh),modal=panel}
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
        render(); log_week()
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
        render(); log_week()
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
        if scene.key(a,b,c)~=shown_day or clock~=shown_clock then render() end
    end,1000)
end)
sys.run()
