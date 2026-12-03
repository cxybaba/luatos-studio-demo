PROJECT = 'living_room_memo'
VERSION = '1.0.0'
local sys=require 'sys'
local scene=require 'memo_scene'
local ui=require 'memo_ui'
-- Same-computer simulator default. For a physical screen use a private LAN IP and a local read key.
local URL='http://127.0.0.1:8765/v1/screen'
local KEY=''
local START_LIVE=false
local TAG='home_memo_v1'

local function need(stage,result)
    if not result then log.error(TAG,stage); error(TAG..' '..stage,0) end
    return result
end

sys.taskInit(function()
    need('airui missing',airui)
    local fmt=need('RGB565 missing',airui.COLOR_FORMAT_RGB565)
    need('airui.init',airui.init(1024,600,fmt))
    local zh=false
    if type(airui.font_load)=='function' then
        local ok,font=pcall(airui.font_load,{type='hzfont',size=21,cache_size=1024,antialias=1})
        zh=ok and not not font
    end
    if not zh then log.warn(TAG,'English labels: Chinese font unavailable') end
    local live, status, data, guide, page = START_LIVE, 'connecting', nil, false, 1
    local minute, arrived, epoch = 477, nil, 0
    local paint
    local function render()
        local current=live and data or nil
        if not live then current=scene.sample(minute,arrived,zh) end
        local pages=math.max(1,math.ceil((current and #current.items or 0)/3))
        page=math.min(page,pages)
        paint(current,live,status,guide,page)
    end
    local function sync() sys.publish('MEMO_REFRESH') end
    local actions={}
    function actions.guide() guide=not guide; render() end
    function actions.mode()
        live=not live; epoch=epoch+1; data=nil; status='connecting'; guide=false; page=1
        render(); sync()
    end
    function actions.jump()
        if live then sync(); return end
        minute=math.max(minute,480); guide=false; page=1; render()
        log.info(TAG,'sample scheduled',#scene.sample(minute,arrived,zh).items)
    end
    function actions.arrive()
        if live then guide=true; render(); return end
        minute=18*60+25; arrived=minute; guide=false; page=1; render()
        log.info(TAG,'sample arrival',#scene.sample(minute,arrived,zh).items)
    end
    function actions.next()
        local current=live and data or nil
        if not live then current=scene.sample(minute,arrived,zh) end
        local pages=math.max(1,math.ceil((current and #current.items or 0)/3))
        if not live and pages==1 then minute=477; arrived=nil; guide=false; page=1
        else page=page%pages+1 end
        render()
    end
    log.info(TAG,'first frame: build')
    paint=ui.build(actions,zh)
    render()
    need('first frame: refresh',airui.full_refresh())
    log.info(TAG,'READY home_memo 1024 600')

    local function request()
        if not http or not json then return nil end
        local headers=KEY~='' and {Authorization='Bearer '..KEY} or nil
        local code,_,body=http.request('GET',URL,headers,nil,{timeout=1500}).wait()
        if code==200 and type(body)=='string' and #body<=16384 then return json.decode(body) end
    end
    local last=''
    while true do
        if live then
            local current=epoch
            local ok,response=pcall(request)
            if live and epoch==current then
                if ok and scene.valid(response) then data=response; status='online'
                else status=data and 'offline' or 'failed' end
                local key=status..':'..(data and (#data.items..'/'..data.pending_time..'/'..data.pending_arrival) or '-')
                render()
                if key~=last then log.info(TAG,'feed',key); last=key end
            end
        end
        sys.waitUntil('MEMO_REFRESH',2000)
    end
end)
sys.run()
