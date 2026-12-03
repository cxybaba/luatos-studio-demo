local M = {}
local rows = {
    {id=1, kind='time', minute=480, text='带上钥匙和工牌', en='Take keys and work badge'},
    {id=2, kind='time', minute=480, text='书包里放水杯和作业本', en='Pack water bottle and homework'},
    {id=3, kind='arrival', text='把洗好的衣服晾起来', en='Hang out the laundry'},
    {id=4, kind='arrival', text='陪孩子读书二十分钟', en='Read with the kids for 20 minutes'}
}
local function clock(m) return string.format('%02d:%02d',math.floor(m/60),m%60) end

function M.sample(minute, arrived, zh)
    local s={day='2026-12-04',clock=clock(minute),items={},pending_time=0,
        pending_arrival=0,next_at='',arrived=arrived~=nil}
    for _,r in ipairs(rows) do
        local when=r.kind=='time' and r.minute or arrived
        if r.kind=='arrival' and not arrived then
            s.pending_arrival=s.pending_arrival+1
        elseif minute<when then
            s.pending_time=s.pending_time+1
            if s.next_at=='' then s.next_at=clock(when) end
        else
            s.items[#s.items+1]={id=r.id,kind=r.kind,at=clock(when),text=zh and r.text or r.en}
        end
    end
    return s
end

local function time_ok(s)
    if type(s)~='string' then return false end
    local h,m=s:match('^(%d%d):(%d%d)$')
    return h and tonumber(h)<24 and tonumber(m)<60
end
local function count_ok(n) return type(n)=='number' and n>=0 and n<=48 and n%1==0 end
function M.valid(s)
    if type(s)~='table' or type(s.day)~='string' or not s.day:match('^%d%d%d%d%-%d%d%-%d%d$')
        or not time_ok(s.clock) or not count_ok(s.pending_time) or not count_ok(s.pending_arrival)
        or (s.next_at~='' and not time_ok(s.next_at)) or type(s.arrived)~='boolean'
        or type(s.items)~='table' or #s.items+s.pending_time+s.pending_arrival>48 then return false end
    for _,r in ipairs(s.items) do
        if type(r)~='table' or type(r.id)~='number' or r.id<1 or not time_ok(r.at)
            or (r.kind~='time' and r.kind~='arrival') or type(r.text)~='string'
            or #r.text==0 or #r.text>160 or r.text:find('[%z\1-\31\127]') then return false end
    end
    return true
end
return M
