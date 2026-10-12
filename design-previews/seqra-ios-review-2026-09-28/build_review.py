from pathlib import Path
import json,uuid,copy
import calendar as calendar_module
OUT=Path(__file__).parent
source=(OUT.parent/'seqra-ios-glass-2026-09-28/build_design.py').read_text()
exec(source.split('today();detail();')[0],globals())
OUT=Path(__file__).parent

def revised_mine(key='mine',dark=False):
 b=shell(key,'我的','mine',dark,action=None)
 p=panel(b,'Connection card / tap except sync opens management',20,124,350,108);target(p,'sync')
 icon(p,'desktop',16,35,27,'accentText')
 text(p,'已连接 Mac',55,16,153,14,weight=600,h=26)
 text(p,'待上传 137 项',55,44,155,11,'secondary',h=21)
 text(p,'上次同步 14:19',55,65,155,11,'secondary',h=21)
 button(p,'同步修改',221,32,82,True,'synced',h=44)
 ib(p,'chevron',306,32,'sync')
 p=panel(b,'Data group',20,260,350,171,False)
 for yy,t,ic in [(4,'数据','chart'),(58,'历史总结','clock'),(112,'回收站','bin')]:settingsrow(p,t,yy,ic)
 p=panel(b,'Preferences group',20,459,350,164,False)
 for yy,t,ic in [(1,'外观与动效','sun'),(55,'通知设置','bell'),(109,'总结模型','spark')]:settingsrow(p,t,yy,ic,key='mine'if dark else'dark-mine')
 text(b,'序格 Seqra',22,650,346,11,'muted',h=24,align='center')
 return b

def revised_date(key='date',dark=False,month=9):
 b=modalbase(key,'日期选择 · '+('六行月份'if month==8 else'完整弹层'),dark)
 rows=calendar_module.Calendar(firstweekday=6).monthdayscalendar(2026,month);h=308+len(rows)*44;top=828-h
 p=panel(b,'Date sheet / content height + safe insets',8,top,374,h,r=30)
 shape(p,'Sheet handle',166,10,42,4,'line',2)
 text(p,'选择日期',20,30,245,16,weight=600,h=36)
 button(p,'完成',292,26,64,key='mine',h=44)
 text(p,f'2026年{month}月',24,89,222,17,weight=600,h=36)
 ib(p,'back',264,85,'date-six');ib(p,'chevron',308,85,'date')
 cw=46
 for n,label in enumerate(['日','一','二','三','四','五','六']):text(p,label,26+n*cw,142,cw,12,'secondary',h=28,align='center')
 for r,week in enumerate(rows):
  for c,d in enumerate(week):
   if not d:continue
   q=frame(p,'Day / '+str(d),26+c*cw,180+r*44,44,42,'accent'if d==28 else None,14)
   text(q,str(d),0,0,44,16,'white'if d==28 else'ink',500 if d==28 else 400,42,'center')
 button(p,'回到今天',24,196+len(rows)*44,326,key='date',h=44)
 shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

revised_mine();revised_mine('dark-mine',True)
revised_date();revised_date('date-six',month=8);revised_date('dark-date',True)
for key,dark in [('detail',False),('dark-detail',True)]:
 b=detail(key,dark=dark)
 for o in list(objects.values()):
  if o.get('_text')=='≡':
   objects[o['parentId']]['shapes'].remove(o['id']);del objects[o['id']]
sync()
b=revised_mine('synced')
for o in objects.values():
 if o.get('frameId')==b['id']:pass
# A review-only spec board records interaction and adaptive-layout requirements.
palette=C
spec=frame(None,'00 · 本轮修改说明 / 确认后实施',0,-390,2270,300,'paper',24)
text(spec,'Seqra iOS · 实测修订稿',30,24,2100,25,weight=600,h=44)
for x,title,body in [(30,'01  子任务不再排序','移除拖动手柄、拖动手势和上下移动入口。\n沿用 Mac 同步顺序，保留勾选、开始和滚动。'),(590,'02  日历完整显示','标题位于抓手下方，保留顶部安全留白。\n按内容高度展示；六行月份、大字体时可展开或滚动。'),(1150,'03  连接卡片左右布局','左侧连接状态，右侧同步修改 + 进入箭头。\n仅同步按钮触发同步，其余整卡进入连接管理。'),(1710,'04  主题立即更新','页面、卡片、图标、标签和弹层一起更新。\n保留当前页面、输入和滚动位置，无需重新进入。')]:
 text(spec,title,x,98,520,16,weight=600,h=28);text(spec,body,x,145,510,13,'secondary',h=100)
boards.insert(0,{'id':spec['id'],'key':'review-spec','title':'本轮修改说明'})
# Existing page remains untouched. Review prototypes only target boards in this page.
keys={b['key']:b['id']for b in boards}
for o in objects.values():
 if o.get('_target')in keys:o['interactions']=[{'eventType':'click','actionType':'navigate','destination':keys[o['_target']],'preserveScroll':False,'animation':{'animationType':'dissolve','duration':160,'easing':'ease-out'}}]
# Correct the completed-sync preview without altering the main card.
def descendants(i):
 yield i
 for c in objects[i].get('shapes',[]):yield from descendants(c)
for i in descendants(keys['synced']):
 o=objects[i]
 if o.get('_text')in ['待上传 137 项','上次同步 14:19','同步修改']:
  value={'待上传 137 项':'所有修改已同步','上次同步 14:19':'上次同步 刚刚','同步修改':'已同步'}[o['_text']]
  o['_text']=value;o['name']=value
  for p in o['content']['children'][0]['children']:
   for r in p['children']:r['text']=value
(OUT/'native-objects.json').write_text(json.dumps(objects,ensure_ascii=False))
(OUT/'boards.json').write_text(json.dumps(boards,ensure_ascii=False,indent=2))
print('review boards',len(boards),'editable objects',len(objects))
