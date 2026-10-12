from pathlib import Path
import json,uuid,re,html,copy
OUT=Path(__file__).parent
ROOT='00000000-0000-0000-0000-000000000000'
uid=lambda:str(uuid.uuid4())
C={'paper':'#FBF7F2','card':'#F6F1EA','ink':'#282725','secondary':'#676660','muted':'#79756E','accent':'#D9794F','accentText':'#9E4B2E','soft':'#F6E5DA','sidebar':'#F1EBE3','line':'#EAE4DC','green':'#2F6659','purple':'#725D78','blue':'#3E6F85','danger':'#923E30','white':'#FFFFFF'}
D={'paper':'#171D1F','card':'#20282A','ink':'#F2F3F7','secondary':'#B6BEC1','muted':'#A4AFB3','accent':'#739AAA','accentText':'#A0C7D6','soft':'#2C3C42','sidebar':'#232D30','line':'#343F43','green':'#67C9A8','purple':'#B8A5C4','blue':'#82B7CC','danger':'#ED9280','white':'#FFFFFF'}
objects={ROOT:{'id':ROOT,'type':'frame','name':'Root','shapes':[]}};boards=[];palette=C

def col(c):return palette.get(c,c)
def shape(p,name,x,y,w,h,fill=None,r=0,typ='rect',opacity=1):
 x+=(p or {}).get('x',0); y+=(p or {}).get('y',0);i=uid();pa=p['id']if p else ROOT
 s={'id':i,'type':typ,'name':name,'x':x,'y':y,'width':w,'height':h,'rotation':0,'selrect':{'x':x,'y':y,'width':w,'height':h,'x1':x,'y1':y,'x2':x+w,'y2':y+h},'points':[{'x':x,'y':y},{'x':x+w,'y':y},{'x':x+w,'y':y+h},{'x':x,'y':y+h}],'transform':{'a':1,'b':0,'c':0,'d':1,'e':0,'f':0},'transformInverse':{'a':1,'b':0,'c':0,'d':1,'e':0,'f':0},'parentId':pa,'frameId':pa if p is None or p['type']=='frame' else p['frameId'],'fills':[{'fillColor':col(fill),'fillOpacity':opacity}]if fill else [],'strokes':[],'r1':r,'r2':r,'r3':r,'r4':r,'proportion':w/max(h,.001),'proportionLock':False}
 if typ=='frame':s.update(shapes=[],showContent=False,hideInViewer=False)
 objects[i]=s;objects[pa].setdefault('shapes',[]).append(i);return s

def frame(p,name,x,y,w,h,fill=None,r=0,opacity=1):return shape(p,name,x,y,w,h,fill,r,'frame',opacity)
def text(p,txt,x,y,w,size=14,c='ink',weight=400,h=24,align='left'):
 s=shape(p,txt[:38],x,y,w,h,typ='text'); attrs={'fontFamily':'Noto Sans SC','fontId':'gfont-noto-sans-sc','fontSize':str(size),'fontWeight':str(weight),'fontVariantId':'regular'if weight==400 else str(weight),'fontStyle':'normal','lineHeight':str(1.55),'textAlign':align,'textDecoration':'none','textTransform':'none','letterSpacing':'0','fills':[{'fillColor':col(c),'fillOpacity':1}]}
 s['content']={'type':'root','verticalAlign':'top'if '\n'in txt else 'center','children':[{'type':'paragraph-set','children':[{**attrs,'type':'paragraph','children':[{**attrs,'text':line or ' '}]}for line in txt.split('\n')]}]};s['growType']='fixed';s['_text']=txt;s['_font']=size;s['_weight']=weight;s['_color']=col(c);s['_align']=align;return s

def path(p,name,d,x,y,w=20,h=20,c='secondary',sw=1.5):
 s=shape(p,name,x,y,w,h,typ='path');nums=[0]
 # All icon paths below use absolute M/L/C commands.
 def trans(m):
  axis=nums[0]%2; nums[0]+=1
  return str(round(float(m[0])*(w if axis==0 else h)/24+(s['x']if axis==0 else s['y']),4))
 s['content']=re.sub(r'-?\d+(?:\.\d+)?',trans,d);s['svgAttrs']={'fill':'none','strokeLinejoin':'round','strokeLinecap':'round'}
 s['strokes']=[{'strokeColor':col(c),'strokeOpacity':1,'strokeWidth':sw,'strokeCapStart':'round','strokeCapEnd':'round'}];return s
