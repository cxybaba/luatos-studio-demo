local M = {}
local C={bg=0xF2EFE8,paper=0xFFFDFA,ink=0x172C2A,soft=0x536660,rail=0x18332F,
    mint=0xAEE8CB,white=0xFFFFFF,muted=0xB9D0C4,pale=0xE1F1E8,amber=0xF7DE9D,red=0x9C362D}
function M.build(act, zh)
    local function t(c,e) return zh and c or e end
    local function box(p,x,y,w,h,c,r)
        return assert(airui.container{parent=p,x=x,y=y,w=w,h=h,color=c,radius=r or 0,
            border_width=0,scrollable=false},'container')
    end
    local function label(p,x,y,w,h,size,text,color)
        return assert(airui.label{parent=p,x=x,y=y,w=w,h=h,font_size=size,text=text or '',color=color or C.ink},'label')
    end
    local function btn(p,x,y,w,h,txt,fn,pale)
        return assert(airui.button{parent=p,x=x,y=y,w=w,h=h,text=txt,font_size=18,on_click=fn,
            style={bg_color=pale and C.pale or C.rail,pressed_bg_color=0x568071,
                text_color=pale and C.ink or C.white,radius=11,pad=0}},'button')
    end
    local root=box(nil,0,0,1024,600,C.bg)
    local rail=box(root,20,20,254,560,C.rail,22)
    label(rail,20,22,214,24,16,'HOME MEMO  /  01',C.mint)
    local clock=label(rail,18,69,215,74,55,'--:--',C.white)
    local day=label(rail,21,153,214,24,18,'',C.muted)
    box(rail,20,207,212,1,0x45635A)
    label(rail,20,232,215,26,19,t('下一次提醒','NEXT REMINDER'),C.muted)
    local next_at=label(rail,20,268,214,51,35,'--:--',C.mint)
    local wait_count=label(rail,20,340,216,28,18,'',C.white)
    local home_count=label(rail,20,379,216,28,18,'',C.white)
    box(rail,20,448,212,1,0x45635A)
    local mode=label(rail,20,470,216,30,18,'',C.mint)
    local detail=label(rail,20,507,216,40,15,'',C.muted)

    local pane=box(root,294,20,710,560,C.paper,22)
    local title=label(pane,24,21,505,55,37,t('客厅备忘录','Living room memo'))
    local subtitle=label(pane,26,83,650,32,18,'',C.soft)
    local pagebtn=btn(pane,550,30,132,41,t('使用说明','Guide'),act.guide,true)
    local cards={}
    for i=1,3 do
        local card=box(pane,24,129+(i-1)*104,662,92,i%2==1 and 0xF2F7F1 or 0xF5F3EA,14)
        local kind=label(card,17,8,620,22,16,'',C.soft)
        local text=label(card,17,33,628,55,21,'')
        cards[i]={kind=kind,text=text}
    end
    local modebtn=btn(pane,24,460,174,43,t('连接家庭电脑','Connect bridge'),act.mode,false)
    local timebtn=btn(pane,210,460,152,43,t('快进到 08:00','Jump to 08:00'),act.jump,true)
    local homebtn=btn(pane,374,460,142,43,t('模拟到家','Demo arrival'),act.arrive,true)
    local nextbtn=btn(pane,528,460,158,43,t('下一页','Next page'),act.next,true)
    local footer=label(pane,25,522,654,27,15,'',C.soft)

    return function(s, live, status, guide, page)
        local function set(w,v) w:set_text(v) end
        set(clock,s and s.clock or '--:--')
        set(day,s and (s.day..'  /  UTC+8') or 'UTC+8')
        set(next_at,s and s.next_at~='' and s.next_at or '--:--')
        set(wait_count,t('定时待显示  ','Scheduled  ')..(s and s.pending_time or '-'))
        set(home_count,t('等待到家  ','Awaiting home  ')..(s and s.pending_arrival or '-'))
        local status_text={online=t('已连接家庭电脑','Home bridge online'),connecting=t('正在连接…','Connecting…'),
            offline=t('离线 · 保留上次画面','Offline / last view'),failed=t('未连上家庭电脑','Bridge unavailable')}
        set(mode,live and status_text[status] or t('离线情景演示','SCENARIO PREVIEW'))
        set(detail,live and t('飞书 Agent → 家庭电脑','Chat agent → home PC') or t('示例清单 · 演示时钟','Sample list / demo clock'))
        set(title,guide and t('怎样让客厅屏提醒','How it works') or t('客厅备忘录','Living room memo'))
        set(pagebtn,guide and t('返回清单','Back to list') or t('使用说明','Guide'))
        set(modebtn,live and t('返回情景演示','Scenario demo') or t('连接家庭电脑','Connect bridge'))
        set(timebtn,live and t('立即刷新','Sync now') or t('快进到 08:00','Jump to 08:00'))
        set(homebtn,live and t('到家用飞书','Use chat for arrival') or t('模拟到家','Demo arrival'))
        local total=s and #s.items or 0
        local pages=math.max(1,math.ceil(total/3))
        page=math.max(1,math.min(page,pages))
        set(nextbtn, (live or pages>1) and (t('翻页 ','Page ')..page..'/'..pages) or t('重置演示','Reset demo'))
        set(subtitle,guide and t('用飞书聊天管理 · 到点才显示正文','Manage by chat; the text appears only when due') or
            t('当前可见  ','Visible now  ')..total..t(' 条',' items'))
        local steps={
            {t('01  晚上记录','01  Plan the night before'),t('在飞书告诉 Agent：明早八点，提醒带钥匙。','Tell the agent: remind me to take the keys tomorrow at 08:00.')},
            {t('02  客厅小屏按时显示','02  Show it on time'),t('家庭电脑保存清单；小屏从家庭电脑读取。','The home computer stores the list; this screen reads it.')},
            {t('03  下班到家','03  Arriving home'),t('在飞书说“我到家了”，再显示到家清单。','Say “I am home” in chat to show the arrival list.')}
        }
        for i,card in ipairs(cards) do
            local row=s and s.items[(page-1)*3+i]
            if guide then set(card.kind,steps[i][1]); set(card.text,steps[i][2])
            elseif row then
                set(card.kind,(row.kind=='arrival' and t('到家  /  ','ARRIVAL  /  ') or t('定时  /  ','SCHEDULED  /  '))..row.at)
                set(card.text,row.text)
            elseif total==0 and i==1 then
                set(card.kind,t('等待提醒','WAITING'))
                set(card.text,live and not s and t('请先启动本机桥接服务。','Start the home bridge first.') or t('到点或确认到家后，清单才会显示。','Items appear when due or after arrival is confirmed.'))
            else set(card.kind,''); set(card.text,'') end
        end
        set(footer,live and t('只显示当天已触发事项  /  不采集定位','Today’s triggered reminders / no location tracking') or
            t('按“快进”看早晨清单，按“模拟到家”看晚间清单','Jump to see morning notes; simulate arrival for evening notes'))
    end
end
return M
