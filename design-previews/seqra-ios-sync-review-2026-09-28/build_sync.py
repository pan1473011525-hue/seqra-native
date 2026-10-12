from pathlib import Path
import json
OUT=Path(__file__).parent
exec((OUT.parent/'seqra-ios-glass-2026-09-28/build_design.py').read_text().split('today();detail();')[0],globals())
OUT=Path(__file__).parent

# Simple refresh and circular sync symbols; no miniature device composites.
IC['refresh']='M20 9 C18.5 4 12.5 1.5 7.5 4.5 C2.8 7.4 2.8 14.6 7.5 17.8 C12.5 21 18.5 18.5 20 14 M20 4 L20 9 L15 9'
IC['sync-cycle']='M4 9 C7 1 18 1 21 9 M21 9 L21 4 M21 9 L16 9 M20 15 C17 23 6 23 3 15 M3 15 L3 20 M3 15 L8 15'

def warning(p,x,y,size=18,c='accentText'):
 return path(p,'Conflict / attention','M12 3 L22 21 L2 21 Z M12 9 L12 14 M12 17 L12 18',x,y,size,size,c)

def mine_state(state='idle',dark=False):
 pre='dark-'if dark else'';key=pre+'mine-'+state
 b=shell(key,'我的','mine',dark,action=None)
 p=panel(b,'Connection overview / entire card opens management',20,124,350,108)
 target(p,pre+'hub-conflict'if state=='conflict'else'hub')
 icon(p,'desktop',17,41,25,'accentText');text(p,'已连接 Mac',55,16,157,14,weight=600,h=26)
 text(p,'1 项冲突待处理'if state=='conflict'else'12 项待同步到 Mac',55,44,157,11,'accentText'if state=='conflict'else'secondary',h=22)
 text(p,'上次同步 09:38',55,65,157,11,'secondary',h=22)
 # Preserve the old button's 82 × 44 footprint, but this is a non-action status.
 q=frame(p,'Connection status / replaces sync button',222,32,82,44,'line',13)
 shape(q,'Connected status dot',11,19,6,6,'green',3)
 text(q,'已连接',22,0,52,12,'green',500,44,'center')
 icon(p,'chevron',322,47.5,13,'muted')
 p=panel(b,'Data entries / conflicts moved to connection',20,260,350,171,False)
 for i,(label,ic)in enumerate([('数据','chart'),('历史总结','clock'),('回收站','bin')]):settingsrow(p,label,4+i*54,ic)
 p=panel(b,'Preferences',20,459,350,164,False)
 for i,(label,ic)in enumerate([('外观与动效','sun'),('通知设置','bell'),('总结模型','spark')]):settingsrow(p,label,1+i*54,ic)
 text(b,'序格 Seqra',22,647,346,11,'muted',h=26,align='center')
 boards[-1]['title']='我的 · 连接概览'+(' / 深色'if dark else'');b['name']=boards[-1]['title'];return b

def hub(state='idle',dark=False):
 pre='dark-'if dark else'';key=pre+('hub'if state=='idle'else'hub-'+state)
 b=shell(key,'连接 Mac','mine',dark,back=pre+'mine-idle',action=None)
 p=panel(b,'Paired Mac / operation feedback',20,124,350,166)
 icon(p,'desktop',18,18,25,'accentText');text(p,'我的 Mac',58,11,272,15,weight=600,h=34)
 text(p,'上次同步 09:41'if state=='done'else'上次同步 09:38',58,44,272,11,'secondary',h=24)
 q=frame(p,'Current operation / conflict entry only when needed',12,82,326,72,'soft'if state!='done'else'line',14)
 if state=='conflict':
  warning(q,12,13);text(q,'11 项已同步到 Mac，1 项有冲突',41,5,275,12,'accentText',500,30)
  text(q,'对比并处理',41,36,251,12,'accentText',500,26);icon(q,'chevron',297,43,12,'accentText');target(q,pre+'conflicts'if dark else'conflicts')
 elif state=='failure':
  warning(q,12,13,c='danger');text(q,'未能同步到 Mac',41,5,275,12,'danger',500,30)
  text(q,'修改已保留，连接恢复后可重试。',41,36,275,11,'secondary',h=26)
 else:
  busy=state in ['busy','pulling'];icon(q,'flip'if busy else'check'if state=='done'else'wifi',12,14,18,'accentText'if busy else'green'if state=='done'else'secondary')
  title={'idle':'12 项手机修改待同步','done':'同步完成，冲突已处理','busy':'正在同步到 Mac…','pulling':'正在获取 Mac 更新…'}[state]
  text(q,title,41,5,275,12,'accentText'if busy else'green'if state=='done'else'ink',500,30)
  sub={'idle':'选择下方操作，结果会显示在这里。','done':'已按你的选择保留版本。','busy':'正在发送手机修改，请稍候。','pulling':'合并电脑数据，保留手机待上传修改。'}[state]
  text(q,sub,41,36,275,11,'secondary',h=26)
 for y,title,subtitle,ic,k in [(314,'获取中…'if state=='pulling'else'获取 Mac 更新','Mac → 手机 · 保留手机未上传的修改','refresh','hub-pulling'),(390,'同步中…'if state=='busy'else'同步到 Mac','手机 → Mac · 发送手机端的修改','sync-cycle','hub-busy')]:
  a=panel(b,'Sync action / '+title,20,y,350,64,False,18)
  a['fills']=[{'fillColor':col('card'),'fillOpacity':1}]
  icon(a,ic,17,21,22,'secondary');text(a,title,52,6,278,14,'ink',500,28);text(a,subtitle,52,34,278,11,'secondary',h=22)
  if state not in ['busy','pulling']:target(a,k)
 p=panel(b,'Connection options / ordered shared buttons',20,482,350,136,False)
 settingsrow(p,'配对另一台 Mac',0,'qr','扫描 Mac 设置中的配对码',key=None)
 rule(p,50,68,282)
 settingsrow(p,'高级同步选项',68,'settings','全量同步与恢复选项',key=None)
 text(b,'手机和 Mac 需要连接同一 Wi-Fi。',23,644,344,11,'secondary',h=24)
 text(b,'离线修改会保留，连接恢复后可继续同步。',23,674,344,11,'secondary',h=24)
 boards[-1]['title']='连接 Mac · '+{'idle':'同步入口','busy':'同步到 Mac 中','pulling':'获取更新中','done':'处理完成','conflict':'冲突待处理','failure':'失败与重试'}[state]+(' / 深色'if dark else'');b['name']=boards[-1]['title'];return b