IC={
'plus':'M12 4 L12 20 M4 12 L20 12','chevron':'M9 5 L16 12 L9 19','back':'M15 5 L8 12 L15 19',
'close':'M6 6 L18 18 M18 6 L6 18','check':'M5 12 L10 17 L19 7','menu':'M5 6 L19 6 M5 12 L19 12 M5 18 L19 18',
'sun':'M12 8 C17 8 17 16 12 16 C7 16 7 8 12 8 M12 2 L12 4 M12 20 L12 22 M2 12 L4 12 M20 12 L22 12 M5 5 L6 6 M18 18 L19 19 M5 19 L6 18 M18 6 L19 5',
'calendar':'M6 5 L18 5 C20 5 21 6 21 8 L21 19 C21 21 20 22 18 22 L6 22 C4 22 3 21 3 19 L3 8 C3 6 4 5 6 5 M3 10 L21 10 M8 2 L8 7 M16 2 L16 7',
'list':'M3 6 L5 8 L8 4 M11 6 L21 6 M3 13 L5 15 L8 11 M11 13 L21 13 M3 20 L5 22 L8 18 M11 20 L21 20',
'folder':'M3 5 L9 5 L12 8 L21 8 L21 20 L3 20 Z',
'user':'M12 3 C17 3 17 11 12 11 C7 11 7 3 12 3 M4 21 L4 18 C4 12 20 12 20 18 L20 21',
'search':'M10 3 C19 3 19 17 10 17 C1 17 1 3 10 3 M15 15 L21 21',
'flag':'M5 22 L5 3 M5 3 C10 0 14 8 20 4 L20 14 C14 18 10 10 5 13',
'flip':'M4 9 C7 1 18 1 21 9 M21 9 L21 3 M21 9 L15 9 M20 15 C17 23 6 23 3 15 M3 15 L3 21 M3 15 L9 15',
'chart':'M4 3 L4 21 L22 21 M9 16 L9 10 M14 16 L14 5 M19 16 L19 8',
'settings':'M4 6 L20 6 M4 12 L20 12 M4 18 L20 18 M9 3 L9 9 M16 9 L16 15 M10 15 L10 21',
'edit':'M4 20 L5 14 L16 3 L21 8 L10 19 Z M13 6 L18 11',
'wifi':'M2 7 C7 2 17 2 22 7 M5 11 C9 7 15 7 19 11 M9 15 C11 13 13 13 15 15 M12 19 L12 20',
'desktop':'M3 3 L21 3 L21 17 L3 17 Z M12 17 L12 22 M7 22 L17 22',
'qr':'M3 3 L10 3 L10 10 L3 10 Z M14 3 L21 3 L21 10 L14 10 Z M3 14 L10 14 L10 21 L3 21 Z M14 14 L17 14 L17 17 L21 17 L21 21 M14 18 L14 21',
'filter':'M3 5 L21 5 M6 12 L18 12 M10 19 L14 19',
'bell':'M6 16 L6 10 C6 2 18 2 18 10 L18 16 L21 19 L3 19 Z M10 22 L14 22',
'bin':'M3 6 L21 6 M8 6 L8 3 L16 3 L16 6 M6 6 L7 22 L17 22 L18 6 M10 10 L10 18 M14 10 L14 18',
'spark':'M12 2 L15 9 L22 12 L15 15 L12 22 L9 15 L2 12 L9 9 Z',
'clock':'M12 2 C25 2 25 22 12 22 C-1 22 -1 2 12 2 M12 6 L12 12 L16 15',
'lock':'M5 10 L19 10 L19 22 L5 22 Z M8 10 L8 6 C8 0 16 0 16 6 L16 10',
'branch':'M5 3 L5 21 M5 13 C17 13 18 13 18 4 M2 3 L8 3 M2 21 L8 21 M15 4 L21 4',
'arrowdown':'M12 3 L12 20 M6 14 L12 20 L18 14',
'arrowup':'M12 21 L12 4 M6 10 L12 4 L18 10',
}
def icon(p,name,x,y,size=20,c='secondary'):return path(p,'Icon / '+name,IC.get(name,IC['plus']),x,y,size,size,c)
def target(s,key):s['_target']=key;return s
def button(p,label,x,y,w=108,primary=False,key=None,ic=None,h=44):
 b=frame(p,'Button / '+label,x,y,w,h,'accent'if primary else'card',13)
 if primary:b['shadow']=[{'id':uid(),'style':'drop-shadow','offsetX':0,'offsetY':3,'blur':8,'spread':0,'color':{'color':col('accent'),'opacity':.18},'hidden':False}]
 if ic:icon(b,ic,12,(h-16)/2,16,'white'if primary else'accentText')
 text(b,label,28 if ic else 0,0,w-(36 if ic else 0),13,'white'if primary else'accentText',500,h,'center')
 if key:target(b,key)
 return b

def ib(p,name,x,y,key=None,c='secondary',fill=None):
 b=frame(p,'Action / '+name,x,y,44,44,fill,13);icon(b,name,12,12,20,c)
 if key:target(b,key)
 return b

def panel(p,name,x,y,w,h,shadow=True,r=22):
 b=frame(p,name,x,y,w,h,'card',r)
 if shadow:b['shadow']=[{'id':uid(),'style':'drop-shadow','offsetX':0,'offsetY':6,'blur':22,'spread':0,'color':{'color':'#493D32'if palette==C else'#000000','opacity':.045 if palette==C else .18},'hidden':False}]
 return b

def pill(p,label,x,y,w=66,c='accentText',fill='soft'):
 b=frame(p,'Status / '+label,x,y,w,24,fill,12);shape(b,'Status dot',9,9,6,6,c,3);text(b,label,20,0,w-24,11,c,500,24);return b

def rule(p,x,y,w):return shape(p,'Divider',x,y,w,1,'line',opacity=.7)
def progress(p,x,y,w,f=.4):shape(p,'Progress track',x,y,w,3,'line',2);shape(p,'Progress value',x,y,w*f,3,'accent',2)
def check(p,x,y,done=False):
 s=shape(p,'Completed'if done else'Incomplete',x,y,19,19,'accent'if done else None,9.5)
 if not done:s['strokes']=[{'strokeColor':col('secondary'),'strokeWidth':1.3,'strokeOpacity':1}]
 else:icon(p,'check',x+2,y+2,15,'white')
 return s

