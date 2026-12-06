"""Run the real service and Studio simulator in a new, disposable --out directory."""
import argparse
import base64
import json
import os
import socket
import sqlite3
import subprocess
import sys
import time
import urllib.request
from pathlib import Path


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def wait_until(test, seconds=10):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if result := test():
            return result
        time.sleep(.06)
    raise AssertionError('timed out waiting for ' + test.__name__)


def run(app, out):
    source = Path(__file__).resolve().parents[1]
    out.mkdir()
    http_port, control_port = free_port(), free_port()
    while http_port == control_port:
        control_port = free_port()
    env = {k:v for k,v in os.environ.items() if not k.startswith(('AITEST_','DSH_','AGENDA_READ_TOKEN'))}
    cli = [sys.executable,'-B',source/'sqlite-server'/'agenda_server.py','--db',out/'calendar.db']
    def run_cli(*args):
        return subprocess.check_output(cli+list(args),text=True,env=env,cwd=out).strip()
    assert run_cli('init','--demo','--anchor','2026-12-04') == '327 events inserted'
    # Include the supported 60-character boundary in the published demo screenshots.
    demo_day = '2026-12-04'
    desk = next(e for e in json.loads(run_cli('list','--from',demo_day,'--to',demo_day)) if e['start_at']=='10:40')
    desk_title = '整理书桌时先把课本和练习册按科目分类再把用过的文具放回收纳盒最后擦干净桌面并提前准备好明天上课需要用到的资料和随身物品。'
    assert len(desk_title)==60
    run_cli('update',str(desk['id']),'--day',demo_day,'--start',desk['start_at'],'--end',desk['end_at'],
            '--title',desk_title,'--category',desk['category'])
    (out/'check_groups.lua').write_text((source/'tests'/'check_groups.lua').read_text())
    for name in ('main.lua','memo_feed.lua','memo_scene.lua','memo_ui.lua'):
        text = (source/name).read_text()
        if name=='memo_feed.lua':
            text = text.replace('127.0.0.1:8765',f'127.0.0.1:{http_port}')
        if name=='memo_scene.lua':
            text = text.replace("os.date('!*t',os.time()+8*3600)",'{year=2026,month=12,day=4,hour=12,min=25,sec=0}')
        if name=='main.lua':
            text = text.replace("local scene=require 'memo_scene'", "local scene=require 'memo_scene'\nassert(require 'check_groups')\nlog.info('calendar_test','PASS group time boundaries')", 1)
        (out/name).write_text(text)
    srv = sim = None
    with (out/'server.log').open('w') as log:
        def start():
            return subprocess.Popen(cli+['serve','--port',str(http_port)],env=env,cwd=out,stdout=log,stderr=log)
        def stop(proc):
            if proc and proc.poll() is None:
                proc.terminate()
                proc.wait(5)
        def logs():
            return ''.join(f.read_text(errors='replace') for f in out.glob('luatos_pc_*.log'))
        def marker(text, seconds=10, since=0):
            def check_log():
                current = logs()
                # The native socket logs refusal when the server is deliberately stopped.
                errors = [line for line in current.splitlines() if '] E/' in line and
                          not ('] E/posix_net ' in line and 'connect failed' in line)]
                assert sim.poll() is None and not errors, current
                return text in current[since:]
            wait_until(check_log,seconds)
        try:
            # Start the screen before its feed, to cover cold-start outage as well.
            sim = subprocess.Popen([app,'--headless','--log-dir=.',f'--agent-ctl=127.0.0.1:{control_port}',out],
                                   env=env,cwd=out,stdout=subprocess.DEVNULL)
            marker('PASS group time boundaries')
            marker('READY home_calendar 1024 600')
            marker('feed unavailable')
            with socket.create_connection(('127.0.0.1',control_port),timeout=4) as ctl, ctl.makefile('rwb') as f:
                def rpc(method,**params):
                    f.write(json.dumps(dict(jsonrpc='2.0',id=1,method=method,params=params)).encode()+b'\n')
                    f.flush()
                    response = json.loads(f.readline())
                    assert 'result' in response,response
                    return response['result']
                def click(x,y):
                    assert rpc('pointer',type='click',button='left',x=x,y=y)['ok']
                    time.sleep(.2)
                def shot(name):
                    time.sleep(.4)
                    image=base64.b64decode(rpc('screenshot')['data'])
                    assert image.startswith(b'\x89PNG\r\n\x1a\n')
                    (out/(name+'.png')).write_bytes(image)
                    return image
                shot('cold-start')
                srv=start()
                marker('feed recovered')
                shot('calendar-week')
                click(147,375); marker('group 2 true')
                shot('calendar-category-tags')
                click(537,531); marker('popup 2026-12-06 0')
                shot('calendar-empty-day'); click(905,94)
                click(537,211); marker('popup 2026-12-01 2')
                shot('calendar-repeat-tags'); click(905,94)
                click(537,391); marker('popup 2026-12-04 10')
                before=shot('calendar-popup')
                assert rpc('pointer',type='down',button='left',x=692,y=499)['ok']
                time.sleep(.09)
                for i in range(1,10):
                    assert rpc('pointer',type='move',button='left',x=692,y=499-212*i//9)['ok']
                    time.sleep(.05)
                assert rpc('pointer',type='up',button='left',x=692,y=287)['ok']
                assert shot('calendar-popup-scroll')!=before
                click(905,94)
                # Capture the README views before the live-edit checks alter the demo rows.
                for first,last in [('2026-12-07','2026-12-13'),('2026-12-14','2026-12-20'),
                                   ('2026-12-21','2026-12-27'),('2026-12-28','2027-01-03')]:
                    checkpoint=len(logs())
                    click(790,53); marker(f'synced {first} {last}',seconds=1.5,since=checkpoint)
                shot('calendar-cross-year')
                checkpoint=len(logs())
                click(864,53); marker('synced 2026-11-30 2026-12-06',seconds=1.5,since=checkpoint)
                click(951,53); marker('guide true'); shot('calendar-guide'); click(924,60)
                click(537,391)
                first = json.loads(run_cli('list','--from','2026-12-04','--to','2026-12-04'))[0]
                checkpoint=len(logs())
                exact_ten='这条标题刚好是十个字'
                long_title='请在放学回家以后仔细检查书包和餐盒并把明天需要带去学校的课本和作业提前整理好'
                assert len(exact_ten)==10 and 36<=len(long_title)<=40
                run_cli('update',str(first['id']),'--day','2026-12-04','--start','07:35','--title',exact_ten,'--category','home')
                trial=json.loads(run_cli('create','--day','2026-12-04','--start','08:00','--end','13:00',
                    '--title',long_title,'--repeat-label','这周'))['id']
                marker('synced 2026-11-30 2026-12-06',seconds=4.5,since=checkpoint)
                after=shot('updated-popup'); assert before!=after
                click(905,94)
                shot('calendar-title-limits')
                click(537,391); marker('popup 2026-12-04 11')
                checkpoint=len(logs())
                exact_fifteen='这条标题的字数刚刚好有十五个字'
                assert len(exact_fifteen)==15
                run_cli('update',str(trial),'--day','2026-12-04','--start','08:00','--end','13:00','--title',exact_fifteen)
                marker('synced 2026-11-30 2026-12-06',seconds=4.5,since=checkpoint)
                assert shot('calendar-shortened-popup')!=after
                click(905,94)
                # Cut to a different week: start that request before waiting for another poll.
                checkpoint=len(logs())
                click(790,53)
                marker('synced 2026-12-07 2026-12-13',seconds=1.5,since=checkpoint)
                marker('synced 2026-12-04 2026-12-04 11 11',since=checkpoint)
                # No taps until both ranges pick up live SQLite changes independently.
                dec7=len(json.loads(run_cli('list','--from','2026-12-07','--to','2026-12-07')))
                checkpoint=len(logs())
                run_cli('create','--day','2026-12-04','--start','08:15','--title','跨周浏览时的今日新增')
                run_cli('create','--day','2026-12-07','--start','08:20','--title','选中周的新增日程')
                marker(f'synced 2026-12-07 2026-12-13 {dec7+1} ',seconds=4.5,since=checkpoint)
                marker('synced 2026-12-04 2026-12-04 12 12',seconds=1.5,since=checkpoint)
                assert 'week 2026-11-30' not in logs()[checkpoint:]
                click(537,147); marker(f'popup 2026-12-07 {dec7+1} today 2026-12-04')
                click(905,94)
                checkpoint=len(logs())
                click(864,53); marker('synced 2026-11-30 2026-12-06',seconds=1.5,since=checkpoint)
                click(537,391); shot('before-outage')
                stop(srv)
                def outage_count():
                    assert sim.poll() is None
                    return logs().count('feed unavailable')>=2
                wait_until(outage_count,20)
                shot('cached-popup')
                # Reopening while disconnected must still show the 12 cached events.
                # Do not require byte-identical frames: the renderer can dither edge pixels.
                checkpoint=len(logs())
                click(905,94); click(537,391)
                marker('popup 2026-12-04 12',since=checkpoint)
                srv=start()
                def recovery_count():
                    return logs().count('feed recovered')>=2
                wait_until(recovery_count,10)
                with urllib.request.urlopen(f'http://127.0.0.1:{http_port}/api/v1/events?from=2026-12-04&to=2026-12-04',timeout=2) as r:
                    assert len(json.load(r)['events'])==12
                with sqlite3.connect((out/'calendar.db').as_uri()+'?mode=ro',uri=True) as conn:
                    assert conn.execute('PRAGMA integrity_check').fetchone()==('ok',)
                assert not list(out.glob('calendar_demo.db*'))
                print('PASS: group time boundaries, real HTTP, live DB changes, cross-year, cold start, cache and recovery')
        finally:
            stop(sim)
            stop(srv)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--simulator',type=Path,required=True)
    parser.add_argument('--out',type=Path,required=True)
    args=parser.parse_args()
    run(args.simulator.resolve(),args.out.resolve())
