const fs = require('node:fs');
const path = require('node:path');
const https = require('node:https');
const crypto = require('node:crypto');
const {ensureTLSMaterial} = require('../../../server/src/securityMaterial');
const tls = ensureTLSMaterial();
let count = 0;
const server = https.createServer({key:tls.key,cert:tls.cert},(req,res)=>{
  count++;
  fs.writeFileSync(path.join(process.env.SEQRA_DATA_DIR,'requests'),String(count));
  let body='';req.on('data',chunk=>body+=chunk);req.on('end',()=>{
    if(req.url === '/api/v1/redirect'){res.writeHead(302,{Location:'https://example.invalid/api/v1/probe'});res.end('{}');return;}
    let validSignature = false;
    if(req.headers['x-seqra-signature']){
      const identity=JSON.parse(fs.readFileSync(path.join(process.env.SEQRA_DATA_DIR,'public.json')));
      const raw=Buffer.from(identity.publicKeyRawBase64,'base64');
      const key=crypto.createPublicKey({key:{kty:'EC',crv:'P-256',x:raw.subarray(1,33).toString('base64url'),y:raw.subarray(33).toString('base64url')},format:'jwk'});
      const canonical=[req.method,req.url,req.headers['x-seqra-timestamp'],req.headers['x-seqra-nonce'],crypto.createHash('sha256').update(body).digest('base64')].join('\n');
      validSignature=crypto.verify('SHA256',Buffer.from(canonical),key,Buffer.from(req.headers['x-seqra-signature'],'base64'));
    }
    res.end(JSON.stringify({ok:true,body,validSignature,count}));
  });
});
server.listen(0,'127.0.0.1',()=>fs.writeFileSync(path.join(process.env.SEQRA_DATA_DIR,'ready.json'),JSON.stringify({port:server.address().port,pin:tls.certificateSHA256})));
