-- Loopback is the Studio simulator default. On device use the computer's LAN URL.
local BASE_URL='http://127.0.0.1:8765'
local READ_TOKEN='' -- set privately for authenticated LAN use; never commit a real token
local ADAPTER=nil -- nil uses the firmware's default network adapter
local M={}
local categories={home=true,learn=true,life=true}
local headers=READ_TOKEN~='' and {Authorization='Bearer '..READ_TOKEN} or nil

local function clock(s)
    if type(s)~='string' then return false end
    local h,m=s:match('^(%d%d):(%d%d)$')
    return h and tonumber(h)<24 and tonumber(m)<60
end
local TITLE_MAX,LABEL_MAX=60,40
local function text(s,min,max)
    if type(s)~='string' or #s>4*max or s:find('[%z\1-\31\127]') then return false end
    local n=utf8.len(s)
    return n and n>=min and n<=max
end
function M.fetch(first,last,days,zh)
    if not (http and json and socket) then return nil,'missing network API' end
    local adapter=ADAPTER or socket.dft()
    if not adapter or not socket.adapter(adapter) then return nil,'network not ready' end
    local url=BASE_URL..'/api/v1/events?from='..first..'&to='..last
    local code,_,body=http.request('GET',url,headers,nil,{adapter=adapter,timeout=2000}).wait()
    if code~=200 then return nil,'HTTP '..tostring(code) end
    if type(body)~='string' or #body>96*1024 then return nil,'invalid body size' end
    local ok,data=pcall(json.decode,body)
    if not ok or type(data)~='table' or data.from~=first or data.to~=last or type(data.events)~='table' then
        return nil,'invalid response'
    end
    local by_day={}
    for _,day in ipairs(days) do by_day[day]={} end
    local n=#data.events
    if n>32*#days then return nil,'too many events' end
    for i,e in pairs(data.events) do
        if type(i)~='number' or i%1~=0 or i<1 or i>n or type(e)~='table' or
          type(e.day)~='string' or not by_day[e.day] or not clock(e.start_at) or
          (e.end_at~=nil and (not clock(e.end_at) or e.end_at<=e.start_at)) or
          not categories[e.category] or not text(e.title,1,TITLE_MAX) or not text(e.repeat_label,0,LABEL_MAX) or
          (e.title_en~=nil and not text(e.title_en,1,TITLE_MAX)) or
          (e.repeat_en~=nil and not text(e.repeat_en,0,LABEL_MAX)) then
            return nil,'invalid event'
        end
    end
    for _,e in ipairs(data.events) do
        local entries=by_day[e.day]
        if #entries==32 then return nil,'too many events on one day' end
        entries[#entries+1]={at=e.start_at,end_at=e.end_at,category=e.category,
            text=(not zh and e.title_en) or e.title,rule=(not zh and e.repeat_en) or e.repeat_label}
    end
    return by_day
end
return M
