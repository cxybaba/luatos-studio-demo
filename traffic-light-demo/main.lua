PROJECT = 'traffic_lights_demo'
VERSION = '3.0.0'
local sys = require 'sys'
local cycle = require 'traffic_cycle'
local ui = require 'traffic_ui'
local TAG, W, H = 'traffic_demo_v3', 1024, 600

local function required(stage, value, detail)
    if not value then
        local msg = tostring(detail or value)
        log.error(TAG, stage, msg)
        error(TAG .. ' ' .. stage .. ': ' .. msg, 0)
    end
    return value
end

sys.taskInit(function()
    log.info(TAG,'airui.init',W,H,'RGB565')
    required('airui.global',airui,'AirUI required')
    local fmt = required('airui.pixel_format',airui.COLOR_FORMAT_RGB565,'RGB565 required')
    required('airui.init',airui.init(W,H,fmt))
    local zh, font_err = false, 'font_load unavailable'
    if type(airui.font_load) == 'function' then
        local ok, font, detail = pcall(airui.font_load,{type='hzfont',size=20,cache_size=1024,antialias=1})
        zh, font_err = ok and not not font, detail or font
    end
    if not zh then log.warn(TAG,'font_load: English fallback',tostring(font_err)) end

    log.info(TAG,'motion.validate')
    cycle.validate_plan()
    local state, timer, render, ready = cycle.new(), nil, nil, false
    local function repaint() render(cycle.snapshot(state),state) end
    local function stop()
        if timer then sys.timerStop(timer); timer = nil end
    end
    local function start()
        stop()
        timer = required('clock.start',sys.timerLoopStart(function()
            cycle.tick(state)
            repaint()
        end,cycle.step_ms),'timerLoopStart failed')
    end
    local actions = {}
    function actions.toggle()
        if not ready then return end
        state.running = not state.running
        if state.running then start() else stop() end
        repaint()
    end
    function actions.step()
        if not ready then return end
        stop()
        cycle.step(state)
        repaint()
    end
    function actions.reset()
        if not ready then return end
        state = cycle.new()
        repaint()
        start()
    end
    log.info(TAG,'first_frame.build')
    render = ui.build(actions,zh)
    repaint()
    log.info(TAG,'first_frame.refresh')
    required('first_frame.refresh',airui.full_refresh())
    start()
    ready = true
    log.info(TAG,'READY four_way',W,H)
end)

sys.run()