def board(key,title,dark=False):
 global palette
 palette=D if dark else C;n=len(boards);b=frame(None,f'{n+1:02d} · {title}',(n%5)*470,(n//5)*940,390,844,'paper',36)
 b['_key']=key;boards.append({'id':b['id'],'key':key,'title':title,'dark':dark})
 return b

def status(b):
 text(b,'9:41',28,8,54,14,weight=600,h=30)
 for i in range(4):shape(b,'Signal',287+i*4,26-i*2,2.7,4+i*2,'ink',.8)
 icon(b,'wifi',310,14,17,'ink');s=shape(b,'Battery',338,19,24,11,None,3);s['strokes']=[{'strokeColor':col('ink'),'strokeOpacity':.55,'strokeWidth':1}];shape(b,'Battery charge',341,22,17,5,'ink',1);shape(b,'Battery tip',363,22,2,5,'ink',1)

def header(b,title,back=None,action='plus',key='create'):
 if back:ib(b,'back',10,56,back);text(b,title,56,56,232,20,weight=600,h=44)
 else:text(b,title,22,56,220,23,weight=600,h=44)
 if action:ib(b,action,324,56,key,'accentText','soft'if action=='plus'else None)

def tabbar(b,active='today'):
 z=frame(b,'Navigation / frosted bar',16,750,358,64,'sidebar',25,opacity=.94)
 z['shadow']=[{'id':uid(),'style':'drop-shadow','offsetX':0,'offsetY':5,'blur':24,'spread':0,'color':{'color':'#493D32','opacity':.1},'hidden':False}]
 for i,(label,ic,k)in enumerate([('今日','sun','today'),('周期','calendar','cycle'),('任务','list','tasks'),('空间','folder','spaces'),('我的','user','mine')]):
  q=frame(z,'Tab / '+label,5+i*69.6,5,69.6,54,'soft'if active==k else None,19);target(q,k);icon(q,ic,25,7,19,'accentText'if active==k else'secondary');text(q,label,0,30,69.6,10.5,'accentText'if active==k else'secondary',500,19,'center')
 shape(b,'Home indicator',130,830,130,4,'ink',2)

def shell(key,title,active='today',dark=False,back=None,action='plus',actionkey='create'):
 b=board(key,title,dark);status(b);header(b,title,back,action,actionkey);tabbar(b,active);return b

def date_navigation(p,label,x,y,w=354,key='date',size=12):
 z=frame(p,'Date selector / Mac shared style',x,y,w,44)
 for is_next in [False,True]:
  a=frame(z,'Date / '+('next' if is_next else 'previous'),w-44 if is_next else 0,0,44,44)
  shape(a,'Arrow surface',9,9,26,26,'card',13,opacity=.68)
  icon(a,'chevron' if is_next else 'back',16,16,12,'secondary')
  target(a,key)
 q=frame(z,'Date / calendar picker',44,0,w-88,44);target(q,key)
 import unicodedata
 measured_widths={'9月28日 · 周一 · 农历八月十八': 175.3438, '9月28日 — 10月4日': 115.3438, '2026年9月': 63.0781, '2026年 · 第三季度': 113.5156}
 label_width=measured_widths.get(label,sum(1 if unicodedata.east_asian_width(c)in ['W','F']else .55 for c in label)*size)
 group_width=label_width+22;left=(w-88-group_width)/2
 icon(q,'calendar',left,15,14,'accentText')
 text(q,label,left+22,1,label_width+2,size,'accentText',500,44)
 return z

def datebar(b,y=110):
 return date_navigation(b,'9月28日 · 周一 · 农历八月十八',18,y)

def focus(p,title,y,note,steps=None,state='推进中',date='9月28日',branch='设计',key='detail'):
 b=panel(p,'Task front / '+title,20,y,350,174 if steps else 148);target(b,key)
 pill(b,state,18,16,66,'accentText'if state=='推进中'else'secondary','soft'if state=='推进中'else'line');[shape(b,'More dot',304+j*6,24,2.5,2.5,'secondary',1.25)for j in range(3)]
 text(b,title,18,53,278,16,weight=600,h=26)
 if not steps:check(b,309,56)
 text(b,note,18,81,310,12,'secondary',h=22)
 if steps:progress(b,18,120,218,steps[0]/steps[1]);text(b,f'{steps[0]} / {steps[1]}',262,109,68,11,'secondary',h=24,align='right')
 yy=142 if steps else 116;icon(b,'folder',18,yy+1,14);text(b,'工作 / '+branch,40,yy-5,146,11,'secondary',h=24);icon(b,'calendar',224,yy+1,14);text(b,date,244,yy-5,88,11,'secondary',h=24)
 return b

def row(p,title,y,meta='工作 / 设计',date='今天',done=False,key='detail',x=20,w=350):
 b=frame(p,'Task row / '+title,x,y,w,64);target(b,key);check(b,4,18,done);text(b,title,36,6,w-45,14,weight=500,h=26);text(b,meta,36,33,w-105,11,'secondary',h=22);text(b,date,w-71,33,67,11,'accentText'if date=='今天'else'secondary',h=22,align='right');return b

def today(key='today',dark=False):
 b=shell(key,'今日',dark=dark);datebar(b);text(b,'今日重点',22,173,100,14,weight=600);text(b,'2 项',92,173,50,11,'secondary')
 focus(b,'完成新一轮界面设计',211,'先确定方向，再打磨细节。',(2,8));focus(b,'准备下周计划',403,'确认重点与时间安排。',state='待开始',date='9月29日',branch='规划')
 text(b,'接下来',22,581,120,14,weight=600);target(text(b,'查看全部  ›',268,575,100,12,'secondary',h=40,align='right'),'tasks');row(b,'整理参考资料',615,date='9月30日');row(b,'确认沟通提纲',679)
 return b

def segment(p,labels,sel,x,y,w,keys=None):
 z=frame(p,'Segmented control',x,y,w,40,'sidebar',13);cw=(w-8)/len(labels)
 for i,label in enumerate(labels):
  q=frame(z,label,4+i*cw,4,cw,32,'card'if i==sel else None,10);text(q,label,0,0,cw,12,'ink'if i==sel else'secondary',500,32,'center')
  if keys:target(q,keys[i])
 return z

def modalbase(key,title,dark=False):
 b=today(key,dark);b['name']=f'{len(boards):02d} · '+title;boards[-1]['title']=title
 bg=frame(b,'Background / blurred and inert',0,0,390,844)
 kids=b['shapes'][:-1];bg['shapes']=kids;b['shapes']=[bg['id']]
 for k in kids:objects[k]['parentId']=bg['id'];objects[k]['frameId']=bg['id']
 bg['blur']={'id':uid(),'type':'layer-blur','value':24,'hidden':False};bg['blocked']=True
 shape(b,'Paper scrim',0,0,390,844,'paper',36,opacity=.65)
 status(b);shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

def detail(key='detail',note=False,dark=False):
 b=modalbase(key,'任务详情 · '+('备注'if note else'子任务'),dark);p=panel(b,'Task back / centered',16,147,358,550,r=26)
 p['shadow'][0].update(blur=34,offsetY=14,color={'color':'#000000','opacity':.19})
 pill(p,'推进中',22,21);ib(p,'flip',294,10,'today','accentText');text(p,'完成新一轮界面设计',22,66,314,18,weight=600,h=28)
 icon(p,'folder',22,114,15);text(p,'工作 / 设计',46,106,220,12,'secondary',h=30)
 icon(p,'calendar',22,145,15);text(p,'9月28日截止',46,137,154,12,'secondary',h=30);icon(p,'flag',216,145,15,'accentText');text(p,'高优先级',240,137,100,12,'accentText',h=30)
 rule(p,22,183,314);segment(p,['子任务  2/8','备注'],1 if note else 0,22,199,314,['detail','note'])
 if note:
  text(p,'先确定方向，再打磨细节。\n\n减少首屏字段，保留操作入口。\n重点扩展卡片翻面与背景虚化。\n\n详情统一在窗口中心展开，长内容\n在卡片内部滚动。',24,263,304,14,'ink',h=184)
  target(text(p,'编辑备注',24,438,170,12,'accentText',h=36),'edit-note')
 else:
  for i,label in enumerate(['确定配色与材质','整理交互方向','确认界面预览','补充交互细节']):
   y=260+i*48;check(p,24,y+9,i<2);text(p,label,57,y,236,14,'secondary'if i<2 else'ink',h=36);text(p,'≡',300,y,30,16,'muted',h=36)
  text(p,'向上滑动查看其余 4 项',24,450,285,11,'muted',h=24)
 rule(p,22,482,314);button(p,'编辑任务',22,496,142,key='edit');button(p,'标记完成',180,496,156,True,'completed')
 return b

def cycle(key='cycle',month=False):
 b=shell(key,'周期','cycle');segment(b,['本周','本月','本季度'],1 if month else 0,20,117,350,['cycle','month','quarter'])
 date_navigation(b,'2026年9月'if month else'9月28日 — 10月4日',18,169,key='month'if month else'cycle',size=13)
 if month:
  calendar(b,20,225,350);text(b,'9月28日 · 2 项安排',22,566,320,14,weight=600);row(b,'完成新一轮界面设计',603);row(b,'确认沟通提纲',667)
 else:
  for i,(d,n)in enumerate([('一','28'),('二','29'),('三','30'),('四','1'),('五','2'),('六','3'),('日','4')]):
   q=frame(b,'Week day / '+n,20+i*50,228,44,66,'soft'if i==0 else None,15);text(q,d,0,4,44,11,'secondary',h=21,align='center');text(q,n,0,27,44,16,'accentText'if i==0 else'ink',500,28,'center')
  text(b,'周一 · 今天',22,326,330,14,weight=600);row(b,'完成新一轮界面设计',364);row(b,'确认沟通提纲',430)
  text(b,'周二 · 9月29日',22,525,330,14,weight=600);row(b,'准备下周计划',563,meta='工作 / 规划',date='9月29日');row(b,'归档本周文件',629,meta='生活',date='9月29日')
 return b

def calendar(p,x,y,w):
 z=panel(p,'Calendar',x,y,w,316,False,20);cw=(w-20)/7
 for i,t in enumerate(['日','一','二','三','四','五','六']):text(z,t,10+i*cw,10,cw,11,'secondary',h=28,align='center')
 for i in range(35):
  day=i-1;label=str(day)if 1<=day<=30 else str(day+31 if day<1 else day-30);xx=10+(i%7)*cw;yy=44+(i//7)*45
  q=frame(z,'Day / '+label,xx,yy,cw,42,'accent'if day==28 else None,13);text(q,label,0,0,cw,14,'white'if day==28 else'ink'if 1<=day<=30 else'muted',500 if day==28 else 400,42,'center');target(q,'today')
 rule(z,14,275,w-28);target(text(z,'今天',18,276,100,12,'accentText',500,40),'today')
 return z

def tasks():
 b=shell('tasks','任务','tasks',action='plus');z=frame(b,'Search',20,117,296,42,'card',13);icon(z,'search',13,13,17);text(z,'搜索任务…',40,0,220,13,'muted',h=42);target(z,'search');ib(b,'filter',324,116,'filter')
 segment(b,['全部','进行中','待开始','已完成'],0,20,177,350,['tasks','filter','filter','completed']);text(b,'今天',22,247,320,14,weight=600);row(b,'完成新一轮界面设计',279);row(b,'确认沟通提纲',345)
 text(b,'接下来',22,435,320,14,weight=600);row(b,'准备下周计划',468,'工作 / 规划','9月29日');row(b,'整理参考资料',534,date='9月30日');row(b,'整理下周素材',600,date='9月30日');target(text(b,'已完成  12  ›',23,680,320,13,'secondary',h=40),'completed');return b

def spaces():
 b=shell('spaces','我的空间','spaces',actionkey='create-space');text(b,'把相关的任务放在一起',22,117,340,13,'secondary',h=28)
 for i,(title,ic,cc,meta,desc)in enumerate([('工作','folder','#A87A35','2 个分支 · 5 项任务','设计、协作与日常推进'),('生活','folder','#725D78','1 个分支 · 1 项任务','给生活留一点从容')]):
  p=panel(b,'Space / '+title,20,173+i*204,350,180);target(p,'canvas');q=frame(p,'Space icon',20,20,42,42,'sidebar',13);icon(q,ic,11,11,20,cc);text(p,title,76,17,228,17,weight=600,h=28);text(p,meta,76,45,228,11,'secondary');text(p,desc,20,82,310,13,'secondary');progress(p,20,125,310,.4 if i==0 else .15);text(p,'2 进行中  ·  2 已完成  ·  1 待开始'if i==0 else'1 待开始',20,140,310,11,'secondary')
 target(text(b,'暂不分类   3 项  ›',23,609,345,13,'secondary',h=48),'tasks');return b

def canvas(listmode=False):
 b=shell('space-list'if listmode else'canvas','工作','spaces',back='spaces',action='menu',actionkey='branch');segment(b,['画布视图','列表视图'],1 if listmode else 0,20,119,350,['canvas','space-list'])
 p=panel(b,'Space root',20,185,350,117,False,18);icon(p,'folder',18,18,26,'#A87A35');text(p,'工作',58,12,250,16,weight=600,h=30);text(p,'设计、协作与日常推进',18,52,314,12,'secondary');progress(p,18,88,314,.4)
 if listmode:
  text(b,'01   设计',22,333,330,14,'#A87A35',600);row(b,'完成新一轮界面设计',371);row(b,'整理参考资料',437,date='9月30日');row(b,'确认沟通提纲',503)
  text(b,'02   规划',22,603,330,14,'purple',600);row(b,'准备下周计划',641,'工作 / 规划','9月29日')
 else:
  path(b,'Canvas connector','M12 0 L12 24',184,304,24,32,'line',1.5)
  p=frame(b,'Branch column / horizontal paging',20,337,286,352)
  q=panel(p,'Branch / Design',0,0,286,58,False,14);q['fills'][0]['fillColor']='#F3EDE3';text(q,'01',16,4,30,13,'#A87A35',600,30);text(q,'设计',52,4,168,14,weight=600,h=30);text(q,'2/4 完成',16,30,150,11,'secondary',h=23);target(q,'branch')
  for i,(t,status_)in enumerate([('完成新一轮界面设计','推进中'),('整理参考资料','待开始'),('确认沟通提纲','待开始')]):
   q=panel(p,'Canvas task / '+t,0,70+i*77,286,65,True,13);target(q,'detail');text(q,t,14,8,256,14,weight=500);text(q,status_,14,35,170,11,'accentText'if i==0 else'secondary');text(q,'今天'if i!=1 else'9月30日',198,35,73,11,'secondary',align='right')
  button(p,'添加任务',0,310,286,key='create',ic='plus',h=40)
  q=panel(b,'Next branch / peek',320,337,286,58,False,14);q['fills'][0]['fillColor']='#EFEAF0';text(q,'02   规划',14,4,230,14,'purple',600,30);text(q,'0/1 完成',14,30,200,11,'secondary',h=23)
  text(b,'设计   1 / 2',22,705,180,11,'secondary');text(b,'左右滑动切换分支',179,705,189,11,'muted',align='right')
 return b

def settingsrow(p,label,y,ic='settings',sub=None,key=None,value=None):
 h=68 if sub else 54;b=frame(p,label,0,y,p['width'],h);icon(b,ic,17,17,19);text(b,label,50,9 if sub else 0,p['width']-91,14,weight=500,h=28 if sub else h)
 if sub:text(b,sub,50,36,p['width']-73,11,'secondary',h=22)
 if value:text(b,value,p['width']-123,0,93,12,'secondary',h=h,align='right')
 else:icon(b,'chevron',p['width']-30,(h-14)/2,14,'muted')
 if key:target(b,key)
 return b

def mine():
 b=shell('mine','我的','mine',action='settings',actionkey='appearance');p=panel(b,'Connection summary',20,124,350,168)
 q=frame(p,'Desktop icon',18,19,42,42,'soft',13);icon(q,'desktop',11,11,20,'accentText');text(p,'已连接 Mac',76,16,244,15,weight=600,h=28);text(p,'上次同步 09:38 · 2 项待上传',76,45,244,11,'secondary');button(p,'同步修改',18,99,151,True,'sync');button(p,'连接管理',181,99,151,key='sync')
 p=panel(b,'Data group',20,320,350,171,False);settingsrow(p,'数据',4,'chart',key='data');settingsrow(p,'历史总结',58,'clock',key='history');settingsrow(p,'回收站',112,'bin',key='trash')
 p=panel(b,'Preferences group',20,519,350,164,False);settingsrow(p,'外观与动效',1,'sun',key='appearance',value='米纸');settingsrow(p,'通知设置',55,'bell',key='notifications');settingsrow(p,'总结模型',109,'spark',key='model')
 text(b,'序格 Seqra',22,709,346,11,'muted',h=24,align='center');return b

def data():
 b=shell('data','数据','mine',back='mine',action=None);segment(b,['本周','本月','本季度'],1,20,117,350,['data','data','data']);date_navigation(b,'2026年9月',18,172,key='data',size=13)
 p=panel(b,'Monthly overview',20,234,350,198);text(p,'本月推进',20,18,300,14,weight=600)
 for i,(value,label)in enumerate([('18','已完成'),('6','进行中'),('4','待开始')]):text(p,value,18+i*110,58,100,26,weight=600,h=42);text(p,label,18+i*110,103,100,12,'secondary')
 progress(p,20,155,310,18/28);text(p,'完成率 64%',20,169,310,11,'secondary')
 text(b,'工作分布',22,465,330,14,weight=600)
 for i,(name,c,f,n)in enumerate([('设计','#A87A35',.75,'12 项'),('规划','#725D78',.44,'7 项'),('生活','#3E7669',.23,'4 项')]):
  yy=507+i*51;text(b,name,23,yy,70,13);shape(b,'Distribution track',100,yy+10,188,5,'line',2.5);shape(b,'Distribution value',100,yy+10,188*f,5,c,2.5);text(b,n,303,yy,65,12,'secondary',align='right')
 button(b,'查看任务总结',20,677,350,True,'summary',ic='spark');return b

def summary():
 b=shell('summary','任务总结','mine',back='data',action='menu',actionkey='history');date_navigation(b,'2026年9月',18,108,key='summary',size=13);segment(b,['精简','标准'],1,20,162,188,['summary','summary']);target(text(b,'历史总结  ›',242,162,126,12,'secondary',h=40,align='right'),'history')
 p=panel(b,'Monthly summary',20,217,350,400,True);text(p,'本月工作汇报',22,22,306,18,weight=600,h=30);text(p,'2026年9月',22,58,306,12,'secondary')
 text(p,'已完成',22,111,306,14,weight=600);text(p,'完成界面方向整理，明确配色、\n按钮质感与任务信息层级。\n\n整理本月参考资料，归档协作\n记录与阶段成果。',22,145,306,14,h=126)
 text(p,'持续推进',22,283,306,14,weight=600);text(p,'界面细节与交互验收持续推进，\n下一步完成双端体验的一致性检查。',22,317,306,14,h=64)
 text(b,'本地摘要 · 刚刚生成',22,631,344,11,'secondary');button(b,'生成本地摘要',20,674,167,key='summary');button(b,'生成智能总结',199,674,171,True,'generating');return b

def sync():
 b=shell('sync','连接 Mac','mine',back='mine',action=None);p=panel(b,'Paired device',20,133,350,114);icon(p,'desktop',20,23,30,'accentText');text(p,'我的 Mac',69,18,171,16,weight=600,h=40);pill(p,'已连接',262,26,70,'green','line');text(p,'上次同步 09:38',20,80,310,12,'secondary')
 p=panel(b,'Sync actions',20,271,350,185,False);settingsrow(p,'同步修改',4,'flip','将本机 2 项修改同步到 Mac','sync-done');settingsrow(p,'配对另一台 Mac',79,'qr','扫描 Mac 设置中的配对码','scanner')
 text(b,'手机和 Mac 需要连接同一 Wi-Fi。',23,483,344,12,'secondary');text(b,'离线修改会保留，连接恢复后可继续同步。',23,513,344,12,'secondary',h=38)
 target(text(b,'高级同步选项  ›',23,598,344,13,'accentText',h=44),'advanced');return b

def scanner():
 b=board('scanner','扫描配对码',True);status(b);header(b,'连接 Mac','sync',None);text(b,'打开 Mac「设置 → 手机同步」',20,139,350,14,'secondary',h=28,align='center');text(b,'将配对码放入取景框内',20,176,350,13,'secondary',h=28,align='center')
 p=frame(b,'Camera preview / permission granted',48,266,294,294,'#101618',26)
 for x,y,sx,sy in [(0,0,1,1),(294,0,-1,1),(0,294,1,-1),(294,294,-1,-1)]:
  path(p,'Scan corner',f'M{26*sx} 0 L0 0 L0 {26*sy}',x,y,24,24,'accentText',3)
 icon(p,'qr',109,109,76,'#455A62');text(b,'设计预览 · 相机未启用',24,586,342,11,'muted',h=24,align='center');button(b,'取消扫描',86,679,218,key='sync');shape(b,'Home indicator',130,830,130,4,'ink',2);return b

def create(edit=False):
 b=board('edit'if edit else'create','编辑任务'if edit else'新建任务');status(b);header(b,'编辑任务'if edit else'新建任务','today',None)
 text(b,'任务名称',22,124,346,12,'secondary');p=frame(b,'Task title input',20,156,350,56,'card',14);text(p,'完成新一轮界面设计'if edit else'输入任务名称',16,0,318,15,'ink'if edit else'muted',h=56)
 p=panel(b,'Task fields',20,241,350,226,False);settingsrow(p,'空间与分支',1,'folder',value='工作 / 设计',key='spaces');settingsrow(p,'截止日期',57,'calendar',value='9月28日',key='date');settingsrow(p,'优先级',113,'flag',value='高',key='filter');settingsrow(p,'状态',169,'clock',value='待开始',key='filter')
 text(b,'备注',22,497,346,12,'secondary');p=frame(b,'Note field',20,530,350,123,'card',16);text(p,'先确定方向，再打磨细节。'if edit else'添加补充说明…',16,13,318,14,'secondary',h=82)
 button(b,'保存修改'if edit else'创建任务',20,713,350,True,'detail',h=48);shape(b,'Home indicator',130,830,130,4,'ink',2);return b

def date():
 b=modalbase('date','日期选择');p=panel(b,'Date popover',16,206,358,432);text(p,'选择日期',20,16,258,17,weight=600,h=32);ib(p,'close',304,10,'today');date_navigation(p,'2026年9月',8,58,342,'date',13);calendar(p,4,104,350);return b

def filter_():
 b=modalbase('filter','任务筛选');p=panel(b,'Filter sheet',12,338,366,482,r=25);shape(p,'Sheet handle',162,9,42,4,'line',2);text(p,'筛选任务',22,29,270,18,weight=600,h=32);ib(p,'close',310,20,'tasks')
 for yy,title,labels in [(88,'状态',['全部','待开始','推进中','已完成']),(190,'优先级',['不限','高','中','低']),(292,'任务空间',['全部空间','工作','生活'])]:
  text(p,title,22,yy,322,12,'secondary');segment(p,labels,0,22,yy+34,322)
 button(p,'重置',22,408,96,key='tasks');button(p,'应用筛选',130,408,214,True,'tasks');return b

def simple(key,title,items,active='mine',back='mine'):
 b=shell(key,title,active,back=back,action=None);p=panel(b,title+' / group',20,132,350,len(items)*72+12,False)
 for i,(label,sub,ic,k)in enumerate(items):settingsrow(p,label,6+i*72,ic,sub,k)
 return b

def appearance():
 b=shell('appearance','外观与动效','mine',back='mine',action=None);text(b,'主题',22,125,346,14,weight=600)
 opts=[('米纸','#FBF7F2','#D9794F'),('夜青','#171D1F','#739AAA'),('矿蓝米纸','#F3EFE7','#477A9D'),('松烟','#252926','#8BA58F'),('熟紫','#E8E5EE','#85759C'),('深赭','#302521','#C39A7A')]
 for i,(label,bg,ac)in enumerate(opts):
  p=panel(b,'Theme / '+label,20+(i%2)*183,174+(i//2)*117,167,101,False,18);p['fills'][0]['fillColor']=bg;shape(p,'Accent swatch',15,17,29,29,ac,9);text(p,label,15,60,118,13,'#EAE7E3'if i in[1,3,5]else'#282725',500,25)
  if i==0:icon(p,'check',128,63,18,'accentText')
  target(p,'dark-today'if i==1 else'today')
 p=panel(b,'Motion preference',20,567,350,84,False);text(p,'减弱动效',18,10,240,14,weight=500,h=32);text(p,'淡入淡出替代卡片翻转',18,42,254,11,'secondary');q=frame(p,'Switch off',288,27,44,26,'line',13);shape(q,'Switch thumb',3,3,20,20,'card',10)
 text(b,'文字跟随系统大小，保留完整触控区域。',23,683,344,12,'secondary',h=44);return b

def empty():
 b=shell('empty','今日');datebar(b);p=panel(b,'Empty today',20,245,350,258,False);icon(p,'sun',148,39,54,'accentText');text(p,'今天，从一件事开始',20,119,310,17,weight=500,h=30,align='center');text(p,'从任务中选择今天最重要的安排。',20,163,310,13,'secondary',h=24,align='center');button(b,'添加今日重点',76,540,238,True,'tasks',ic='plus');return b

def conflict():
 b=shell('conflict','同步冲突','mine',back='sync',action=None);text(b,'这项任务在手机和 Mac 上都有修改。',22,117,346,13,'secondary',h=38)
 p=panel(b,'Conflict task',20,181,350,120,False);text(p,'完成新一轮界面设计',20,17,310,16,weight=600,h=28);text(p,'请比较后选择需要保留的版本。',20,60,310,13,'secondary')
 for i,(label,meta,content)in enumerate([('手机版本','今天 09:36','备注：补充手机端交互细节。'),('Mac 版本','今天 09:38','备注：补充桌面端交互细节。')]):
  p=panel(b,label,20,327+i*141,350,121,False);text(p,label,18,15,160,14,weight=600);text(p,meta,177,15,154,11,'secondary',align='right');text(p,content,18,62,314,13,'secondary')
 button(b,'保留手机版本',20,660,169,key='sync-done');button(b,'保留 Mac 版本',201,660,169,True,'sync-done');return b

today();detail();detail('note',True);cycle();cycle('month',True);tasks();spaces();canvas();canvas(True);mine();data();summary();sync();scanner();create();create(True);date();filter_();appearance();today('dark-today',True);detail('dark-detail',False,True);detail('dark-note',True,True);empty();conflict()
simple('history','历史总结',[('2026年9月','本地摘要 · 今天 09:38','clock','summary'),('9月21日 — 9月27日','智能总结 · 9月27日','spark','summary'),('2026年8月','本地摘要 · 9月1日','clock','summary')])
simple('trash','回收站',[('旧版界面草案','删除于 9月25日 · 可恢复','bin','restored'),('待确认的计划','删除于 9月24日 · 可恢复','bin','restored')])
simple('notifications','通知设置',[('任务到期提醒','到期当天提醒','bell',None),('提醒时间','每天 09:00','clock',None)])
simple('model','总结模型',[('当前模型','未配置','spark',None),('API 地址','配置后可生成智能总结','settings',None),('API 密钥','在系统安全存储中保存','lock',None)])
b=shell('quarter','周期','cycle');segment(b,['本周','本月','本季度'],2,20,117,350,['cycle','month','quarter']);date_navigation(b,'2026年 · 第三季度',18,171,key='quarter',size=13)
for i,(month_,done_,total_)in enumerate([('7月',12,15),('8月',16,20),('9月',18,28)]):
 p=panel(b,'Quarter month / '+month_,20,236+i*155,350,130,False);target(p,'month');text(p,month_,18,14,170,17,weight=600,h=32);text(p,f'{done_} / {total_} 已完成',175,14,157,12,'secondary',h=32,align='right');progress(p,18,67,314,done_/total_);text(p,'查看本月安排  ›',18,87,314,12,'accentText',h=28)
# Native specification boards live beside the editable screens.
def specboard(key,title,subtitle):
 global palette
 palette=C;n=len(boards);b=frame(None,title,0,6580+(n-28)*850,1248,760,'paper',24)
 b['_key']=key;boards.append({'id':b['id'],'key':key,'title':title,'dark':False,'spec':True})
 text(b,title,40,30,1168,25,weight=600,h=40);text(b,subtitle,40,84,1168,14,'secondary',h=32);return b
b=specboard('components','双端组件 · 同一套序格','以 Mac 2.8.0 (284) 已验收界面为基准；这里的文字、形状和图标均可编辑。')
for i,(name,k)in enumerate([('米纸底色','paper'),('卡片表面','card'),('陶橙强调','accent'),('强调文字','accentText'),('主文字','ink'),('辅助文字','secondary')]):
 q=frame(b,'Color / '+name,40+i*196,153,178,100,C[k],16);text(b,name,40+i*196,264,178,13,weight=500);text(b,C[k],40+i*196,289,178,12,'secondary')
text(b,'相同的形状与语义',40,345,500,18,weight=600,h=32)
button(b,'新建任务',40,406,150,True,ic='plus');button(b,'生成本地摘要',208,406,162);pill(b,'推进中',398,416);pill(b,'待开始',484,416,70,'secondary','line');check(b,584,418);check(b,627,418,True)
for i,k in enumerate(['sun','calendar','list','folder','chart','settings','flip','flag']):icon(b,k,730+i*53,416,21,'secondary')
text(b,'字号与触控',40,493,500,18,weight=600,h=32)
text(b,'页面 23  /  任务 16  /  正文 14  /  辅助 12',40,543,700,16,h=32)
text(b,'按钮、图标操作区至少 44 × 44 pt。留白由间距提供，默认正文不放大。',40,590,1168,14,'secondary',h=32)
text(b,'无子任务：圆形勾选完成。有子任务：显示子任务进度，完成操作保留在详情页。',40,631,1168,14,'secondary',h=32)
text(b,'思源黑体 / 原生系统字体 · 低亮度暖色表面 · 手机不提供继承重点入口与功能。',40,685,1168,14,'secondary',h=32)
b=specboard('motion-spec','交互规范 · 翻面到视野中央','Penpot 用页面跳转说明状态；下列时间与手势是原生实现规范，并非已实现的动画。')
for i,(title,body)in enumerate([
 ('01  点击正面','卡片从点击位置向屏幕中央移动并翻转。\n宽 358 pt，常规高 550 pt；小屏按安全区收缩。\n正反面交接在 90°，不能看到镜像文字。'),
 ('02  聚焦详情','背景保持原有位置，24 pt 强虚化叠加米纸遮罩。\n禁用背景点击，禁止触发背景滚动条。\n系统状态栏与底部安全区保留。'),
 ('03  子任务与备注','两个页签共用同一内容高度，避免卡片跳动。\n各自保留滚动位置，头部和底部操作固定。\n子任务用拖动手柄上下排序，忽略横向位移。'),
 ('04  返回与可访问性','点翻回或背景空白返回；不抢占内容滚动手势。\n翻转建议 460 ms，控件反馈 160–200 ms。\n减弱动效时改为约 160 ms 淡入淡出。')]):
 x=40+(i%2)*602;y=151+(i//2)*265;p=panel(b,title,x,y,566,227,False);text(p,title,24,19,518,17,weight=600,h=32);text(p,body,24,74,518,14,'secondary',h=125)
b=specboard('parity','双端对应 · 看得出是同一个应用','界面与 Mac 逐一对应；手机端取消继承重点功能，该操作仅在 Mac 端提供。')
rows=[('视觉基准','Mac：米纸 / 陶橙 / 夜青','iOS：同色系，内容表面降低亮度差'),('导航','侧栏：今日、周期、任务、数据、空间','底栏：今日、周期、任务、空间、我的'),('日期与重点','居中完整日期，左右切换；支持继承重点','同款日期组件；不提供继承重点'),('空间画布','根节点与分支列、画布 / 列表切换','同构根节点和分支列，横向吸附浏览'),('数据与总结','侧栏数据，历史 / 本地 / 智能总结','我的 → 数据；同名操作与内容层级'),('同步与设置','设置 → 手机同步 → 生成配对码','我的 → 连接 Mac → 扫描配对码'),('排版与材质','紧凑无衬线、磨砂栏体、轻阴影卡片','相同字形和材质，44 pt 最小操作区')]
for i,(name,mac,ios)in enumerate(rows):
 y=160+i*74;text(b,name,40,y,160,14,weight=600,h=50);text(b,mac,221,y,461,13,'secondary',h=50);text(b,ios,721,y,478,13,'ink',h=50);rule(b,40,y+64,1168)
for r in boards:
 names={'today':'今日','detail':'详情 / 子任务','note':'详情 / 备注','cycle':'周期 / 本周','month':'周期 / 本月','quarter':'周期 / 本季度','canvas':'空间 / 画布','space-list':'空间 / 列表','dark-today':'夜青 / 今日','dark-detail':'夜青 / 详情','dark-note':'夜青 / 备注','empty':'今日 / 空状态'}
 if r['key']in names:
  r['title']=names[r['key']];objects[r['id']]['name']=f'{boards.index(r)+1:02d} · '+r['title']
# A single review board, using copies of native screen layers (not flattened images).
palette=C;overview=frame(None,'00 · 双端一致 / iOS 关键界面',0,-1180,1680,1060,'#EEEAE5',24)
text(overview,'序格 Seqra · iOS',32,25,1616,28,weight=600,h=44);text(overview,'延续 Mac 2.8 的米纸、陶橙与毛玻璃层次；保留手机端的操作习惯。',32,83,1616,15,'secondary',h=32)
def clone_tree(i,parent,dx,dy):
 old=objects[i];s=copy.deepcopy(old);s['id']=uid();s['parentId']=parent['id'];s['frameId']=parent['id'];s.pop('interactions',None);s.pop('_target',None);s['x']+=dx;s['y']+=dy
 for key in ['selrect']:
  for axis,d in [('x',dx),('x1',dx),('x2',dx),('y',dy),('y1',dy),('y2',dy)]:s[key][axis]+=d
 for point in s['points']:point['x']+=dx;point['y']+=dy
 if s['type']=='path':
  count=[0]
  def mv(m):v=float(m[0])+(dx if count[0]%2==0 else dy);count[0]+=1;return str(round(v,4))
  s['content']=re.sub(r'-?\d+(?:\.\d+)?',mv,s['content'])
 kids=s.pop('shapes',None)
 if kids is not None:s['shapes']=[]
 objects[s['id']]=s;parent.setdefault('shapes',[]).append(s['id'])
 for child in kids or []:clone_tree(child,s,dx,dy)
 return s
for j,(k,label)in enumerate([('today','今日 · 卡片正面'),('detail','详情 · 居中翻面'),('canvas','空间 · 保留分支结构'),('dark-today','夜青 · 同源深色')]):
 ref=objects[next(r['id']for r in boards if r['key']==k)];clone_tree(ref['id'],overview,overview['x']+24+j*414-ref['x'],overview['y']+149-ref['y']);text(overview,label,24+j*414,1005,390,13,'secondary',500,30,'center')
boards.insert(0,{'id':overview['id'],'key':'overview','title':'双端一致 / iOS 关键界面','dark':False,'spec':True})
# Preserve overview and prototype destinations without implying new functionality.
ALIAS={'advanced':'conflict'}
keys={b['key']:b['id']for b in boards}
for s in objects.values():
 if '_target'in s:
  rootshape=s
  while rootshape.get('parentId') not in [None,ROOT]:rootshape=objects[rootshape['parentId']]
  darkroute=rootshape.get('_key','').startswith('dark-')
  if darkroute and s['_target'] in ['today','detail','note']:s['_target']='dark-'+s['_target']
  k=ALIAS.get(s['_target'],s['_target']);s['_target']=k
  if k in keys:s['interactions']=[{'eventType':'click','actionType':'navigate','destination':keys[k],'preserveScroll':False,'animation':{'animationType':'dissolve','duration':180,'easing':'ease-out'}}]

# Portable, editable SVG preview from the same native design objects.
def esc(s):return html.escape(str(s),quote=True)
def render(i,ox=0,oy=0):
 s=objects[i];t=s['type'];x=s.get('x',0)-ox;y=s.get('y',0)-oy;w=s.get('width',0);h=s.get('height',0);a=s.get('fills',[]);fill=a[0]['fillColor']if a else'none';opacity=a[0].get('fillOpacity',1)if a else 1;r=s.get('r1',0)
 attrs=f' data-shape="{i}"'+(f' data-target="{esc(s["_target"])}" class="hotspot" tabindex="0" role="button" aria-label="{esc(s["name"])}"'if '_target'in s else'')
 pre='';post='';style=''
 if s.get('shadow'):style='filter:url(#shadow);'
 if s.get('blur'):style+=f'filter:blur({s["blur"]["value"]}px);pointer-events:none;'
 if t=='text':
  fs=s['_font'];lines=s['_text'].split('\n');anchor={'left':'start','center':'middle','right':'end'}[s['_align']];tx=x+(w/2 if anchor=='middle'else w if anchor=='end'else 0);ty=y+fs*.82+(h-fs)/2 if len(lines)==1 else y+fs*1.05
  return f'<text{attrs} x="{tx}" y="{ty}" fill="{s["_color"]}" font-size="{fs}" font-weight="{s["_weight"]}" text-anchor="{anchor}">'+''.join(f'<tspan x="{tx}" dy="{0 if n==0 else fs*1.55}">{esc(line)}</tspan>'for n,line in enumerate(lines))+'</text>'
 if t=='path':
  st=s['strokes'][0];return f'<path{attrs} d="{s["content"]}" transform="translate({-ox} {-oy})" fill="none" stroke="{st["strokeColor"]}" stroke-width="{st["strokeWidth"]}" stroke-linecap="round" stroke-linejoin="round"/>'
 stroke=s.get('strokes',[]);sa=f' stroke="{stroke[0]["strokeColor"]}" stroke-width="{stroke[0]["strokeWidth"]}"'if stroke else''
 rect=f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" fill-opacity="{opacity}"{sa}/>'
 if t=='frame':
  clip='clip'+i;pre=f'<defs><clipPath id="{clip}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/></clipPath></defs>'
  return pre+f'<g{attrs} style="{style}">'+rect+f'<g clip-path="url(#{clip})">'+''.join(render(c,ox,oy)for c in s['shapes'])+'</g></g>'
 return f'<g{attrs} style="{style}">'+rect+'</g>'

for b in boards:
 s=objects[b['id']];svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + str(int(s['width'])) + ' ' + str(int(s['height'])) + '" width="' + str(int(s['width'])) + '" height="' + str(int(s['height'])) + '"><defs><filter id="shadow" x="-30%" y="-30%" width="160%" height="180%"><feDropShadow dx="0" dy="6" stdDeviation="10" flood-color="#493D32" flood-opacity=".09"/></filter></defs><g font-family="PingFang SC,Noto Sans SC,-apple-system,sans-serif">'+render(b['id'],s['x'],s['y'])+'</g></svg>'
 (OUT/(b['key']+'.svg')).write_text(svg)
(OUT/'native-objects.json').write_text(json.dumps(objects,ensure_ascii=False))
(OUT/'boards.json').write_text(json.dumps(boards,ensure_ascii=False,indent=2))
(OUT/'tokens.json').write_text(json.dumps({'light':C,'dark':D,'typography':{'page':23,'section':14,'focus':16,'body':14,'meta':12,'caption':11},'layout':{'viewport':[390,844],'pageInset':20,'cardRadius':22,'buttonRadius':13,'minimumHit':44,'detail':[358,550]},'motion':{'flipMS':460,'backgroundBlur':24,'scrollbarFadeMS':1800}},ensure_ascii=False,indent=2))
print('Created',len(boards),'screens,',len(objects),'editable native objects')
