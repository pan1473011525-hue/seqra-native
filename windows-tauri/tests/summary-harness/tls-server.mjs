import https from 'node:https';
import { readFileSync, writeFileSync } from 'node:fs';
const [certPath,keyPath,portPath]=process.argv.slice(2);
const server=https.createServer({cert:readFileSync(certPath),key:readFileSync(keyPath)},async(req,res)=>{
  let payload=''; for await(const part of req)payload+=part;
  const body=JSON.parse(payload||'{}');
  const send=(status,value)=>{res.writeHead(status,{'content-type':'application/json'});res.end(JSON.stringify(value));};
  const good={choices:[{message:{content:'安全模型响应'},finish_reason:'stop'}]};
  switch(req.url){
    case '/ok/chat/completions': if(req.headers.authorization!=='Bearer mock-private-key'||body.model!=='mock-model')send(401,{});else send(200,good);break;
    case '/redirect/chat/completions':res.writeHead(302,{location:`https://127.0.0.1:${server.address().port}/leaked/chat/completions`});res.end();break;
    case '/leaked/chat/completions':writeFileSync(portPath+'.leaked','should never happen');send(200,good);break;
    case '/unauthorized/chat/completions':send(401,{error:'do not return raw response body'});break;
    case '/rate/chat/completions':send(429,{});break;
    case '/truncated/chat/completions':send(200,{choices:[{message:{content:'partial'},finish_reason:'length'}]});break;
    case '/empty/chat/completions':send(200,{choices:[]});break;
    case '/large/chat/completions':send(200,{choices:[{message:{content:'a'.repeat(2_000_001)}}]});break;
    default:send(404,{});
  }
});
server.listen(0,'127.0.0.1',()=>writeFileSync(portPath,String(server.address().port)));
