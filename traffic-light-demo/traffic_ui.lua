local M={}
local model=require 'traffic_cycle'
local C={bg=0x0B1523,panel=0x152838,edge=0x29465B,ink=0xEEF7FF,dim=0xB0C6DB,
    yard=0x16383A,road=0x384756,lane=0x748994,blue=0x6ACBFF}
local lamp={red=0xFF7881,yellow=0xFFD16A,green=0x68F3AD}
local cars={0xBF9CFF,0x66C8FF,0xFFC27B} -- left, straight, right
local cx,cy,scale=289,235,0.74
local function px(x) return math.floor(cx+x*scale+0.5) end
local function py(y) return math.floor(cy+y*scale+0.5) end
local function line(a,x1,y1,x2,y2,c,w)
    a[#a+1]={type='line',x1=x1,y1=y1,x2=x2,y2=y2,color=c,width=w or 1,round_start=true,round_end=true}
end
local function rect(a,x,y,w,h,c,r)
    a[#a+1]={type='rect',x=x,y=y,w=w,h=h,color=c,fill=true,fill_color=c,radius=r or 0}
end
local function arrow(a,x,y,i,c)
    if i==2 then
        line(a,x,y+7,x,y-7,c,3); line(a,x-5,y-2,x,y-7,c,3); line(a,x+5,y-2,x,y-7,c,3)
    else
        local d=i==1 and -1 or 1
        line(a,x,y+7,x,y-3,c,3); line(a,x,y-3,x+8*d,y-3,c,3)
        line(a,x+4*d,y-7,x+8*d,y-3,c,3); line(a,x+4*d,y+1,x+8*d,y-3,c,3)
    end
end
local function road_art()
    local a={}
    rect(a,0,py(-78),578,py(78)-py(-78),C.road)
    rect(a,px(-78),0,px(78)-px(-78),470,C.road)
    for d=1,4 do
        local function world(x1,y1,x2,y2,c,w)
            for _=2,d do x1,y1,x2,y2=-y1,x1,-y2,x2 end
            line(a,px(x1),py(y1),px(x2),py(y2),c,w)
        end
        world(0,-310,0,-82,0xCDAC68,2)
        world(-78,-310,-78,-78,0x8DA1AD,2)
        world(78,-310,78,-78,0x8DA1AD,2)
        world(-77,-82,-2,-82,0xEBF5EE,3)
        for k=93,302,20 do
            for _,lat in ipairs({-51,-25,25,51}) do world(lat,-k,lat,-k-10,C.lane,1) end
        end
    end
    for _,x in ipairs({22,438}) do
        for _,y in ipairs({22,356}) do
            rect(a,x,y,117,92,0x1D4444,14)
            for k=0,3 do rect(a,x+10+k*26,y+66-k*4,14,13,0x347367,7) end
        end
    end
    return a
end

function M.build(actions,zh)
    local function t(cn,en) return zh and cn or en end
    local function box(p,x,y,w,h,c,r)
        return assert(airui.container({parent=p,x=x,y=y,w=w,h=h,color=c,radius=r or 0,
            border_width=0,scrollable=false}),'container creation failed')
    end
    local function label(p,x,y,w,h,size,txt,c,center)
        return assert(airui.label({parent=p,x=x,y=y,w=w,h=h,font_size=size,text=txt,color=c or C.ink,
            align=center and airui.TEXT_ALIGN_CENTER or airui.TEXT_ALIGN_LEFT}),'label creation failed')
    end
    local function shape(p,x,y,w,h,items)
        return assert(airui.shape({parent=p,x=x,y=y,w=w,h=h,items=items}),'shape creation failed')
    end
    local function button(p,x,y,w,txt,cb,primary)
        return assert(airui.button({parent=p,x=x,y=y,w=w,h=40,text=txt,font_size=17,on_click=cb,
            style={bg_color=primary and 0x22629F or 0x254459,pressed_bg_color=0x397BB3,
                text_color=C.ink,radius=10,pad=0}}),'button creation failed')
    end

    local root=box(nil,0,0,1024,600,C.bg)
    label(root,20,10,620,23,14,'LuatOS / TRAFFIC FLOW SIM',C.blue)
    label(root,20,33,575,35,27,t('十字路口 · 四向车流','Intersection / Four-way traffic'))
    local total=label(root,707,37,297,28,19,'',C.dim,true)
    local map=box(root,20,77,578,470,C.yard,14)
    shape(map,0,0,578,470,road_art())
    label(map,208,12,48,28,19,t('北','N'),C.ink,true)
    label(map,337,429,48,28,19,t('南','S'),C.ink,true)
    label(map,518,145,48,28,19,t('东','E'),C.ink,true)
    label(map,10,301,48,28,19,t('西','W'),C.ink,true)
    local fleet=shape(map,0,0,578,470,{})

    local p=box(root,614,77,390,470,C.panel,14)
    label(p,12,8,365,28,19,t('四向灯态 · 各车道倒计时','FOUR APPROACHES / COUNTDOWNS'),C.ink)
    local labels={t('北入口','NORTH'),t('东入口','EAST'),t('南入口','SOUTH'),t('西入口','WEST')}
    local moves={t('左转','LEFT'),t('直行','STRAIGHT'),t('右转','RIGHT')}
    local cells={}
    for dir=1,4 do
        local row=box(p,12,43+(dir-1)*75,366,67,0x0E1D2C,9)
        label(row,9,21,74,24,16,labels[dir],C.dim)
        for i=1,3 do
            local x=87+(i-1)*91
            local a={}; arrow(a,13,13,i,cars[i])
            shape(row,x,6,27,28,a)
            label(row,x+30,9,58,21,13,moves[i],cars[i])
            cells[(dir-1)*3+i]=label(row,x,35,85,27,19,'',C.ink,true)
        end
    end
    label(p,12,346,366,24,14,t('红：距变绿    黄 / 绿：当前灯剩余','RED: TO GREEN   YELLOW / GREEN: TIME LEFT'),C.dim)
    local phase=label(p,12,375,369,29,19,'',C.ink)
    local toggle=button(p,12,417,110,t('暂停','Pause'),actions.toggle,true)
    button(p,130,417,120,t('下一相位','Next phase'),actions.step,false)
    button(p,258,417,120,t('重置','Reset'),actions.reset,false)
    label(root,20,562,984,26,16,t('仅供仿真 · 车辆按箭头灯行驶 · 车身颜色代表来车车道',
        'SIMULATION ONLY / CAR COLORS INDICATE THE ORIGIN LANE'),C.dim)

    local phase_names={clear={t('全红清空','ALL RED / CLEARING')},ns_main={t('南北直行和右转','N/S THROUGH + RIGHT')},
        ns_left={t('南北左转','N/S LEFT')},ew_main={t('东西直行和右转','E/W THROUGH + RIGHT')},ew_left={t('东西左转','E/W LEFT')}}
    local last_phase,last_left,last_running,last_passed,last_time
    local cs={}
    return function(info,s)
        if last_time~=s.time then
            local a={}
            for i,r in ipairs(model.routes) do
                local body=cars[(i-1)%3+1]
                for _,car in ipairs(s.lanes[i].cars) do
                    local x,y,dx,dy=model.position(r,car.pos)
                    local u,v=px(x),py(y)
                    if u>=9 and v>=9 and u<=569 and v<=461 then
                        local hx,hy=math.floor(dx*4+0.5),math.floor(dy*4+0.5)
                        line(a,u-hx,v-hy,u+hx,v+hy,body,5)
                        local fx,fy=math.floor(dx*2+0.5),math.floor(dy*2+0.5)
                        local ax,ay=math.floor(dx+0.5),math.floor(dy+0.5)
                        line(a,u+fx-ay,v+fy+ax,u+fx+ay,v+fy-ax,0x1F3C51,2)
                    end
                end
            end
            fleet:set_items(a)
            last_time=s.time
        end
        for i,widget in ipairs(cells) do
            local v=info.lamps[i]
            local prior=cs[i]
            if not prior or prior.color~=v.color then widget:set_color(lamp[v.color]) end
            if not prior or prior.seconds~=v.seconds then widget:set_text(string.format('%02d s',v.seconds)) end
            cs[i]=v
        end
        if last_phase~=info.index or last_left~=info.left then
            phase:set_text(string.format('%02d/%02d   %s  %02ds',info.index,info.count,phase_names[info.key][1],info.left))
            last_phase,last_left=info.index,info.left
        end
        if last_running~=info.running then
            toggle:set_text(info.running and t('暂停','Pause') or t('继续','Resume'))
            last_running=info.running
        end
        if last_passed~=info.passed then
            total:set_text(t('驶离画面：','EXITED: ')..info.passed)
            last_passed=info.passed
        end
    end
end
return M
