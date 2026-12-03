PROJECT='living_room_memo'
VERSION='2.1.0'
local sys=require 'sys'
local scene=require 'memo_scene'
local ui=require 'memo_ui'
-- Empty URL keeps the public demo entirely fictional; configure only a private copy.
local URL=''
local KEY=''
local TAG='home_calendar_v2'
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
    local y,m=scene.now()
    local page,modal_page,guide,modal=1,1,false,nil
    local cache,paint={},nil
    local shown_day,shown_clock
    local function view(a,b,c)
        if URL=='' then return scene.demo(a,b,c,zh) end
        local data=cache[scene.key(a,b)]
        return data and data.days[scene.key(a,b,c)] or {}
    end
    local function render()
        local ay,am,ad,clock=scene.now()
        local today=scene.key(ay,am,ad)
        if today~=shown_day then page=1 end
        shown_day,shown_clock=today,clock
        local grid=scene.grid(y,m)
        for _,cell in ipairs(grid) do cell.rows=view(cell.y,cell.m,cell.d) end
        local rows=view(ay,am,ad)
        local pages=math.max(1,math.ceil(#rows/4))
        page=math.min(page,pages)
        local panel
        if modal then
            local entries=view(modal.y,modal.m,modal.d)
            local maxpage=math.max(1,math.ceil(#entries/4))
            modal_page=math.min(modal_page,maxpage)
            panel={day=modal.key,week=scene.weekname(modal.y,modal.m,modal.d,zh),
                entries=entries,page=modal_page,pages=maxpage}
        end
        paint{y=y,m=m,clock=clock,grid=grid,agenda=rows,pages=pages,page=page,guide=guide,
            today=today,today_week=scene.weekname(ay,am,ad,zh),modal=panel}
    end
    local function refresh() render(); sys.publish('CALENDAR_MONTH') end
    local actions={}
    function actions.month(delta)
        local a,b=scene.month(y,m,delta)
        if a<2000 or a>2099 then return end
        y,m,modal=a,b,nil; refresh()
        log.info(TAG,'month',scene.key(y,m),'today',shown_day)
    end
    function actions.day(o)
        if o.y<2000 or o.y>2099 then return end
        modal,modal_page=o,1; refresh()
        log.info(TAG,'popup',o.key,#view(o.y,o.m,o.d),'today',shown_day)
    end
    function actions.close() modal=nil; render(); log.info(TAG,'closed',scene.key(y,m)) end
    function actions.today()
        y,m=scene.now(); modal=nil; refresh()
        log.info(TAG,'month',scene.key(y,m),'today',shown_day)
    end
    function actions.guide() guide=not guide; render(); log.info(TAG,'guide',guide) end
    function actions.page(delta) page=math.max(1,page+delta); render() end
    function actions.modal_page(delta) modal_page=math.max(1,modal_page+delta); render() end
    log.info(TAG,'first frame build')
    paint=ui.build(actions,zh)
    render(); need('first frame refresh',airui.full_refresh())
    log.info(TAG,'READY home_calendar 1024 600',shown_day)
    sys.timerLoopStart(function()
        local a,b,c,clock=scene.now()
        if clock~=shown_clock or scene.key(a,b,c)~=shown_day then render() end
    end,1000)
    if URL=='' or not http or not json then return end
    local function fetch(a,b)
        if a<2000 or a>2099 then return end
        local key=scene.key(a,b)
        local headers=KEY~='' and {Authorization='Bearer '..KEY} or nil
        local code,_,body=http.request('GET',URL..'?month='..key,headers,nil,{timeout=1200}).wait()
        if code==200 and type(body)=='string' and #body<=1000000 then
            local data=json.decode(body)
            if scene.valid(data,key,scene.days(a,b)) then
                if not cache[key] then log.info(TAG,'synced',key) end
                cache[key]=data
            end
        end
    end
    while true do
        local a,b=y,m
        local active=modal
        local ay,am=scene.now()
        local keep={}
        local function ensure(yy,mm,update)
            local key=scene.key(yy,mm)
            if not keep[key] and (update or not cache[key]) then pcall(fetch,yy,mm) end
            keep[key]=true
        end
        ensure(ay,am,true)
        ensure(a,b,true)
        if active then ensure(active.y,active.m,true) end
        for _,delta in ipairs({-1,1}) do
            local py,pm=scene.month(a,b,delta)
            if a==y and b==m then ensure(py,pm,false) end
        end
        if a==y and b==m and active==modal then
            for k in pairs(cache) do if not keep[k] then cache[k]=nil end end
        end
        render()
        if a==y and b==m and active==modal then sys.waitUntil('CALENDAR_MONTH',3000) end
    end
end)
sys.run()
