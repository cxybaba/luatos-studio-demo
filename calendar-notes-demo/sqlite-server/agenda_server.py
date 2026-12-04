#!/usr/bin/env python3
"""Computer-side calendar store, local admin CLI and read-only LAN endpoint."""
import argparse
import hmac
import json
import os
import re
import sqlite3
import sys
from contextlib import contextmanager
from datetime import date, datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

TITLE_MAX = 60
LABEL_MAX = 40
SCHEMA_VERSION = '2'
EVENTS_TABLE = f"""
CREATE TABLE IF NOT EXISTS {{table}} (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  day TEXT NOT NULL CHECK(day GLOB '20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(day,'+0 days') IS day),
  start_at TEXT NOT NULL CHECK(start_at GLOB '[0-2][0-9]:[0-5][0-9]' AND start_at<'24:00'),
  end_at TEXT CHECK(end_at IS NULL OR (end_at GLOB '[0-2][0-9]:[0-5][0-9]' AND end_at<'24:00' AND end_at>start_at)),
  title TEXT NOT NULL CHECK(length(trim(title))>=1 AND length(title)<={TITLE_MAX}),
  category TEXT NOT NULL CHECK(category IN ('home','learn','life')),
  repeat_label TEXT NOT NULL DEFAULT '' CHECK(length(repeat_label)<={LABEL_MAX}),
  title_en TEXT,
  repeat_en TEXT
);
"""
EVENTS_INDEX = 'CREATE INDEX IF NOT EXISTS agenda_by_day_time ON agenda_events(day,start_at,id)'
SCHEMA = ('CREATE TABLE IF NOT EXISTS agenda_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);'
          + EVENTS_TABLE.format(table='agenda_events') + EVENTS_INDEX + ';')
FIELDS = 'day,start_at,end_at,title,category,repeat_label,title_en,repeat_en'
INSERT = f'INSERT INTO agenda_events({FIELDS}) VALUES (?,?,?,?,?,?,?,?)'
LIMIT_PER_DAY = 32
MAX_BODY = 96 * 1024
EARLIEST, LATEST = date(2000, 1, 1), date(2099, 12, 31)
CATEGORIES = ('home', 'learn', 'life')


@contextmanager
def db_open(path, mode):
    db = sqlite3.connect(f'{path.resolve().as_uri()}?mode={mode}', uri=True, timeout=3)
    db.row_factory = sqlite3.Row
    try:
        with db:
            yield db
    finally:
        db.close()


def day_key(value):
    if not re.fullmatch(r'20[0-9]{2}-[0-9]{2}-[0-9]{2}', value):
        raise ValueError('date must be YYYY-MM-DD (2000–2099)')
    return date.fromisoformat(value)


def bounds(first, last):
    delta = (day_key(last) - day_key(first)).days
    if not 0 <= delta <= 6:
        raise ValueError('from/to must span 1–7 days inclusive')
    return first, last


def event_values(args):
    day_key(args.day)
    time_re = r'(?:[01][0-9]|2[0-3]):[0-5][0-9]'
    if not re.fullmatch(time_re, args.start) or (args.end is not None and
            (not re.fullmatch(time_re, args.end) or args.end <= args.start)):
        raise ValueError('use HH:MM with end later than start')
    for field, value, minimum, maximum in (('title', args.title, 1, TITLE_MAX),
                                           ('repeat label', args.repeat_label, 0, LABEL_MAX)):
        if len(value.strip()) < minimum or len(value) > maximum or re.search(r'[\x00-\x1f\x7f]', value):
            raise ValueError(f'{field} must be printable and {minimum}–{maximum} characters')
    return args.day, args.start, args.end, args.title, args.category, args.repeat_label, None, None


