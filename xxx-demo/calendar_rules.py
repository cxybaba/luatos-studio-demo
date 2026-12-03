"""Calendar series stored separately from the existing timed/arrival reminders."""
import calendar
import re
from datetime import date, datetime

GROUPS = ('home', 'learn', 'life')
FREQ = ('once', 'daily', 'weekly', 'monthly', 'month-weekday', 'yearly')


def setup(conn):
    conn.execute('''CREATE TABLE IF NOT EXISTS calendar_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT, day TEXT NOT NULL, at TEXT NOT NULL,
        text TEXT NOT NULL, category TEXT NOT NULL, frequency TEXT NOT NULL,
        step INTEGER NOT NULL, weekdays TEXT NOT NULL, until_day TEXT NOT NULL,
        end_at TEXT NOT NULL DEFAULT '')''')
    def has_end():
        return any(row[1] == 'end_at' for row in conn.execute('PRAGMA table_info(calendar_events)'))
    if not has_end():
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            if not has_end():
                conn.execute("ALTER TABLE calendar_events ADD COLUMN end_at TEXT NOT NULL DEFAULT ''")


def month(value):
    if not re.fullmatch(r'20\d\d-(0[1-9]|1[0-2])', value or ''):
        raise ValueError('月份须为 2000–2099 范围的 YYYY-MM')
    return date.fromisoformat(value + '-01')


def save(conn, args):
    start = date.fromisoformat(args.day)
    month(start.isoformat()[:7])
    end = date.fromisoformat(args.until) if args.until else None
    if end and end < start:
        raise ValueError('结束日期不能早于开始日期')
    if not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d', args.time):
        raise ValueError('时间须为 HH:MM')
    end_at = getattr(args, 'end_at', None) or ''
    if end_at and (not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d', end_at) or end_at <= args.time):
        raise ValueError('结束时间需为同一天且晚于开始时间')
    text = args.text.strip()
    if not 1 <= len(text) <= 40 or any(not c.isprintable() for c in text):
        raise ValueError('事项须为 1–40 个可打印字符')
    if not 1 <= args.interval <= 52 or (args.repeat == 'once' and (args.interval != 1 or end)):
        raise ValueError('重复间隔须为 1–52；单次事项不使用间隔或结束日期')
    if args.weekdays:
        if args.repeat != 'weekly' or not re.fullmatch('[1-7](,[1-7])*', args.weekdays):
            raise ValueError('仅按周重复可选星期，使用 1–7 的逗号列表（周一为 1）')
        weekdays = ''.join(sorted(set(args.weekdays.split(','))))
    else:
        weekdays = str(start.isoweekday()) if args.repeat == 'weekly' else ''
    event = dict(day=start.isoformat(), at=args.time, end_at=end_at, text=text, category=args.category,
                 frequency=args.repeat, step=args.interval, weekdays=weekdays,
                 until_day=end.isoformat() if end else '')
    with conn:
        conn.execute('BEGIN IMMEDIATE')
        if args.id is None:
            if conn.execute('SELECT count(*) FROM calendar_events').fetchone()[0] >= 96:
                raise ValueError('最多保存 96 个日程系列')
            cur = conn.execute('''INSERT INTO calendar_events(day,at,text,category,frequency,step,weekdays,until_day,end_at)
                  VALUES(:day,:at,:text,:category,:frequency,:step,:weekdays,:until_day,:end_at)''', event)
            event['id'] = cur.lastrowid
        else:
            event['id'] = args.id
            if not conn.execute('''UPDATE calendar_events SET day=:day,at=:at,end_at=:end_at,text=:text,category=:category,
                frequency=:frequency,step=:step,weekdays=:weekdays,until_day=:until_day WHERE id=:id''', event).rowcount:
                raise ValueError('找不到该日程编号')
    return event


def occurs(row, target):
    start = date.fromisoformat(row['day'])
    if target < start or (row['until_day'] and target.isoformat() > row['until_day']):
        return False
    freq, step = row['frequency'], row['step']
    distance = (target - start).days
    if freq == 'once':
        return distance == 0
    if freq == 'daily':
        return distance % step == 0
    if freq == 'weekly':
        return (distance + start.weekday()) // 7 % step == 0 and str(target.isoweekday()) in row['weekdays']
    if freq == 'yearly':
        return (target.year - start.year) % step == 0 and (target.month, target.day) == (start.month, start.day)
    months = (target.year - start.year) * 12 + target.month - start.month
    if freq == 'month-weekday':
        return months % step == 0 and target.weekday() == start.weekday() and (target.day - 1)//7 == (start.day - 1)//7
    return freq == 'monthly' and months % step == 0 and target.day == start.day


def repeat_label(row):
    freq, step = row['frequency'], row['step']
    if freq == 'once':
        return ''
    if freq == 'weekly':
        label = '每周' if step == 1 else f'每 {step} 周'
        return label + ' ' + '、'.join('一二三四五六日'[int(w)-1] for w in row['weekdays'])
    unit = {'daily':'天', 'monthly':'月', 'month-weekday':'月', 'yearly':'年'}[freq]
    label = '每' + (unit if step == 1 else f' {step} {unit}')
    start = date.fromisoformat(row['day'])
    if freq == 'monthly':
        label += f' {start.day} 日'
    elif freq == 'month-weekday':
        label += f' 第 {(start.day-1)//7+1} 个周' + '一二三四五六日'[start.weekday()]
    return label


def feed(conn, first, now):
    key = first.isoformat()[:7]
    last = first.replace(day=calendar.monthrange(first.year, first.month)[1])
    with conn:
        conn.execute('BEGIN')
        events = conn.execute('''SELECT * FROM calendar_events WHERE day<=? AND (until_day='' OR until_day>=?)''',
                              (last.isoformat(), first.isoformat())).fetchall()
        notes = conn.execute('SELECT * FROM notes WHERE day BETWEEN ? AND ? AND done=0',
                             (first.isoformat(), last.isoformat())).fetchall()
        arrivals = dict(conn.execute('SELECT day,at FROM arrival WHERE day BETWEEN ? AND ?',
                                     (first.isoformat(), last.isoformat())).fetchall())
    result = {}
    for n in range(1, last.day+1):
        day = first.replace(day=n)
        items = [dict(id=e['id'], text=e['text'], at=e['at'], end_at=e['end_at'], category=e['category'], rule=repeat_label(e))
                 for e in events if occurs(e, day)]
        result[day.isoformat()] = items
    for row in notes:
        day = row['day']
        stamp = arrivals.get(day) if row['kind'] == 'arrival' else row['due']
        at = datetime.fromtimestamp(stamp, now.tzinfo).strftime('%H:%M') if stamp else ''
        result[day].append(dict(id=-row['id'], text=row['text'], at=at, category='home', rule='到家提醒' if row['kind']=='arrival' else ''))
    for items in result.values():
        items.sort(key=lambda e: (e['at'] or '99:99', e['id']))
    return dict(month=key, days=result)
