-- Visual simulation only: no external signals, GPIO, or device I/O.
local M={step_ms=100}
local K=10
local speed,gap,stop_dist,edge=7,26,91,78
local names={'N','E','S','W'}
local turns={'left','straight','right'}
local lateral={left=12,straight=38,right=64}
local routes={}

local function route(dir,turn)
    local d=lateral[turn]
    local r={dir=dir,turn=turn,points={},length=0}
    local function point(x,y)
        for _=2,dir do x,y=-y,x end
        local prev=r.points[#r.points]
        if prev then r.length=r.length+math.sqrt((x-prev.x)^2+(y-prev.y)^2) end
        r.points[#r.points+1]={x=x,y=y,s=r.length}
    end
    point(-d,-310); point(-d,-stop_dist)
    r.stop=r.length
    point(-d,-edge)
    if turn=='straight' then
        point(-d,edge); point(-d,310)
    else
        local side=turn=='left' and 1 or -1
        for i=1,20 do
            local t=i/20
            point(-d+(side*edge+d)*t*t,side*d+(-edge-side*d)*(1-t)^2)
        end
        point(side*310,side*d)
    end
    return r
end
for dir=1,4 do
    for _,turn in ipairs(turns) do routes[#routes+1]=route(dir,turn) end
end

local phases={}
local function group(key,dirs,moves,seconds)
    local open={}
    for _,dir in ipairs(dirs) do
        for _,move in ipairs(moves) do open[(dir-1)*3+move]=true end
    end
    phases[#phases+1]={key=key,color='green',open=open,steps=seconds*K}
    phases[#phases+1]={key=key,color='yellow',open=open,steps=3*K}
    phases[#phases+1]={key='clear',color='red',open={},steps=3*K}
end
phases[1]={key='clear',color='red',open={},steps=3*K}
group('ns_main',{1,3},{2,3},11)
group('ns_left',{1,3},{1},7)
group('ew_main',{2,4},{2,3},11)
group('ew_left',{2,4},{1},7)
-- The start phase is also the wraparound clearance.
phases[#phases]=nil

local function color(p,lane) return p.open[lane] and p.color or 'red' end
local function advance(s)
    s.phase=s.phase%#phases+1
    s.left=phases[s.phase].steps
end
local function rng(s,n)
    s.seed=(s.seed*48271)%2147483647
    return s.seed%n
end
local function add(s,lane,pos)
    local q=s.lanes[lane].cars
    s.last_id=s.last_id+1
    q[#q+1]={id=s.last_id,pos=pos,entered=false}
end
function M.new(seed)
    local s={phase=1,left=phases[1].steps,running=true,time=0,passed=0,lanes={},last_id=0,seed=seed or 1709}
    for i,r in ipairs(routes) do
        s.lanes[i]={cars={},arrival=4+rng(s,27)}
        add(s,i,r.stop-2-rng(s,18)); add(s,i,r.stop-56-rng(s,20))
        if i%3~=2 then add(s,i,r.stop-114-rng(s,18)) end
    end
    return s
end

function M.position(r,s)
    local p=r.points
    for i=2,#p do
        if s<=p[i].s then
            local a,b=p[i-1],p[i]
            local d=b.s-a.s
            local u=math.max(0,(s-a.s)/d)
            return a.x+(b.x-a.x)*u,a.y+(b.y-a.y)*u,(b.x-a.x)/d,(b.y-a.y)/d
        end
    end
    return p[#p].x,p[#p].y,0,0
end

local function tick(s)
    local phase=phases[s.phase]
    for i,r in ipairs(routes) do
        local lane=s.lanes[i]
        local q=lane.cars
        local g=color(phase,i)=='green'
        local ahead=math.huge
        for _,car in ipairs(q) do
            local limit=(g or car.entered) and r.length or r.stop
            car.pos=math.min(car.pos+speed,ahead-gap,limit)
            if car.pos>r.stop and not car.entered then car.entered=true end
            ahead=car.pos
        end
        if q[1] and q[1].pos>=r.length then table.remove(q,1); s.passed=s.passed+1 end
        lane.arrival=math.max(0,lane.arrival-1)
        -- Hold the next arrival offscreen until it has room; never delete queued cars.
        if lane.arrival==0 and (#q==0 or q[#q].pos>=gap) then
            add(s,i,0)
            lane.arrival=41+rng(s,21)
        end
    end
    s.time=s.time+1
    s.left=s.left-1
    if s.left==0 then advance(s) end
end
function M.tick(s) if s.running then tick(s) end end
function M.step(s)
    s.running=false
    for _=1,s.left do tick(s) end
end

function M.snapshot(s)
    local p=phases[s.phase]
    local lamps={}
    for i=1,#routes do
        local c=color(p,i)
        local n=s.left
        for offset=1,#phases-1 do
            local future=phases[(s.phase+offset-1)%#phases+1]
            if color(future,i)~=c then break end
            n=n+future.steps
        end
        lamps[i]={color=c,seconds=math.ceil(n/K)}
    end
    return {key=p.key,color=p.color,index=s.phase,count=#phases,left=math.ceil(s.left/K),
        running=s.running,passed=s.passed,lamps=lamps}
end

-- Body clearance is 21 map units, including screen rounding.
-- Sample pairs at most four units apart along each path.
function M.validate_plan()
    local samples={}
    for i,r in ipairs(routes) do
        assert(r.length-r.stop < 60*speed,'clearance shorter than travel')
        local a={}
        for n=0,math.ceil(r.length/4) do
            local x,y=M.position(r,math.min(n*4,r.length))
            a[#a+1]={x,y}
        end
        samples[i]=a
    end
    for _,phase in ipairs(phases) do
        if phase.color=='green' then
            for i=1,#routes do
                for j=i+1,#routes do
                    if phase.open[i] and phase.open[j] then
                        for _,a in ipairs(samples[i]) do
                            for _,b in ipairs(samples[j]) do
                                assert((a[1]-b[1])^2+(a[2]-b[2])^2>25^2,'crossing active paths')
                            end
                        end
                    end
                end
            end
        end
    end
end

M.routes,M.directions,M.turns=routes,names,turns
M.gap,M.speed=gap,speed
return M