def samples(anchor):
    fixed = [
        (4, '12:20','12:50','午间散步','Lunch walk','life','',''),
        (9, '20:00','21:15','社区观星活动','Stargazing','life','',''),
        (13,'10:00',None,'烘焙体验课','Baking workshop','learn','',''),
        (16,'19:00',None,'家庭相册整理','Sort family albums','home','',''),
        (21,'17:45',None,'补充厨房用品','Restock kitchen','home','每月 21 日','Monthly on 21'),
        (27,'15:00',None,'公园骑行','Park cycling','life','',''),
    ]
    busy = [
        ('11:45',None,'取包裹','Pick up parcel','life','',''),
        ('12:10','12:45','洗衣机清洗餐布','Wash kitchen cloths','home','',''),
        ('11:00','11:20','听英语绘本','Listen to a story','learn','',''),
        ('10:40','10:55','整理书桌','Tidy the desk','home','',''),
        ('10:22',None,'给绿植补水','Water the plants','life','',''),
        ('19:00','19:20','记录阅读笔记','Write a reading note','learn','',''),
        ('18:10',None,'采购晚餐食材','Shop for dinner','home','',''),
    ]
    for offset in range(-35, 126):
        d = anchor + timedelta(days=offset)
        if not EARLIEST <= d <= LATEST:
            continue
        rows = [r[1:] for r in fixed if r[0] == d.day]
        w = d.isoweekday()
        if w <= 5: rows.append(('07:35',None,'检查书袋和餐盒','Check school bag','home','工作日','Weekdays'))
        if w in (2,4): rows.append(('18:40','19:30','游泳练习','Swim practice','learn','每周 二、四','Tue / Thu'))
        if w == 5: rows.append(('19:30','20:30','桌游时间','Board game night','home','每周 五','Every Fri'))
        if w == 6: rows.append(('09:30',None,'图书馆还书','Return books','learn','每周 六','Every Sat'))
        if w == 7 and (d.toordinal()-1)//7%2 == 0: rows.append(('16:00',None,'整理绿植','Tend to plants','life','每 2 周 日','Every other Sun'))
        if d.day in (4,9): rows.extend(busy)
        for start,end,title,en,category,rule,rule_en in sorted(rows, key=lambda r: r[0]):
            yield d.isoformat(),start,end,title,category,rule,en,rule_en


def schema_version(db):
    row = db.execute("SELECT value FROM agenda_meta WHERE key='schema_version'").fetchone()
    return row[0] if row else None


def check_schema(db):
    if schema_version(db) != SCHEMA_VERSION:
        raise ValueError('expected schema version 2; run migrate for an existing version-1 database')


def migrate_schema(db):
    """Widen the title constraint in the caller's transaction without renumbering events."""
    if not db.in_transaction:
        raise ValueError('migration requires a write transaction')
    version = schema_version(db)
    if version == SCHEMA_VERSION:
        return False
    if version != '1':
        raise ValueError('only schema version 1 can be migrated')
    attached = {tuple(row) for row in db.execute(
        "SELECT type,name FROM sqlite_master WHERE tbl_name='agenda_events' AND type IN ('index','trigger')")}
    if attached - {('index', 'agenda_by_day_time')}:
        raise ValueError('migration would remove a custom index or trigger')
    seq = db.execute("SELECT seq FROM sqlite_sequence WHERE name='agenda_events'").fetchone()
    db.execute(EVENTS_TABLE.replace('IF NOT EXISTS ', '').format(table='agenda_events_v2'))
    db.execute(f'INSERT INTO agenda_events_v2(id,{FIELDS}) SELECT id,{FIELDS} FROM agenda_events')
    db.execute('DROP TABLE agenda_events')
    db.execute('ALTER TABLE agenda_events_v2 RENAME TO agenda_events')
    db.execute(EVENTS_INDEX)
    if seq is not None:
        db.execute("DELETE FROM sqlite_sequence WHERE name='agenda_events'")
        db.execute("INSERT INTO sqlite_sequence(name,seq) VALUES ('agenda_events',?)", (seq[0],))
    db.execute("UPDATE agenda_meta SET value=? WHERE key='schema_version'", (SCHEMA_VERSION,))
    return True


def migrate(path):
    with db_open(path, 'rw') as db:
        db.execute('BEGIN IMMEDIATE')
        return migrate_schema(db)


def init(path, anchor):
    with db_open(path, 'rwc') as db:
        db.executescript(SCHEMA)
        db.execute('BEGIN IMMEDIATE')
        current = db.execute("SELECT value FROM agenda_meta WHERE key='schema_version'").fetchone()
        if current:
            check_schema(db)
            return 0
        if db.execute('SELECT 1 FROM agenda_events LIMIT 1').fetchone():
            raise ValueError('unversioned database contains existing data')
        rows = list(samples(anchor)) if anchor else []
        db.executemany(INSERT, rows)
        db.execute("INSERT INTO agenda_meta VALUES ('schema_version',?)", (SCHEMA_VERSION,))
        return len(rows)


def list_events(path, first, last):
    with db_open(path, 'ro') as db:
        rows = db.execute(f'SELECT id,{FIELDS} FROM agenda_events WHERE day BETWEEN ? AND ? '
                          'ORDER BY day,start_at,id LIMIT ?', (*bounds(first,last),7*LIMIT_PER_DAY+1)).fetchall()
    if len(rows) > 7*LIMIT_PER_DAY:
        raise ValueError('too many events for screen')
    return [{k: v for k, v in dict(row).items() if v is not None} for row in rows]


