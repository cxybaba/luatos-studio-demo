local M={}
local C={bg=0xF0EDE5,ink=0x1C332D,sub=0x566962,rail=0x18342D,light=0xB8D3C6,
    paper=0xFFFDFA,line=0xE4E8DF,mint=0xB7E4CE,white=0xFFFFFF}
local group={home={0xDDF1E6,0x266851,'家庭','Home'},learn={0xE9E6F9,0x594586,'学习','Learn'},life={0xF8E9D6,0x86561D,'生活','Life'}}
function M.build(act,zh)
    local function t(a,b) return zh and a or b end
    local function box(p,x,y,w,h,color,r,scroll)
        return assert(airui.container{parent=p,x=x,y=y,w=w,h=h,color=color,radius=r or 0,border_width=0,scrollable=scroll or false})
    end
    local function label(p,x,y,w,h,fs,text,color)
        return assert(airui.label{parent=p,x=x,y=y,w=w,h=h,font_size=fs,text=text or '',color=color or C.ink})
    end
    local function button(p,x,y,w,h,text,fn)
        return assert(airui.button{parent=p,x=x,y=y,w=w,h=h,text=text,font_size=16,on_click=fn,
            style={bg_color=0xE4EFE7,pressed_bg_color=0xC9E0D2,text_color=C.ink,radius=8,pad=0}})
    end
    local root=box(nil,0,0,1024,600,C.bg)
    local left=box(root,16,16,286,568,C.rail,19)
    label(left,17,16,252,22,14,'HOME CALENDAR  /  UTC+8',C.mint)
    local clock=label(left,15,40,248,67,52,'',C.white)
    local current=label(left,18,110,254,27,17,'',C.light)
    box(left,17,149,252,1,0x48645A)
    label(left,17,164,252,33,25,t('今日日程','Today’s agenda'),C.white)
    local count=label(left,18,203,251,25,16,'',C.light)
    local function clip(text,n)
        local stop=utf8.offset(text,n+1)
        return stop and text:sub(1,stop-1)..'…' or text
    end
    local function timing(e)
        if e.at=='' then return t('到家后','On arrival') end
        return e.end_at and e.end_at~='' and e.at..'–'..e.end_at or e.at
    end
    local function signature(rows)
        local parts={}
        for _,e in ipairs(rows) do parts[#parts+1]=table.concat({e.at,e.end_at or '',e.text,e.category,e.rule},'\1') end
        return table.concat(parts,'\2')
    end
    local sections={t('进行中','In progress'),t('待开启','Upcoming'),t('已完结','Finished')}
    local accents={C.mint,0xEBD3A0,0xAFBFBA}
    local agenda,heads,cards,last_day,last_list
    local function today_list(s)
        if s.today~=last_day then
            if agenda then agenda:destroy() end
            agenda=box(left,17,231,252,302,C.rail,0,true)
            heads,cards={},{}
            for i=1,3 do
                local h=box(agenda,0,0,244,36,0x25463C,7)
                h:set_on_click(function() act.toggle(i) end)
                heads[i]={box=h,label=label(h,10,7,197,23,17,'',accents[i]),
                    arrow=label(h,213,7,24,23,17,'',accents[i])}
            end
            last_day,last_list=s.today,nil
        end
        local parts={}
        for i=1,3 do parts[i]=(s.open[i] and '1' or '0')..signature(s.groups[i]) end
        local sig=table.concat(parts,'\3')
        if sig==last_list then return end
        last_list=sig
        local y,n=0,0
        for i,h in ipairs(heads) do
            local rows=s.groups[i]
            h.box:set_pos(0,y); h.label:set_text(sections[i]..'  '..#rows)
            h.arrow:set_text(#rows==0 and '·' or s.open[i] and '−' or '+')
            y=y+42
            if s.open[i] then
                for _,e in ipairs(rows) do
                    n=n+1
                    if not cards[n] then
                        local c=box(agenda,0,y,244,53,0x244139,7)
                        cards[n]={box=c,meta=label(c,10,5,225,20,14,'',C.light),
                            text=label(c,10,25,225,27,18,'',C.white)}
                    end
                    local c=cards[n]
                    c.box:set_hidden(false); c.box:set_pos(0,y)
                    c.meta:set_text(timing(e)); c.text:set_text(clip(e.text,12))
                    y=y+57
                end
            end
        end
        for i=n+1,#cards do cards[i].box:set_hidden(true) end
    end
    label(left,18,542,250,20,13,t('上下滑动 · 点标题展开或收起','Swipe to scroll · tap a group'),C.light)

    local right=box(root,316,16,692,568,C.paper,19)
    label(right,19,13,260,43,30,t('一周日程','Weekly schedule'))
    local range=label(right,20,60,458,31,21,'',C.ink)
    button(right,362,20,70,35,t('上周','Prev wk'),function() act.week(-1) end)
    button(right,439,20,70,35,t('下周','Next wk'),function() act.week(1) end)
    button(right,516,20,70,35,t('本周','This wk'),act.today)
    button(right,593,20,80,35,t('使用说明','Guide'),act.guide)
    label(right,458,65,212,24,14,t('点日期查看完整清单','Tap a day for the full list'),C.sub)
    local names=zh and {'周一','周二','周三','周四','周五','周六','周日'} or {'Mon','Tue','Wed','Thu','Fri','Sat','Sun'}
    local week,items={},{}
    for i,name in ipairs(names) do
        local row=box(right,18,102+(i-1)*64,656,58,C.paper,8)
        row:set_on_click(function() if week[i] then act.day(week[i]) end end)
        local day=label(row,12,7,87,25,20,'')
        label(row,12,33,59,21,14,name,i>=6 and 0x86561D or C.sub)
        local today=label(row,69,33,47,21,14,'',0x237048)
        box(row,124,10,1,38,C.line)
        local details={}
        for j=1,2 do
            local y=4+(j-1)*25
            details[j]={dot=box(row,140,y+10,6,6,C.mint,3),at=label(row,155,y+1,99,23,14,'',C.sub),
                text=label(row,256,y,292,24,16,'')}
        end
        local empty=label(row,140,17,400,24,16,'',C.sub)
        local count=label(row,568,17,76,25,16,'',C.sub)
        items[i]={box=row,day=day,today=today,details=details,empty=empty,count=count}
    end

    local guide=box(root,16,16,992,568,C.paper,18)
    label(guide,24,21,720,51,34,t('用飞书 Agent 管理客厅日程','Manage the family calendar by chat'))
    button(guide,849,27,118,38,t('返回日历','Back'),act.guide)
    local steps={
        {t('01  新建一个日程','01  Add an event'),t('「周六上午九点半去图书馆还书。」','“Return library books Saturday at 09:30.”')},
        {t('02  自定义重复','02  Set a custom repeat'),t('「每隔两周，周二和周四 18:40 游泳，到 3 月 31 日。」','“Swim every other week, Tue and Thu at 18:40, through March 31.”')},
        {t('03  更改或取消','03  Edit or cancel'),t('「把下周的烘焙课调到十点。」先让 Agent 确认日期和事项。','“Move next week’s baking class to 10:00.” Confirm the event and date first.')},
        {t('04  看一眼当天安排','04  View a day'),t('在周视图点日期，弹窗内上下滑动；左侧始终显示今天。','Tap a date for a popup; the left column always shows today.')}
    }
    for i,s in ipairs(steps) do
        local card=box(guide,24,98+(i-1)*108,944,96,i%2==1 and 0xEFF5EE or 0xF6F2EA,12)
        label(card,16,9,907,27,18,s[1],C.sub)
        label(card,16,39,908,50,23,s[2])
    end
    -- Cover only the week panel, keeping the live day agenda readable.
    local shade=box(right,0,0,692,568,0xDCE5DC,19)
    shade:set_on_click(act.close)
    local dialog=box(shade,38,39,616,490,C.paper,17)
    dialog:set_on_click(function() end)
    local heading=label(dialog,20,18,474,37,27,'')
    local summary=label(dialog,21,62,550,25,16,'',C.sub)
    button(dialog,509,20,85,37,t('关闭','Close'),act.close)
    local list,records,opened_day,last_popup
    shade:set_hidden(true)
    local function popup(s)
        shade:set_hidden(not s)
        if not s then opened_day=nil; return end
        heading:set_text(s.day..'  '..s.week)
        if s.day~=opened_day then
            if list then list:destroy() end
            list=box(dialog,20,99,576,364,C.paper,0,true)
            records={}; opened_day,last_popup=s.day,nil
        end
        local sig=signature(s.entries)
        if sig==last_popup then return end
        last_popup=sig
        summary:set_text(#s.entries==0 and t('这一天暂无日程','No events for this day') or
            t('日程明细  ','Day events  ')..#s.entries..t(' 项 · 上下滑动',' · swipe to scroll'))
        for i,e in ipairs(s.entries) do
            if not records[i] then
                local card=box(list,0,(i-1)*67,565,67,C.paper,0)
                box(card,0,66,565,1,C.line)
                records[i]={box=card,meta=label(card,9,5,546,22,15,'',C.sub),
                    text=label(card,9,28,546,38,18,'')}
            end
            local row=records[i]; local g=group[e.category]
            row.box:set_hidden(false); row.text:set_text(e.text)
            row.meta:set_text(timing(e)..'  /  '..t(g[3],g[4])..(e.rule~='' and '  /  '..e.rule or ''))
        end
        for i=#s.entries+1,#records do records[i].box:set_hidden(true) end
    end
    return function(s)
        guide:set_hidden(not s.guide)
        clock:set_text(s.clock); current:set_text(s.today..'  '..s.today_week)
        popup(s.modal)
        range:set_text(s.range)
        count:set_text(t('当日安排  ','Day agenda  ')..s.count..t(' 项',' events'))
        today_list(s)
        week=s.week
        for i,v in ipairs(items) do
            local d=week[i]; local rows=d.rows
            local today=d.key==s.today
            v.box:set_color(today and 0xE6F2E9 or i>=6 and 0xFAF7F1 or 0xF8FAF6)
            v.box:set_border_color(today and 0x339264 or C.line,today and 2 or 1)
            v.day:set_text(string.format('%02d/%02d',d.m,d.d))
            v.today:set_text(today and t('今天','Today') or '')
            v.empty:set_text(#rows~=0 and '' or d.supported and t('暂无日程','No events') or t('超出日期范围','Date out of range'))
            v.count:set_text(#rows>0 and (t('', 'Events: ')..#rows..t(' 项  >','  >')) or '')
            for j,c in ipairs(v.details) do
                local e=rows[j]
                c.dot:set_hidden(not e)
                c.at:set_text(e and timing(e) or '')
                c.text:set_text(e and clip(e.text,17) or '')
                if e then c.dot:set_color(group[e.category][2]) end
            end
        end
    end
end
return M
