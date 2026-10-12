from pathlib import Path
import json
import calendar as calendar_module
OUT=Path(__file__).parent
exec((OUT.parent/'seqra-ios-glass-2026-09-28/build_design.py').read_text().split('today();detail();')[0],globals())
OUT=Path(__file__).parent

def field(p,label,value,y,ic='folder',key=None,tint='ink',dot=None):
 r=frame(p,'Field / '+label,0,y,350,50)
 icon(r,ic,16,16,18,'secondary')
 text(r,label,46,0,93,13,'secondary',h=50)
 text(r,value,145,0,163,14,tint,500,50,'right')
 if dot:shape(r,'Selection indicator',178,22,6,6,dot,3)
 icon(r,'chevron',320,19,12,'muted')
 if key:target(r,key)
 return r

def editor(key='editor',dark=False,expanded=False):
 b=board(key,'编辑任务 · '+('更多选项展开'if expanded else'统一表单'),dark);status(b)
 shape(b,'Editor sheet / opaque warm surface',0,52,390,792,'paper',30)
 # Fixed opaque header prevents content bleeding beneath the title during scroll.
 h=frame(b,'Pinned header / no text bleed',0,58,390,64,'paper')
 ib(h,'close',14,10,None,'secondary');text(h,'编辑任务',66,10,235,18,weight=600,h=44)
 vp=frame(b,'Form viewport / scrolls under fixed header and footer',20,136,350,590)
 body=frame(vp,'Scrollable form / preserve fields',0,-246 if expanded else 0,350,764)
 text(body,'任务名称',2,0,340,12,'secondary',h=24)
 p=panel(body,'Title input',0,32,350,54,False,18)
 text(p,'完成新一轮界面设计',16,0,318,15,weight=500,h=54)
 p=panel(body,'Unified selection rows',0,106,350,250,False,20)
 pre='dark-'if dark else''
 for i,(label,val,ic,k,tint)in enumerate([
  ('空间','工作','folder',pre+'space','ink'),('分支','设计','branch',pre+'branch','ink'),
  ('截止日期','9月28日','calendar',pre+'editor-date','accentText'),('优先级','高','flag',pre+'priority','danger'),('状态','推进中','clock',pre+'status','accentText')]):
  field(p,label,val,i*50,ic,k,tint)
  if i<4:rule(p,46,(i+1)*50,288)
 text(body,'备注',2,378,342,12,'secondary',h=24)
 p=panel(body,'Notes input / body text regular',0,410,350,108,False,18)
 text(p,'先确定方向，再打磨细节。\n减少首屏字段，保留操作入口。\n重点完善卡片翻面与背景虚化。',16,13,318,14,'ink',h=82)
 r=frame(body,'Disclosure / more options',0,536,350,44)
 text(r,'更多选项',2,0,250,12,'secondary',500,44)
 path(r,'Chevron / '+('up'if expanded else'down'),'M6 15 L12 9 L18 15'if expanded else'M6 9 L12 15 L18 9',320,15,14,14,'muted')
 target(r,pre+'editor'if expanded else pre+'editor-more')
 if expanded:
  p=panel(body,'Advanced fields / same row treatment',0,592,350,150,False,20)
  field(p,'开始日期','9月16日',0,'calendar',pre+'editor-start-date','accentText');rule(p,46,50,288)
  field(p,'负责人','我',50,'user');rule(p,46,100,288)
  field(p,'卡片颜色','主题纸色',100,'settings',pre+'color')
  shape(p,'Paper color swatch',188,117,16,16,'paper',5)
 footer=frame(b,'Pinned save / safe area / same primary button',0,738,390,106,'paper')
 button(footer,'保存修改',20,8,350,True,None,h=48)
 shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

