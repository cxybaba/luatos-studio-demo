local M={}
local C={bg=0xF0EDE5,ink=0x1C332D,sub=0x566962,rail=0x18342D,light=0xB8D3C6,
    paper=0xFFFDFA,line=0xE4E8DF,mint=0xB7E4CE,white=0xFFFFFF}
local NOTE_TITLE_SIZE=13
local TAG_SIZE=11
local TITLE_LINE_H=17
local LEFT_TITLE_LIMIT,WEEK_TITLE_LIMIT=15,10
local DETAIL_ROW_W,DETAIL_PAD_X=565,9
local DETAIL_TITLE_W=DETAIL_ROW_W-2*DETAIL_PAD_X
local DETAIL_TITLE_Y,DETAIL_BOTTOM=23,6
local TAG_H,TAG_TEXT_Y=14,2

local function clip(text,n,suffix)
    local stop=utf8.offset(text,n+1)
    return stop and stop<=#text and text:sub(1,stop-1)..suffix or text
end

local function glyph_width(cp,size)
    -- AirUI uses HzFont advances; use a conservative estimate on builds without the width API.
    local measure=(lcd and lcd.getHzFontStrWidth) or (u8g2 and u8g2.GetHzfontWidth)
    if measure then
        local w=measure(utf8.char(cp),size)
        if w and w>0 then return w end
    end
    if cp>=128 or cp==77 or cp==87 or cp==109 or cp==119 or cp==64 or cp==37 then return size+1 end
    if cp==32 or cp==46 or cp==44 or cp==58 then return size//2 end
    return (size*3+3)//4
end

local no_line_start={}
for _,cp in utf8.codes('，。！？；：、）】》」』') do no_line_start[cp]=true end

