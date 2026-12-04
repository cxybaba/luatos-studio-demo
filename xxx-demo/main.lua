PROJECT='living_room_memo'
VERSION='2.4.0'
local sys=require 'sys'
local scene=require 'memo_scene'
local ui=require 'memo_ui'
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
    local function view(a,b,c)
        return scene.demo(a,b,c,zh)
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
        for _,day in ipairs(week) do day.rows=day.supported and view(day.y,day.m,day.d) or {} end
        local rows=view(ay,am,ad)
        groups=scene.groups(rows,clock)
        open=scene.expanded(groups,manual)
        local panel
        if modal then
            panel={day=modal.key,week=scene.weekname(modal.y,modal.m,modal.d,zh),
                entries=view(modal.y,modal.m,modal.d)}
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
        log.info(TAG,'popup',o.key,#view(o.y,o.m,o.d),'today',shown_day)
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