def admin(args):
    with db_open(args.db, 'rw') as db:
        check_schema(db)
        db.execute('BEGIN IMMEDIATE')
        if args.command == 'delete':
            if db.execute('DELETE FROM agenda_events WHERE id=?', (args.id,)).rowcount != 1:
                raise ValueError('event ID not found')
            return args.id
        v = event_values(args)
        existing_id = args.id if args.command == 'update' else 0
        count = db.execute('SELECT count(*) FROM agenda_events WHERE day=? AND id<>?', (v[0],existing_id)).fetchone()[0]
        if count >= LIMIT_PER_DAY:
            raise ValueError(f'limit: {LIMIT_PER_DAY} events per day')
        if args.command == 'create':
            return db.execute(INSERT, v).lastrowid
        sets = ','.join(field+'=?' for field in FIELDS.split(','))
        if db.execute(f'UPDATE agenda_events SET {sets} WHERE id=?', (*v,existing_id)).rowcount != 1:
            raise ValueError('event ID not found')
        return existing_id


def serve(path, bind, port, token):
    with db_open(path, 'ro') as db:
        check_schema(db)

    class Handler(BaseHTTPRequestHandler):
        def setup(self):
            self.request.settimeout(5)
            super().setup()

        def reply(self, code, payload, headers=()):
            body = json.dumps(payload, ensure_ascii=False, separators=(',',':')).encode()
            if len(body) > MAX_BODY:
                code, body = 503, b'{"error":"response too large"}'
            self.send_response(code)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Cache-Control', 'no-store')
            for key, value in headers:
                self.send_header(key, value)
            self.end_headers()
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError, TimeoutError):
                pass

        def do_GET(self):
            expected = ('Bearer '+token).encode()
            actual = self.headers.get('Authorization','').encode()
            if token and not hmac.compare_digest(actual, expected):
                return self.reply(401, {'error':'unauthorized'}, [('WWW-Authenticate','Bearer')])
            try:
                url = urlsplit(self.path)
                if url.path != '/api/v1/events':
                    return self.reply(404, {'error':'not found'})
                q = parse_qs(url.query, strict_parsing=True, keep_blank_values=True, max_num_fields=2)
                if set(q) != {'from','to'} or any(len(x)!=1 for x in q.values()):
                    raise ValueError('expected one from and one to date')
                first,last = bounds(q['from'][0],q['to'][0])
                events = list_events(path,first,last)
            except ValueError as e:
                return self.reply(400, {'error':str(e)})
            except sqlite3.Error:
                return self.reply(503, {'error':'database unavailable'})
            self.reply(200, {'from':first,'to':last,'events':events})

        def read_only(self):
            self.reply(405, {'error':'read only'}, [('Allow','GET')])

        do_POST = do_PUT = do_PATCH = do_DELETE = read_only

    with ThreadingHTTPServer((bind,port),Handler) as server:
        print(f'Listening on {bind}:{server.server_port} (read only)', flush=True)
        server.serve_forever()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default_db = Path(__file__).resolve().with_name('calendar.db')
    parser.add_argument('--db', type=Path, default=default_db,
                        help='calendar database (default: calendar.db next to this script)')
    sub = parser.add_subparsers(dest='command',required=True)
    p = sub.add_parser('init'); p.add_argument('--demo',action='store_true'); p.add_argument('--anchor',type=day_key)
    sub.add_parser('migrate',help='upgrade an existing version-1 database without reseeding')
    p = sub.add_parser('serve'); p.add_argument('--bind',default='127.0.0.1'); p.add_argument('--port',default=8765,type=int)
    p = sub.add_parser('list'); p.add_argument('--from',dest='first',required=True); p.add_argument('--to',dest='last',required=True)
    p = sub.add_parser('delete'); p.add_argument('id',type=int)
    for cmd in ('create','update'):
        p = sub.add_parser(cmd)
        if cmd == 'update': p.add_argument('id',type=int)
        for field in ('day','start','title'): p.add_argument('--'+field,required=True)
        p.add_argument('--end'); p.add_argument('--category',choices=CATEGORIES,default='life'); p.add_argument('--repeat-label',default='')
    args=parser.parse_args()
    try:
        if args.command == 'init':
            if args.anchor and not args.demo: raise ValueError('--anchor requires --demo')
            today = datetime.now(timezone(timedelta(hours=8))).date()
            print(f'{init(args.db,(args.anchor or today) if args.demo else None)} events inserted')
        elif args.command == 'migrate':
            print('migrated to schema 2' if migrate(args.db) else 'schema 2 already current')
        elif args.command == 'serve':
            token = os.environ.get('AGENDA_READ_TOKEN','')
            if token and not re.fullmatch(r'[A-Za-z0-9_~.\-+/=]{16,256}',token):
                raise ValueError('invalid AGENDA_READ_TOKEN')
            if args.bind != '127.0.0.1' and not token:
                raise ValueError('non-loopback binding requires AGENDA_READ_TOKEN')
            serve(args.db,args.bind,args.port,token)
        elif args.command == 'list':
            print(json.dumps(list_events(args.db,args.first,args.last),ensure_ascii=False))
        else:
            print(json.dumps({'id':admin(args)}))
    except (OSError,ValueError,sqlite3.Error) as e:
        parser.exit(1,f'{e}\n')
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