def picker(key,kind='date',dark=False,start=False):
 b=editor(key,dark);b['name']=f'{len(boards):02d} · '+('选择开始日期'if start else'选择截止日期') if kind=='date' else f'{len(boards):02d} · 选择优先级'
 boards[-1]['title']=b['name'].split(' · ',1)[1]
 shape(b,'Backdrop / dim and non interactive',0,0,390,844,'#141917'if dark else'#24231F',36,opacity=.32 if dark else .22)
 pre='dark-'if dark else''
 if kind=='date':
  p=panel(b,'Shared date sheet / same as Today and Cycle',8,300,374,528,False,30)
  shape(p,'Grip',166,10,42,4,'muted',2,opacity=.45)
  text(p,'选择日期',20,30,242,16,weight=600,h=44)
  target(text(p,'完成',292,30,60,14,'accentText',600,44,'center'),pre+'editor-more'if start else pre+'editor')
  text(p,'2026年9月',24,99,216,17,weight=600,h=36)
  ib(p,'back',264,95,None,'accentText');ib(p,'chevron',308,95,None,'accentText')
  for i,t in enumerate('日一二三四五六'):text(p,t,26+i*46,149,44,12,'secondary',h=30,align='center')
  for r,week in enumerate(calendar_module.Calendar(firstweekday=6).monthdayscalendar(2026,9)):
   for c,d in enumerate(week):
    if not d:continue
    q=frame(p,'Calendar day / '+str(d),26+c*46,190+r*44,42,42,'accent'if d==(16 if start else 28)else None,21)
    text(q,str(d),0,0,42,16,'white'if d==(16 if start else 28)else'ink',500 if d==(16 if start else 28)else 400,42,'center')
  target(text(p,'回到今天',24,463,326,14,'ink',500,44,'center'),pre+'editor-more'if start else pre+'editor')
 else:
  p=panel(b,'Shared option sheet / warm opaque surface',8,482,374,346,False,30)
  shape(p,'Grip',166,10,42,4,'muted',2,opacity=.45)
  text(p,'优先级',22,30,256,16,weight=600,h=44);ib(p,'close',312,30,pre+'editor')
  for i,(title,desc,tint)in enumerate([('高','优先处理','danger'),('中','正常安排','accentText'),('低','有空再做','secondary')]):
   q=frame(p,'Option / '+title,18,95+i*66,338,60,'soft'if i==0 else None,15);target(q,pre+'editor')
   icon(q,'flag',14,19,20,tint);text(q,title,48,6,236,14,'ink',500,24);text(q,desc,48,30,230,11,'secondary',h=22)
   if i==0:icon(q,'check',299,20,18,'accentText')
 shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

editor();editor('editor-more',expanded=True);picker('editor-date');picker('editor-start-date',start=True);picker('priority','priority')
editor('dark-editor',True);editor('dark-editor-more',True,True);picker('dark-editor-date',dark=True);picker('dark-editor-start-date',dark=True,start=True);picker('dark-priority','priority',True)
# Keep all field values; option sheets for space, branch, status and color use the same row rhythm.
palette=C
spec=frame(None,'00 · 编辑任务 / 本轮待确认',0,-280,2270,206,'paper',24)
text(spec,'Seqra iOS · 编辑任务统一样式',28,20,2100,24,weight=600,h=42)
for x,title,desc in [(28,'字段与文字','固定页头；13pt 标签 / 14pt 内容。\n轻量图标、统一行高、选择值右对齐。'),(585,'日期统一','开始、截止日期都使用同款不透明日历。\n样式以用户图 1 为准，保留安全区与滚动。'),(1142,'备注与保存','备注采用正文常规字重；按钮沿用陶橙。\n底部保存固定，正文在内部滚动。'),(1699,'交互与边界','展开更多选项保留开始日期、负责人、颜色。\n先确认稿件，本轮不修改 iOS 源码。')]:
 text(spec,title,x,83,515,15,weight=600,h=27);text(spec,desc,x,119,515,12,'secondary',h=65)
boards.insert(0,{'id':spec['id'],'key':'editor-spec','title':'修改说明'})
keys={b['key']:b['id']for b in boards}
for o in objects.values():
 if o.get('_target') in keys:o['interactions']=[{'eventType':'click','actionType':'navigate','destination':keys[o['_target']],'preserveScroll':False,'animation':{'animationType':'dissolve','duration':160,'easing':'ease-out'}}]
(OUT/'native-objects.json').write_text(json.dumps(objects,ensure_ascii=False))
(OUT/'boards.json').write_text(json.dumps(boards,ensure_ascii=False,indent=2))
print('editable boards:',len(boards),'objects:',len(objects))