local function detail_lines(text,advances)
    local lines={}
    local start,width,space,prev=1,0,nil,nil
    for pos,cp in utf8.codes(text) do
        local advance=advances[cp]
        if not advance then advance=glyph_width(cp,NOTE_TITLE_SIZE); advances[cp]=advance end
        if width+advance>DETAIL_TITLE_W then
            local cut,carry=pos,0
            -- Keep nearby Latin words together without leaving a large gap on the right.
            if space and space.tail<=NOTE_TITLE_SIZE*4 then
                cut,carry=space.pos,space.tail
            elseif no_line_start[cp] and prev and prev.pos>start then
                cut,carry=prev.pos,prev.advance
            end
            lines[#lines+1]=text:sub(start,cut-1):gsub(' +$','')
            start,width,space=cut,carry,nil
        end
        width=width+advance
        if cp==32 then space={pos=pos+1,tail=0}
        elseif space then space.tail=space.tail+advance end
        prev={pos=pos,advance=advance}
    end
    lines[#lines+1]=text:sub(start)
    return lines
end
local group={home={0xDDF1E6,0x266851,'家庭','Home'},learn={0xE9E6F9,0x594586,'学习','Learn'},life={0xF8E9D6,0x86561D,'生活','Life'}}
local weekday={['一']=true,['二']=true,['三']=true,['四']=true,['五']=true,['六']=true,['日']=true,['天']=true}
local weekday_en={Mon=true,Tue=true,Wed=true,Thu=true,Fri=true,Sat=true,Sun=true}
local function recurrence_tag(rule)
    local text=rule:match('^%s*(.-)%s*$')
    local compact=text:gsub('%s+','')
    if compact=='工作日' or compact=='每天' or compact=='每日' or compact=='每周末' then return compact end
    if text=='Weekdays' or text=='Daily' or text=='Every weekend' then return text end
    local days=compact:match('^每周(.+)$') or compact:match('^每[1-9]%d*周(.+)$')
    if days then
        days=days:gsub('周',''):gsub('、',''):gsub('，',''):gsub(',','')
        for _,cp in utf8.codes(days) do if not weekday[utf8.char(cp)] then return '' end end
        return days~='' and compact or ''
    end
    local date=tonumber(compact:match('^每月([1-9]%d?)日$') or text:match('^Monthly on ([1-9]%d?)$'))
    if date and date<=31 then return compact:match('^每月') and compact or text end
    local day=text:match('^Every (%a%a%a)$') or text:match('^Every other (%a%a%a)$')
    if weekday_en[day] then return text end
    -- The bilingual sample historically separates its two weekdays with a slash.
    if text=='Tue / Thu' then return 'Every Tue, Thu' end
    return ''
end

function M.build(act,zh)
    local function t(a,b) return zh and a or b end
    local function box(p,x,y,w,h,color,r,scroll)
        return assert(airui.container{parent=p,x=x,y=y,w=w,h=h,color=color,radius=r or 0,border_width=0,scrollable=scroll or false})
    end
    local function label(p,x,y,w,h,fs,text,color,align)
        return assert(airui.label{parent=p,x=x,y=y,w=w,h=h,font_size=fs,text=text or '',color=color or C.ink,align=align})
    end
    local no_notes=t('暂无备忘','No notes')
    local notes_detail=t('备忘明细','Note details')
    local notes_unavailable=t('备忘暂未加载','Notes unavailable')
    local notes_loading=t('正在获取备忘','Loading notes')
    local function button(p,x,y,w,h,text,fn)
        return assert(airui.button{parent=p,x=x,y=y,w=w,h=h,text=text,font_size=16,on_click=fn,
            style={bg_color=0xE4EFE7,pressed_bg_color=0xC9E0D2,text_color=C.ink,radius=8,pad=0}})
    end
    local root=box(nil,0,0,1024,600,C.bg)
    local left=box(root,16,16,286,568,C.rail,19)
    label(left,17,16,252,22,14,'HOME CALENDAR  /  UTC+8',C.mint)
    -- Use the same style and baseline for HH:MM:SS. Fixed cells prevent layout shifts.
    local clock_x,clock_size=15,52
    local clock_cells={}
    for i=1,8 do
        local separator=i==3 or i==6
        local w=separator and 15 or 33
        clock_cells[i]=label(left,clock_x,40,w,67,clock_size,separator and ':' or '',C.white,airui.TEXT_ALIGN_CENTER)
        clock_x=clock_x+w
    end
    local shown_clock=''
    local function paint_clock(hm,seconds)
        local stamp=hm..':'..seconds
        if stamp==shown_clock then return end
        for i,cell in ipairs(clock_cells) do
            local char=stamp:sub(i,i)
            if i~=3 and i~=6 and char~=shown_clock:sub(i,i) then cell:set_text(char) end
        end
        shown_clock=stamp
    end
    local current=label(left,18,110,254,27,17,'',C.light)
    box(left,17,149,252,1,0x48645A)
    local today_title=label(left,17,164,252,33,25,'',C.white)
    local function tag(p,y)
        y=y+1 -- Keep the smaller chip centered on the original metadata line.
        local chip,last,left
        return function(text,bg,fg,edge,right)
            if text=='' then
                if chip then chip:set_hidden(true) end
                return
            end
            text=clip(text,29,'…')
            local w=6 -- three pixels of horizontal padding on each side
            for _,cp in utf8.codes(text) do w=w+glyph_width(cp,TAG_SIZE) end
            local x=right and edge-w or edge
            if text~=last then
                if chip then chip:destroy() end
                chip=box(p,x,y,w,TAG_H,bg,4)
                -- LVGL text alignment is horizontal; offset the top-anchored glyphs vertically.
                assert(airui.label{parent=chip,x=0,y=TAG_TEXT_Y,w=w,h=TAG_H-TAG_TEXT_Y,font_size=TAG_SIZE,
                    text=text,color=fg,align=airui.TEXT_ALIGN_CENTER})
                last,left=text,x
            else
                chip:set_hidden(false)
                if x~=left then chip:set_pos(x,y); left=x end
            end
            return x+w
        end
    end
    local function category_tag(draw,category,edge,right)
        local g=group[category]
        return draw(t(g[3],g[4]),g[1],g[2],edge,right)
    end
    local function start_time(e)
        return e.at=='' and t('到家后','On arrival') or e.at
    end
    local function timing(e)
        return e.at~='' and e.end_at and e.end_at~='' and e.at..'–'..e.end_at or start_time(e)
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
            agenda=box(left,17,207,252,338,C.rail,0,true)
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
                        local c=box(agenda,0,y,244,44,0x244139,7)
                        cards[n]={box=c,meta=label(c,10,5,164,18,14,'',C.light),tag=tag(c,5),
                            text=label(c,10,22,225,TITLE_LINE_H,NOTE_TITLE_SIZE,'',C.white)}
                    end
                    local c=cards[n]
                    c.box:set_hidden(false); c.box:set_pos(0,y)
                    c.meta:set_text(start_time(e)); c.text:set_text(clip(e.text,LEFT_TITLE_LIMIT,'...'))
                    category_tag(c.tag,e.category,235,true)
                    y=y+48
                end
            end
        end
        for i=n+1,#cards do cards[i].box:set_hidden(true) end
    end

    local right=box(root,316,16,692,568,C.paper,19)
    label(right,19,13,260,43,30,t('一周备忘','Weekly notes'))
    local range=label(right,20,60,458,31,21,'',C.ink)
    local connection=label(right,478,62,190,28,15,'',C.sub)
    button(right,362,20,70,35,t('上周','Prev wk'),function() act.week(-1) end)
    button(right,439,20,70,35,t('下周','Next wk'),function() act.week(1) end)
    button(right,516,20,70,35,t('本周','This wk'),act.today)
    button(right,593,20,80,35,t('使用说明','Guide'),act.guide)
    local names=zh and {'周一','周二','周三','周四','周五','周六','周日'} or {'Mon','Tue','Wed','Thu','Fri','Sat','Sun'}
    local week,items={},{}
    for i,name in ipairs(names) do
        local row=box(right,18,102+(i-1)*64,656,58,C.paper,8)
        row:set_on_click(function() if week[i] then act.day(week[i]) end end)
        local day=label(row,12,7,87,25,20,'')
        label(row,12,33,54,21,14,name,i>=6 and 0x86561D or C.sub)
        local today=label(row,61,33,42,21,14,'',0x237048)
        box(row,105,10,1,38,C.line)
        local details={}
        for j=1,4 do
            local x=119+((j-1)%2)*222
            local y=6+((j-1)//2)*23
            details[j]={dot=box(row,x,y+4,6,6,C.mint,3),at=label(row,x+12,y,47,21,15,'',C.sub),
                text=label(row,x+63,y,152,21,NOTE_TITLE_SIZE,'')}
        end
        -- Center empty/loading messages in the card's content area, excluding the date column.
        local empty=label(row,106,19,550,24,16,'',C.sub,airui.TEXT_ALIGN_CENTER)
        local count=label(row,568,17,76,25,16,'',C.sub)
        items[i]={box=row,day=day,today=today,details=details,empty=empty,count=count}
    end

    local guide=box(root,16,16,992,568,C.paper,18)
    label(guide,24,21,720,51,34,t('备忘屏使用说明','Notes screen guide'))
    button(guide,849,27,118,38,t('返回日历','Back'),act.guide)
    local steps={
        {t('01  今日备忘','01  Today’s notes'),t('点分组标题展开或收起，列表内可上下滑动。','Tap a group to expand or collapse it; swipe to scroll.')},
        {t('02  一周备忘','02  Weekly notes'),t('点「上周」或「下周」浏览，点「本周」回到当前周。','Browse using Prev wk or Next wk, or return with This wk.')},
        {'03  '..notes_detail,t('点日期查看当天完整清单，左侧仍显示今天。','Tap a date to open its full list; the left panel stays on today.')},
        {t('04  数据来源','04  Data source'),t('备忘数据由局域网服务提供；服务断开时保留已加载数据。','A local network service provides notes. Loaded notes stay visible if it goes offline.')}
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
    local list,empty_box,empty_day,records,opened_day,last_popup
    shade:set_hidden(true)
    local function popup(s)
        shade:set_hidden(not s)
        if not s then opened_day=nil; return end
        if s.day~=opened_day then
            heading:set_text(s.day..'  '..s.week)
            if list then list:destroy() end
            list=box(dialog,20,99,576,364,C.paper,0,true)
            empty_box=box(list,0,173,576,24,C.paper)
            empty_day=label(empty_box,0,0,576,24,16,'',C.sub,airui.TEXT_ALIGN_CENTER)
            records={}; opened_day,last_popup=s.day,nil
        end
        -- Once loaded, connectivity does not change the cached dialog's content.
        local sig=tostring(s.loaded)..tostring(not s.loaded and s.offline)..signature(s.entries)
        if sig==last_popup then return end
        last_popup=sig
        local has_notes=#s.entries>0
        summary:set_text(has_notes and (notes_detail..'  '..#s.entries..t(' 项',' items')) or '')
        empty_day:set_text(has_notes and '' or s.loaded and no_notes or
            s.offline and notes_unavailable or notes_loading)
        empty_box:set_hidden(has_notes)
        local y,advances=0,{}
        for i,e in ipairs(s.entries) do
            local lines=detail_lines(e.text,advances)
            local text_h=#lines*TITLE_LINE_H
            local h=DETAIL_TITLE_Y+text_h+DETAIL_BOTTOM
            local row=records[i]
            -- AirUI's public container API sizes at construction. Rebuild only resized rows.
            if not row or row.h~=h then
                if row then row.box:destroy() end
                local card=box(list,0,y,DETAIL_ROW_W,h,C.paper,0)
                box(card,0,h-1,DETAIL_ROW_W,1,C.line)
                row={box=card,h=h,meta=label(card,DETAIL_PAD_X,5,91,18,15,'',C.sub),
                    category=tag(card,5),repeat_tag=tag(card,5),
                    text=label(card,DETAIL_PAD_X,DETAIL_TITLE_Y,DETAIL_TITLE_W,text_h,NOTE_TITLE_SIZE,'')}
                records[i]=row
            end
            row.box:set_hidden(false); row.box:set_pos(0,y)
            row.text:set_text(table.concat(lines,'\n'))
            local time=timing(e)
            row.meta:set_text(time)
            local edge=category_tag(row.category,e.category,#time>5 and 101 or 55)
            row.repeat_tag(recurrence_tag(e.rule),0xEBEFEB,C.sub,edge+6)
            y=y+h
        end
        for i=#s.entries+1,#records do records[i].box:set_hidden(true) end
    end
    return function(s)
        guide:set_hidden(not s.guide)
        current:set_text(s.today..'  '..s.today_week)
        popup(s.modal)
        range:set_text(s.range)
        connection:set_text(s.offline and t('服务未连接','Service unavailable') or '')
        today_title:set_text(t('今日备忘','Today’s notes')..(s.today_loaded and ('  '..s.count..t(' 项',' items')) or ''))
        today_list(s)
        week=s.week
        for i,v in ipairs(items) do
            local d=week[i]; local rows=d.rows
            local today=d.key==s.today
            v.box:set_color(today and 0xE6F2E9 or i>=6 and 0xFAF7F1 or 0xF8FAF6)
            v.box:set_border_color(today and 0x339264 or C.line,today and 2 or 1)
            v.day:set_text(string.format('%02d/%02d',d.m,d.d))
            v.today:set_text(today and t('今天','Today') or '')
            v.empty:set_text(#rows~=0 and '' or not d.supported and t('超出日期范围','Date out of range')
                or d.loaded and no_notes or s.offline and notes_unavailable or notes_loading)
            v.count:set_text(#rows>0 and (t('', 'Events: ')..#rows..t(' 项  >','  >')) or '')
            for j,c in ipairs(v.details) do
                local e=rows[j]
                c.dot:set_hidden(not e)
                c.at:set_text(e and start_time(e) or '')
                c.text:set_text(e and clip(e.text,WEEK_TITLE_LIMIT,'...') or '')
                if e then c.dot:set_color(group[e.category][2]) end
            end
        end
    end,paint_clock
end
return M