def conflict_detail(dark=False):
 pre='dark-'if dark else'';b=board(pre+'conflicts','连接管理内 · 处理冲突',dark);status(b);header(b,'同步冲突',pre+'hub-conflict',None)
 text(b,'1 / 1 项待处理',22,122,210,12,'secondary',h=26)
 text(b,'逐项对比，再选择保留哪一端。',22,154,344,12,'secondary',h=26)
 p=panel(b,'Conflict task / field comparison',20,202,350,308,False)
 text(p,'完成新一轮界面设计',18,15,314,15,weight=600,h=30)
 text(p,'工作 / 设计',18,48,314,11,'secondary',h=24)
 rule(p,18,88,314)
 text(p,'手机版本',18,102,147,12,'accentText',500,28);text(p,'Mac 版本',186,102,146,12,'accentText',500,28)
 for y,label,phone,mac in [(149,'截止日期','9月30日','10月2日'),(220,'备注','完善卡片翻转细节','优先完成同步体验')]:
  text(p,label,18,y-13,147,11,'secondary',h=24);text(p,label,186,y-13,146,11,'secondary',h=24)
  text(p,phone,18,y+12,147,13,h=44);text(p,mac,186,y+12,146,13,h=44)
 p=panel(b,'Choose version / equally weighted choices',20,530,350,104,False)
 button(p,'保留手机版本',12,12,158,key='confirm-phone',h=44)
 button(p,'保留 Mac 版本',180,12,158,key='confirm-mac',h=44)
 text(p,'手机版本会上传到 Mac；Mac 版本替换本机此项。',12,64,326,10.5,'secondary',h=28,align='center')
 button(b,'稍后处理',20,663,350,key='hub-conflict',h=44)
 shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

def confirm(phone=True):
 b=conflict_detail();key='confirm-phone'if phone else'confirm-mac';b['_key']=key;boards[-1]['key']=key;boards[-1]['title']='确认保留'+('手机'if phone else'Mac')+'版本';b['name']=boards[-1]['title']
 shape(b,'Dim backdrop / underlying controls inert',0,0,390,844,'#24231F',36,opacity=.22)
 p=panel(b,'Confirmation sheet / warm opaque',8,496,374,332,False,30)
 shape(p,'Grip',166,10,42,4,'muted',2,opacity=.45)
 text(p,'保留'+('手机'if phone else'Mac')+'版本？',22,42,330,18,weight=600,h=32)
 text(p,'这条任务将使用'+('手机'if phone else'Mac')+'上的内容。\n'+('确认后自动上传到 Mac。'if phone else'手机上的该条冲突内容将被替换。'),22,94,330,13,'secondary',h=60)
 button(p,'确认并上传'if phone else'确认使用 Mac 版本',22,179,330,True,'hub-done',h=46)
 button(p,'返回对比',22,239,330,key='conflicts',h=44)
 shape(b,'Home indicator',130,830,130,4,'ink',2)
 return b

mine_state();mine_state('conflict')
for state in ['idle','conflict','busy','pulling','failure','done']:hub(state)
conflict_detail();confirm();confirm(False);hub('conflict',True);mine_state('idle',True);conflict_detail(True)
# Review notes are outside the app; state boards are examples, not a simulated server.
palette=C
p=frame(None,'00 · 同步流程 / 本轮待确认',0,-280,2270,226,'paper',24)
text(p,'Seqra iOS · 同步方向、状态反馈与冲突处理',28,18,2180,25,weight=600,h=46)
for x,title,desc in [(28,'明确方向','同步到 Mac = 手机 → Mac。\n获取 Mac 更新 = 合并电脑数据到手机。'),(585,'一级只保留连接概览','已连接状态移至首页卡片右侧。\n所有同步操作与反馈集中在连接管理。'),(1142,'冲突留在连接管理','仅出现冲突时，在状态区提供处理入口。\n对比与处理后返回连接管理。'),(1699,'组件与原型说明','同步按钮使用主题纸色；深色沿用现有主题。\n数字为示例，状态由真实结果驱动，无假进度。')]:
 text(p,title,x,87,515,15,weight=600,h=28);text(p,desc,x,126,515,12,'secondary',h=64)
boards.insert(0,{'id':p['id'],'key':'sync-spec','title':'设计说明'})
keys={b['key']:b['id']for b in boards}
for o in objects.values():
 if o.get('_target')in keys:o['interactions']=[{'eventType':'click','actionType':'navigate','destination':keys[o['_target']],'preserveScroll':False,'animation':{'animationType':'dissolve','duration':160,'easing':'ease-out'}}]
(OUT/'native-objects.json').write_text(json.dumps(objects,ensure_ascii=False));(OUT/'boards.json').write_text(json.dumps(boards,ensure_ascii=False,indent=2))
print('boards',len(boards),'objects',len(objects))
