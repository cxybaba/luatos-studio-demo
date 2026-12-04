-- Run as the entry point of a disposable simulator project with memo_store/scene.
PROJECT='agenda_store_check'
VERSION='1.0.0'
local sys=require 'sys'
local storage=require 'memo_store'
local function check()
    local path='/agenda_store_check.db'
    local day='2026-12-04'
    local repo,seeded=storage.open(path,day)
    assert(repo and seeded==true)
    local before=assert(repo:list(day,day))
    assert(#before==10 and before[1].start_at=='07:35')
    assert(#assert(repo:list('2026-12-06','2026-12-06'))==0)
    local event={day=day,start_at='21:10',end_at='21:25',title="O'Neil 的虚构日程",category='life'}
    local id=assert(repo:create(event))
    local entries=assert(repo:list(day,day))
    assert(#entries==11 and entries[11].id==id and entries[11].title==event.title and entries[11].end_at=='21:25')
    event.title='数据库改名验证'; event.end_at=nil
    assert(repo:update(id,event))
    repo:close()
    repo,seeded=storage.open(path,day)
    assert(repo and seeded==false)
    entries=assert(repo:list(day,day))
    assert(#entries==11 and entries[11].id==id and entries[11].title==event.title and entries[11].end_at==nil)
    assert(repo:delete(id) and repo:delete(id)==false and repo:update(id,event)==false)
    assert(repo:delete(before[1].id))
    event.day='2026-02-30'; assert(repo:create(event)==nil)
    event.day=day; event.start_at='24:00'; assert(repo:create(event)==nil)
    event.start_at='21:10'; event.title='  '; assert(repo:create(event)==nil)
    assert(repo:list(day,'2026-11-30')==nil)
    repo:close()
    repo,seeded=storage.open(path,day)
    assert(repo and seeded==false and #assert(repo:list(day,day))==9)
    repo:close()
    log.info('STORE_CHECK_PASS','create/list/update/delete, invalid input, reopen and no reseed')
end
sys.taskInit(check)
sys.run()
