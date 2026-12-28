// iOS app: added by scripts/patch_web.py
const badData=d=>d.length>8192?'This is too large for the badge. Use fewer frames.':d.length<80||d.length%16||String.fromCharCode(...d.slice(0,4))!=='wang'?'The badge data is not valid, so nothing was sent.':'';
const natBtn=(label,act)=>{const b=document.createElement('button');b.textContent=label;b.onclick=act;b.hidden=true;$('status').after(b);return b};
const natCancel=nat&&natBtn('Cancel',()=>{natCancel.disabled=true;nat.cancel().catch(()=>{})}),natSet=nat&&natBtn('Open Settings',()=>nat.openSettings().catch(e=>say(e.message)));
async function natSend(){if(sending)return;const d=encode(out()),bad=badData(d);natSet.hidden=true;if(bad)return say(bad);
  sending=true;$('send').disabled=true;natCancel.disabled=false;natCancel.hidden=false;say('Looking for your badge.');
  try{say(await nat.send(d,say,$('pace')?.value==='careful'))}catch(e){say(e.message);natSet.hidden=e.code!=='denied'}
  finally{sending=false;$('send').disabled=false;natCancel.hidden=true}}
async function natSave(n,t){say('Choose where to save '+n+'.');
  try{await nat.save(n,t);say('Done. If you saved '+n+' to Files, you can now import it in Badge Magic.')}
  catch(e){say(e.code==='cancelled'?'Not saved. Tap again to retry.':'Could not save: '+e.message)}}
if(nat){$('sendopts').innerHTML='<div class="card"><label class="r"><span class="l">Sending</span><select id="pace"><option value="fast">Fast</option><option value="careful">Careful</option></select></label></div><p class="foot" style="padding-top:6px">Choose Careful if the badge shows garbled frames.</p>';
  $('sendopts').hidden=false;const s=$('pace');try{if(localStorage.getItem('ledlab-pace')==='careful')s.value='careful'}catch(e){}s.onchange=()=>{try{localStorage.setItem('ledlab-pace',s.value)}catch(e){}}}
if(nat)$('keepnote').textContent='These stay in this app.';
